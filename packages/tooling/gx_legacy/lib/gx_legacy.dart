import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

const _module = 'lib/gx_modules/legacy';
const _guard = 'legacy_review';
const _report = 'gx_legacy_report.json';

/// Scan an adopted Flutter application. Original sources are never rewritten.
Future<void> convertLegacy(Directory root, {required bool dryRun}) async {
  final base = root.resolveSymbolicLinksSync();
  String local(String rel) => p.joinAll([base, ...rel.split('/')]);
  Map config(String file) =>
      loadYaml(File(local(file)).readAsStringSync()) as Map;
  if (!File(local('gx.yaml')).existsSync())
    throw StateError('Run gx migrate first');
  final gx = config('gx.yaml');
  final apps = List<String>.from(gx['apps'] ?? []);
  final workspace = gx['layout'] == 'workspace';
  if (gx['adopted'] != true ||
      !['single', 'workspace'].contains(gx['layout']) ||
      apps.isEmpty ||
      apps.any((a) => !['mobile', 'desktop'].contains(a)) ||
      !workspace && apps.length != 1) {
    throw StateError('Expected gx migrate configuration');
  }
  if (!workspace &&
      (config('pubspec.yaml')['dependencies']?['flutter'] == null ||
          !File(local('lib/main.dart')).existsSync()))
    throw StateError('Expected a Flutter application');
  final scan = _Scan();
  final sources = <String>[];
  void walk(String rel) {
    if (FileSystemEntity.typeSync(local(rel), followLinks: false) !=
        FileSystemEntityType.directory)
      return;
    for (final entry in Directory(local(rel)).listSync(followLinks: false)) {
      final name = p.basename(entry.path);
      final path = '$rel/$name';
      if (entry is Directory &&
          name != 'gx_modules' &&
          !name.startsWith('.') &&
          name != 'build')
        walk(path);
      if (entry is File &&
          name.endsWith('.dart') &&
          !RegExp(r'\.(g|gr|freezed|config|gx)\.dart$').hasMatch(name) &&
          ![
            'gx_app.dart',
            'gx_router.dart',
            'gx_routes.dart',
            'gx_di.dart',
            'main_gx.dart',
          ].contains(name))
        sources.add(path);
    }
  }

  if (workspace) {
    walk('apps');
    walk('packages');
  } else {
    walk('lib');
  }
  sources.sort();
  for (final source in sources) {
    final result = parseString(
      content: File(local(source)).readAsStringSync(),
      throwIfDiagnostics: false,
    );
    if (result.errors.isNotEmpty) {
      scan.note(source, 'syntax errors');
      continue;
    }
    scan.file = source;
    result.unit.accept(scan);
  }
  final occupied = <String>{};
  if (!workspace && File(local('gx_manifest.json')).existsSync()) {
    for (final row
        in jsonDecode(File(local('gx_manifest.json')).readAsStringSync())
            as List) {
      if (row['path'] is String &&
          !(row['id'] ?? '').toString().startsWith('legacy.'))
        occupied.add(_pattern(row['path']));
    }
  }
  final files = scan.plan(workspace, occupied);
  if (files.isNotEmpty) {
    files['$_module/module.yaml'] =
        '''id: legacy
targets: ${jsonEncode(apps)}
basePath: "/"
requires: []
provides: []
guards: [$_guard]
''';
    files['$_module/services.dart'] =
        '''import 'package:gx_runtime/gx_runtime.dart';

void installServices(GxServices services) {}
''';
    files['$_module/guards/$_guard.dart'] =
        '''import 'package:gx_runtime/gx_runtime.dart';

void registerGuard(GxRegistry registry, GxServices services) {
  // Port all legacy access controls before allowing any route.
  registry.addGuard('$_guard', (args) async => false, dependsOn: []);
}
''';
  }
  final report =
      '${const JsonEncoder.withIndent('  ').convert({'mode': workspace ? 'workspace-scan' : 'single', 'filesScanned': sources.length, 'policy': 'Denied by legacy_review until reviewed; external links disabled.', 'routes': scan.routes, 'skipped': scan.skipped, 'outputs': files.keys.toList()})}\n';
  print(report);
  if (dryRun) return;
  files[_report] = report;
  FileSystemEntityType kind(String path) =>
      FileSystemEntity.typeSync(local(path), followLinks: false);
  if (files.length > 1) {
    for (final dir in ['lib', 'lib/gx_modules']) {
      if (![
        FileSystemEntityType.directory,
        FileSystemEntityType.notFound,
      ].contains(kind(dir)))
        throw StateError('Unsafe output directory $dir');
    }
    if (kind(_module) != FileSystemEntityType.notFound)
      throw StateError('Existing $_module; review manually');
    final modules = Directory(local('lib/gx_modules'));
    if (modules.existsSync() &&
        modules
            .listSync(recursive: true, followLinks: false)
            .any((e) => p.basename(e.path) == '$_guard.dart'))
      throw StateError('Guard name collision: $_guard');
  }
  if (kind(_report) != FileSystemEntityType.notFound) {
    if (files.length == 1 &&
        kind(_report) == FileSystemEntityType.file &&
        File(local(_report)).readAsStringSync() == report)
      return;
    throw StateError('Archive existing $_report before conversion');
  }
  final created = <File>[];
  final dirs = <Directory>[];
  try {
    for (final entry in files.entries) {
      final file = File(local(entry.key));
      final missing = <Directory>[];
      for (var d = file.parent; !d.existsSync(); d = d.parent) {
        missing.add(d);
      }
      for (final d in missing.reversed) {
        d.createSync();
        dirs.add(d);
      }
      file.createSync(exclusive: true);
      created.add(file);
      file.writeAsStringSync(entry.value);
    }
  } catch (_) {
    for (final f in created.reversed) {
      if (f.existsSync()) f.deleteSync();
    }
    for (final d in dirs.reversed) {
      if (d.existsSync() && d.listSync().isEmpty) d.deleteSync();
    }
    rethrow;
  }
}

String _pattern(String path) => path.replaceAll(RegExp(r':\w+'), ':');
String _snake(String name) => name
    .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]}_${m[2]}')
    .toLowerCase();
String _pascal(String name) =>
    name.split('_').map((s) => s[0].toUpperCase() + s.substring(1)).join();
String? _literal(Expression? e) => e is StringLiteral ? e.stringValue : null;
Expression? _arg(ArgumentList? args, String key) => args?.arguments
    .whereType<NamedExpression>()
    .where((a) => a.name.label.name == key)
    .firstOrNull
    ?.expression;

typedef _Page = ({String file, ClassDeclaration node});
typedef _Entry = ({String source, Expression path, String page, bool auto});

class _Scan extends RecursiveAstVisitor<void> {
  late String file;
  final classes = <String, List<_Page>>{};
  final aliases = <String, List<_Page>>{};
  final constants = <String, List<Expression>>{};
  final entries = <_Entry>[];
  final routes = <Map<String, String>>[], skipped = <Map<String, String>>[];
  void note(String source, String reason) =>
      skipped.add({'source': source, 'reason': reason});
  String at(AstNode n) =>
      '$file:${(n.root as CompilationUnit).lineInfo.getLocation(n.offset).lineNumber}';

  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final name = node.namePart.typeName.lexeme;
    final page = (file: file, node: node);
    (classes[name] ??= []).add(page);
    for (final annotation in node.metadata) {
      if (annotation.name.toSource().split('.').last != 'RoutePage') continue;
      final arg = _arg(annotation.arguments, 'name');
      final alias = arg == null
          ? '${name.replaceFirst(RegExp(r'(Page|Screen|View)$'), '')}Route'
          : _literal(arg);
      if (alias == null ||
          node.metadata.any((m) => m.name.toSource().endsWith('GxRoute'))) {
        note(at(node), 'dynamic name or existing GX page');
        continue;
      }
      (aliases[alias] ??= []).add(page);
    }
    super.visitClassDeclaration(node);
  }

  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    final list = node.parent;
    if (list is VariableDeclarationList &&
        node.initializer != null &&
        (list.parent is TopLevelVariableDeclaration ||
            list.parent is FieldDeclaration)) {
      final owner = node
          .thisOrAncestorOfType<ClassDeclaration>()
          ?.namePart
          .typeName
          .lexeme;
      if (list.isConst || list.isFinal && node.initializer is SetOrMapLiteral) {
        final key = '${owner == null ? '' : '$owner.'}${node.name.lexeme}';
        (constants[key] ??= []).add(node.initializer!);
      }
    }
    super.visitVariableDeclaration(node);
  }

  Expression? resolve(Expression? e) {
    if (e is Identifier) {
      final values = constants[e.toSource()];
      return values?.length == 1 ? values!.single : null;
    }
    return e;
  }

  final maps = <({Expression expr, String source})>[];
  @override
  void visitMethodInvocation(MethodInvocation n) {
    call(n.methodName.name, n.argumentList, n);
    super.visitMethodInvocation(n);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression n) {
    call(n.constructorName.toSource().split('.').last, n.argumentList, n);
    super.visitInstanceCreationExpression(n);
  }

  void call(String name, ArgumentList args, AstNode node) {
    if (name == 'MaterialApp') {
      final routes = _arg(args, 'routes');
      if (routes != null) maps.add((expr: routes, source: at(node)));
      if (_arg(args, 'onGenerateRoute') != null)
        note(at(node), 'dynamic onGenerateRoute');
      return;
    }
    if (![
      'AutoRoute',
      'MaterialRoute',
      'CupertinoRoute',
      'CustomRoute',
      'AdaptiveRoute',
      'RedirectRoute',
    ].contains(name))
      return;
    final page = _arg(args, 'page')?.toSource() ?? '';
    final path = _arg(args, 'path');
    final source = '${at(node)} $page';
    final guards = _arg(args, 'guards');
    if (guards != null && !(guards is ListLiteral && guards.elements.isEmpty)) {
      note(source, 'explicit guards: port manually');
      return;
    }
    if (_arg(args, 'children') != null ||
        node.thisOrAncestorOfType<NamedExpression>()?.name.label.name ==
            'children') {
      note(source, 'nested routes');
      return;
    }
    if (path == null ||
        !RegExp(r'^(?:\w+\.)?[A-Z]\w*\.page$').hasMatch(page) ||
        ![
          'AutoRoute',
          'MaterialRoute',
          'CupertinoRoute',
          'AdaptiveRoute',
        ].contains(name)) {
      note(source, 'missing path, redirect, custom or unsupported page');
      return;
    }
    entries.add((
      source: source,
      path: path,
      page: page.split('.').reversed.elementAt(1),
      auto: true,
    ));
  }

  void material() {
    for (final item in maps) {
      final map = resolve(item.expr);
      if (map is! SetOrMapLiteral) {
        note(item.source, 'nonliteral MaterialApp routes');
        continue;
      }
      for (final e in map.elements) {
        final source =
            '${item.source} ${e is MapLiteralEntry ? e.key.toSource() : 'collection element'}';
        if (e is MapLiteralEntry && e.value is FunctionExpression) {
          final body = (e.value as FunctionExpression).body;
          final expr = body is ExpressionFunctionBody
              ? body.expression
              : body is BlockFunctionBody &&
                    body.block.statements.length == 1 &&
                    body.block.statements.single is ReturnStatement
              ? (body.block.statements.single as ReturnStatement).expression
              : null;
          final match = RegExp(
            r'^(?:const |new )?(?:[a-z]\w*\.)?([A-Z]\w*)\(\)$',
          ).firstMatch(expr?.toSource() ?? '');
          if (match != null) {
            entries.add((
              source: source,
              path: e.key,
              page: match[1]!,
              auto: false,
            ));
            continue;
          }
        }
        note(source, 'expected direct zero-argument page builder');
      }
    }
  }

  Map<String, String> plan(bool workspace, Set<String> occupied) {
    material();
    final files = <String, String>{};
    final matched = <_Page>{};
    final patterns = <String, int>{};
    for (final e in entries) {
      final pattern = _pattern(_literal(resolve(e.path)) ?? '');
      patterns[pattern] = (patterns[pattern] ?? 0) + 1;
    }
    final types = <String>{};
    for (final e in entries) {
      final path = _literal(resolve(e.path));
      final source = '${e.source} ${path ?? e.path.toSource()}';
      try {
        final pages = (e.auto ? aliases : classes)[e.page];
        if (pages == null || pages.length != 1)
          throw FormatException('missing or ambiguous page ${e.page}');
        final page = pages.single;
        matched.add(page);
        if (path == null ||
            path == '/' ||
            !RegExp(
              r'^/(?:[a-zA-Z0-9_-]+|:[a-z]\w*)(?:/(?:[a-zA-Z0-9_-]+|:[a-z]\w*))*$',
            ).hasMatch(path))
          throw FormatException('dynamic, unsupported or reserved root path');
        if (patterns[_pattern(path)] != 1 || occupied.contains(_pattern(path)))
          throw FormatException('duplicate path pattern');
        final name = page.node.namePart.typeName.lexeme;
        if (!RegExp(r'^[A-Z][A-Za-z0-9]*$').hasMatch(name) ||
            !RegExp(r'^[\w/-]+\.dart$').hasMatch(page.file) ||
            (page.node.root as CompilationUnit).directives.any(
              (d) => d is PartOfDirective,
            ) ||
            page.node.abstractKeyword != null ||
            page.node.namePart.typeParameters != null ||
            !RegExp(
              r'^(?:Consumer|HookConsumer|Hook|StatefulHookConsumer)?(?:StatelessWidget|StatefulWidget|Widget)$',
            ).hasMatch(
              page.node.extendsClause?.superclass.toSource().split('.').last ??
                  '',
            ))
          throw FormatException('unsupported widget declaration or source');
        final member = _snake(
          name.replaceFirst(RegExp(r'(Page|Screen|View)$'), ''),
        );
        if (member.isEmpty ||
            'class return void new case if this true false null var final const enum import export extends in is for do try throw while switch with else default break continue super as catch finally rethrow assert part library async await yield'
                .split(' ')
                .contains(member))
          throw FormatException('invalid GX identifier');
        final type = 'Legacy${_pascal(member)}Page';
        final output = '$_module/pages/legacy_$member.dart';
        final result = _wrapper(page, type, member, path, e.auto);
        if (!types.add(type) || classes.containsKey(type))
          throw FormatException('wrapper name collision');
        routes.add({
          'source': source,
          'page': name,
          'file': page.file,
          'path': result.path,
          'id': 'legacy.$member',
          'status': workspace ? 'scan only' : 'denied pending review',
        });
        if (!workspace) files[output] = result.code;
      } on FormatException catch (err) {
        note(source, err.message);
      }
    }
    for (final alias in aliases.entries) {
      for (final page in alias.value) {
        if (!matched.contains(page))
          note(
            '${page.file} ${alias.key}',
            'no supported auto_route declaration',
          );
      }
    }
    return files;
  }
}

({String code, String path}) _wrapper(
  _Page page,
  String type,
  String member,
  String path,
  bool auto,
) {
  final members = page.node.body.members;
  final ctors = members.whereType<ConstructorDeclaration>();
  final ctor = ctors
      .where((c) => c.name == null || c.name!.lexeme == 'new')
      .firstOrNull;
  if (ctors.isNotEmpty && ctor == null)
    throw FormatException('no unnamed constructor');
  final fields = {
    for (final f in members.whereType<FieldDeclaration>())
      for (final v in f.fields.variables)
        v.name.lexeme: f.fields.type?.toSource(),
  };
  final placeholders = path
      .split('/')
      .where((s) => s.startsWith(':'))
      .map((s) => s.substring(1))
      .toList();
  final used = <String>{}, keys = <String>{};
  final args = <String>[], declarations = <String>[], params = ['super.key'];
  for (final param in ctor?.parameters.parameters ?? <FormalParameter>[]) {
    final name = param.name?.lexeme;
    if (name == 'key' && param.isOptionalNamed) continue;
    if (!auto && param.isOptional) continue;
    if (!auto ||
        name == null ||
        !param.isNamed ||
        !RegExp(r'^[a-z]\w*$').hasMatch(name))
      throw FormatException('unsupported constructor argument $name');
    final inner = param is DefaultFormalParameter ? param.parameter : param;
    final valueType = inner is FieldFormalParameter
        ? inner.type?.toSource() ?? fields[name]
        : inner is SimpleFormalParameter
        ? inner.type?.toSource()
        : null;
    if (valueType == null ||
        !RegExp(r'^(String|bool|int)\??$').hasMatch(valueType))
      throw FormatException('unsupported type for $name');
    var wire = name;
    bool? explicitPath;
    for (final a in param.metadata) {
      final label = a.name.toSource().split('.').last;
      if (![
            'PathParam',
            'QueryParam',
            'pathParam',
            'queryParam',
          ].contains(label) ||
          a.constructorName != null ||
          explicitPath != null)
        throw FormatException('unsupported annotation on $name');
      explicitPath = label.toLowerCase() == 'pathparam';
      final list = a.arguments?.arguments;
      if (list != null && list.isNotEmpty)
        wire = list.length == 1 ? _literal(list.single) ?? '' : '';
    }
    final isPath = placeholders.contains(wire);
    if (explicitPath != null && explicitPath != isPath)
      throw FormatException('path annotation mismatch $name');
    final key = _snake(wire);
    if (!RegExp(r'^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$').hasMatch(key) ||
        !keys.add(key) ||
        'original key build context widget class return void new case if this true false null var final const enum import export extends in is for do try throw while switch with else default break continue super as catch finally rethrow assert part library async await yield'
            .split(' ')
            .contains(key) ||
        !isPath && key != wire)
      throw FormatException('invalid or changed query/parameter key $wire');
    if (isPath) used.add(wire);
    final defaultValue = param is DefaultFormalParameter
        ? param.defaultValue
        : null;
    if (defaultValue != null && defaultValue is! NullLiteral)
      throw FormatException('non-null constructor default $name');
    final nullable = valueType.endsWith('?');
    if (nullable && isPath || !nullable && param.isOptional)
      throw FormatException('invalid nullability $name');
    declarations.add('  final $valueType $key;');
    params.add(
      "@${isPath ? 'Path' : 'Query'}Param('$key') ${nullable ? '' : 'required '}this.$key",
    );
    args.add('$name: $key');
  }
  if (used.length != placeholders.length)
    throw FormatException('unmatched or repeated placeholder');
  path = path
      .split('/')
      .map((s) => s.startsWith(':') ? ':${_snake(s.substring(1))}' : s)
      .join('/');
  final source = p.posix.relative(page.file, from: '$_module/pages');
  final code =
      '''import 'package:material_ui/material_ui.dart';
import 'package:gx_annotations/gx_annotations.dart';
import 'package:auto_route/auto_route.dart';
import '$source' as original;

@RoutePage()
@GxRoute(module: 'legacy', name: '$member', guards: [], path: '$path', external: false)
class $type extends StatelessWidget {
  const $type({${params.join(', ')}});
${declarations.join('\n')}
  @override
  Widget build(BuildContext context) => original.${page.node.namePart.typeName.lexeme}(${args.join(', ')});
}
''';
  if (parseString(content: code, throwIfDiagnostics: false).errors.isNotEmpty)
    throw FormatException('invalid generated syntax');
  return (code: code, path: path);
}
