import 'dart:convert';

import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:build/build.dart';

/// Builds registration adapters and JSON metadata for annotated Dart libraries.
Builder gxBuilder(BuilderOptions options) => _GxBuilder();

class _GxBuilder implements Builder {
  @override
  final buildExtensions = const {
    '.dart': ['.gx.dart', '.gx.json'],
  };

  @override
  Future<void> build(BuildStep step) async {
    final input = step.inputId;
    if (input.path.endsWith('.gx.dart') ||
        !await step.resolver.isLibrary(input))
      return;
    final library = await step.inputLibrary;
    // A legacy guard library may contain helpers named *Guard. Its explicit
    // registration is authoritative; never silently replace it by discovery.
    if (input.path.contains('/guards/') &&
        library.topLevelFunctions.any((f) => f.name == 'registerGuard')) {
      for (final cls in library.classes) {
        for (final annotation in cls.metadata.annotations) {
          final type = annotation.computeConstantValue()?.type?.element;
          if (type?.name == 'GxGuard' &&
              type?.library?.uri.toString() ==
                  'package:gx_annotations/gx_annotations.dart') {
            throw StateError(
              '${input.path}: separate @GxGuard from legacy registerGuard',
            );
          }
        }
      }
      return;
    }
    final entries = <_Entry>[];
    final guards = [
      for (final cls in library.classes)
        if (_Guard.discover(cls) case final guard?) guard,
    ];
    final imports = <String, String>{};
    final helpers = <String>{};
    for (final element in <Element>[
      ...library.classes,
      ...library.topLevelFunctions,
    ]) {
      for (final annotation in element.metadata.annotations) {
        final value = annotation.computeConstantValue();
        final type = value?.type?.element;
        if (type?.library?.uri.toString() !=
            'package:gx_annotations/gx_annotations.dart')
          continue;
        if (type?.name == 'GxGuard' && element is! ClassElement) {
          throw StateError('GxGuard requires a class');
        }
        if (type?.name != 'GxRoute' && type?.name != 'GxAction') continue;
        final entry = _Entry(
          element,
          value!,
          type!.name == 'GxRoute',
          library,
          imports,
        );
        entry.adapter = input.changeExtension('.gx.dart').path.substring(4);
        if (!helpers.add(entry.helper))
          throw StateError('Duplicate helper: ${entry.helper}');
        entries.add(entry);
      }
    }
    if (entries.isEmpty && guards.isEmpty) return;
    final file = input.path.split('/').last;
    final suffix = _pascal(file.substring(0, file.length - 5));
    final installer = entries.isEmpty
        ? ''
        : '''
void registerGx$suffix(GxRegistry registry, GxServices services) {
${entries.map((e) => e.registration).join('\n')}
}
''';
    final code =
        '''// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:gx_runtime/gx_runtime.dart';
import ${_literal(Uri.encodeComponent(file))} as source;
${imports.entries.map((e) => 'import ${_literal(e.key)} as ${e.value};\n').join()}
${guards.map((g) => g.registration).join('\n')}$installer
${entries.where((e) => e.route && (e.enums.isNotEmpty || e.separators.isNotEmpty)).map((e) => '${e.factory}\n').join()}${entries.map((e) => e.client).join('\n')}
''';
    final json = const JsonEncoder.withIndent('  ').convert([
      for (final e in entries) e.metadata,
      for (final g in guards) g.metadata,
    ]);
    await step.writeAsString(
      input.changeExtension('.gx.dart'),
      '${code.trimRight()}\n',
    );
    await step.writeAsString(input.changeExtension('.gx.json'), '$json\n');
  }
}

String _literal(Object? value) => jsonEncode(value).replaceAll(r'$', r'\$');
String _pascal(String value) => value
    .split(RegExp('[^a-zA-Z0-9]+'))
    .where((s) => s.isNotEmpty)
    .map((s) => s[0].toUpperCase() + s.substring(1))
    .join();

bool _validCheck(ClassElement cls) {
  final method = cls.lookUpMethod(name: 'check', library: cls.library);
  if (method == null ||
      method.isStatic ||
      method.isAbstract ||
      method.typeParameters.isNotEmpty ||
      method.formalParameters.length != 1)
    return false;
  final param = method.formalParameters.single;
  final args = param.type;
  if (!param.isRequiredPositional ||
      args is! InterfaceType ||
      !args.isDartCoreMap ||
      args.nullabilitySuffix != NullabilitySuffix.none ||
      !args.typeArguments.first.isDartCoreString ||
      args.typeArguments.first.nullabilitySuffix != NullabilitySuffix.none ||
      args.typeArguments.last is! DynamicType)
    return false;
  var result = method.returnType;
  if (result is InterfaceType &&
      result.nullabilitySuffix == NullabilitySuffix.none &&
      (result.isDartAsyncFuture || result.isDartAsyncFutureOr)) {
    result = result.typeArguments.single;
  }
  return result.isDartCoreBool &&
      result.nullabilitySuffix == NullabilitySuffix.none;
}

String _guardId(String name) => name
    .replaceFirst(RegExp(r'Guard$'), '')
    .replaceAllMapped(RegExp(r'([A-Z]+)([A-Z][a-z])'), (m) => '${m[1]}_${m[2]}')
    .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]}_${m[2]}')
    .toLowerCase();

class _Guard {
  _Guard(this.target, this.id, this.dependsOn, this.arguments);
  final String target, id;
  final List<String> dependsOn, arguments;

  static String reference(DartObject value, String owner) {
    final legacy = value.toStringValue();
    if (legacy != null) return legacy;
    final type = value.toTypeValue();
    final cls = type?.element;
    if (cls is ClassElement &&
        type?.nullabilitySuffix == NullabilitySuffix.none) {
      final guard = discover(cls);
      if (guard != null) return guard.id;
    }
    throw StateError(
      '$owner: invalid guard $value; expected a string, @GxGuard class, GxRouteGuard implementation or *Guard with check(Map<String, dynamic>)',
    );
  }

  // Discovery is local to the defining library, never driven by page count.
  static _Guard? discover(ClassElement cls) {
    final name = cls.displayName;
    DartObject? annotation;
    for (final a in cls.metadata.annotations) {
      final value = a.computeConstantValue();
      final type = value?.type?.element;
      if (type?.name == 'GxGuard' &&
          type?.library?.uri.toString() ==
              'package:gx_annotations/gx_annotations.dart') {
        if (annotation != null) throw StateError('$name: duplicate GxGuard');
        annotation = value;
      }
    }
    if (annotation == null) {
      if (cls.isAbstract || cls.isPrivate) return null;
      final implementsGuard = cls.allSupertypes.any(
        (t) =>
            t.element.name == 'GxRouteGuard' &&
            t.element.library.uri.toString() ==
                'package:gx_runtime/gx_runtime.dart',
      );
      if (!implementsGuard && !(name.endsWith('Guard') && _validCheck(cls)))
        return null;
    }
    if (cls.isPrivate ||
        cls.isAbstract ||
        cls.typeParameters.isNotEmpty ||
        !_validCheck(cls)) {
      throw StateError(
        '$name: expected a public concrete non-generic guard with FutureOr<bool> check(Map<String, dynamic> args)',
      );
    }
    final id = annotation?.getField('id')?.toStringValue() ?? _guardId(name);
    if (id.trim().isEmpty) throw StateError('$name: empty guard id');
    final dependencies =
        annotation?.getField('dependsOn')?.toListValue() ??
        const <DartObject>[];
    final ctor = cls.unnamedConstructor;
    if (ctor == null)
      throw StateError('$name: guard requires an unnamed constructor');
    final arguments = <String>[];
    for (final p in ctor.formalParameters.where((p) => p.isRequired)) {
      if (p.type is! InterfaceType ||
          p.type.nullabilitySuffix != NullabilitySuffix.none ||
          p.isPrivate) {
        throw StateError(
          '$name: unsupported guard dependency ${p.displayName} (${p.type})',
        );
      }
      // Contextual inference resolves the exact type, even for prefixed imports.
      arguments.add('${p.isNamed ? '${p.displayName}: ' : ''}locator.get()');
    }
    return _Guard(name, id, [
      for (final dep in dependencies) dep.toStringValue()!,
    ], arguments);
  }

  Map<String, Object> get metadata => {
    'kind': 'guard',
    'id': id,
    'target': target,
    'dependsOn': dependsOn,
  };

  String get registration =>
      '''
void register$target(GxRegistry registry, GxServices services) {
  final locator = services.locator;
  registry.addGuard(${_literal(id)}, (args) {
    if (!locator.isRegistered<source.$target>()) {
      services.register<source.$target>(source.$target(${arguments.join(', ')}));
    }
    return locator.get<source.$target>().check(args);
  }, dependsOn: const <String>${_literal(dependsOn)});
}
''';
}

class _Param {
  _Param(
    FormalParameterElement p,
    String id,
    LibraryElement owner,
    Map<String, String> imports,
  ) : name = p.displayName,
      required = p.isRequiredNamed {
    final t = p.type;
    final nullable = t.nullabilitySuffix == NullabilitySuffix.question;
    final element = t.element;
    String base;
    if (!p.isNamed || name.startsWith('_'))
      throw StateError('$id: unsupported parameter $name ($t)');
    if (t.isDartCoreString) {
      base = 'String';
    } else if (t.isDartCoreInt) {
      base = 'int';
    } else if (t.isDartCoreBool) {
      base = 'bool';
    } else if (t is InterfaceType &&
        t.isDartCoreList &&
        t.typeArguments.single.isDartCoreString &&
        t.typeArguments.single.nullabilitySuffix == NullabilitySuffix.none) {
      base = 'List<String>';
    } else if (element is EnumElement &&
        !element.isPrivate &&
        element.typeParameters.isEmpty) {
      base = element.displayName;
      enumValues = element.constants.map((e) => e.displayName).toList();
      final lib = element.library;
      final prefix = lib == owner
          ? 'source'
          : imports.putIfAbsent(
              lib.uri.toString(),
              () => 'gxEnum${imports.length}',
            );
      enumType = '$prefix.$base';
    } else {
      throw StateError(
        '$id: unsupported parameter $name ($t); expected a named int, String, bool, List<String> or public enum',
      );
    }
    final suffix = nullable ? '?' : '';
    type = '$base$suffix';
    dartType = '${enumType ?? base}$suffix';
    if (p.hasDefaultValue) {
      final v = p.computeConstantValue();
      final raw = v?.toStringValue() ?? v?.toIntValue() ?? v?.toBoolValue();
      if (raw == null && !(nullable && v?.isNull == true))
        throw StateError(
          '$id: unsupported default for $name; use a primitive constant or null',
        );
      fallback = _literal(raw);
    } else if (!nullable && !required) {
      throw StateError('$id: $name requires a default value or required');
    }
  }
  final String name;
  final bool required;
  late final String type, dartType;
  String? fallback, enumType;
  List<String>? enumValues;
}

class _Entry {
  final bool route;
  final String target;
  late String adapter;
  final List<_Param> params = [];
  late final String id, helper;
  late final List<String> guards;
  String? path;
  bool external = false;
  bool returnsVoid = false;

  final separators = <String, String>{};
  final bindings = <String>[];
  _Entry(
    Element element,
    DartObject value,
    this.route,
    LibraryElement owner,
    Map<String, String> imports,
  ) : target = element.displayName {
    String field(String key) => value.getField(key)!.toStringValue()!;
    final module = field('module');
    final name = field('name');
    id = '$module.$name';
    helper = '${route ? 'open' : 'invoke'}${_pascal(module)}${_pascal(name)}';
    guards = [
      for (final g in value.getField('guards')!.toListValue()!)
        _Guard.reference(g, id),
    ];
    if (element.isPrivate || _pascal(module).isEmpty || _pascal(name).isEmpty)
      throw StateError('$id: invalid name or private target $target');
    final ExecutableElement callable;
    if (route && element is ClassElement) {
      final ctor = element.unnamedConstructor;
      if (ctor == null || (element.isAbstract && !ctor.isFactory))
        throw StateError('$id: expected callable unnamed constructor');
      callable = ctor;
      path = field('path');
      external = value.getField('external')!.toBoolValue()!;
    } else if (!route && element is TopLevelFunctionElement) {
      callable = element;
      returnsVoid = element.returnType is VoidType;
    } else {
      throw StateError(
        '$id: GxRoute requires a class and GxAction a top-level function',
      );
    }
    for (final p in callable.formalParameters) {
      if (route && p.displayName == 'key' && p.isOptionalNamed) continue;
      if (route && p.displayName == 'key')
        throw StateError('$id: key must be optional and named');
      params.add(_Param(p, id, owner, imports));
      if (route) {
        for (final a in p.metadata.annotations) {
          final annotation = a.computeConstantValue();
          final type = annotation?.type?.element;
          if (type?.name != 'PathParam' && type?.name != 'QueryParam') continue;
          final key =
              annotation?.getField('name')?.toStringValue() ?? p.displayName;
          if (key != p.displayName)
            throw StateError(
              '$id: AutoRoute alias $key must match ${p.displayName}',
            );
          if (type?.name == 'PathParam') bindings.add(key);
          if (type?.name == 'QueryParam' && path!.split('/').contains(':$key'))
            throw StateError('$id: query $key is a path variable');
        }
      }
    }
    for (final e
        in (value.getField('separators')?.toMapValue() ?? {}).entries) {
      final key = e.key!.toStringValue()!,
          delimiter = e.value!.toStringValue()!;
      if (!params.any(
            (p) => p.name == key && p.type.startsWith('List<String>'),
          ) ||
          delimiter.runes.length != 1 ||
          delimiter.trim().isEmpty)
        throw StateError('$id: invalid separator for $key');
      separators[key] = delimiter;
    }
    for (final p in params) {
      if (p.type.startsWith('List<String>') && !separators.containsKey(p.name))
        throw StateError('$id: declare separators for ${p.name}');
    }
    final segments = <String>{};
    for (final segment in path?.split('/') ?? <String>[]) {
      if (!segment.startsWith(':')) continue;
      final key = segment.substring(1);
      if (!segments.add(key) ||
          !params.any(
            (p) =>
                p.name == key &&
                p.required &&
                !p.type.endsWith('?') &&
                !p.type.startsWith('List<'),
          ))
        throw StateError('$id: invalid or repeated path parameter $segment');
    }
    if (bindings.isNotEmpty &&
        (bindings.length != segments.length || !segments.containsAll(bindings)))
      throw StateError('$id: path bindings do not match $path');
    if (bindings.isEmpty) bindings.addAll(segments);
  }

  Map<String, Object?> get defaults => {
    for (final p in params)
      if (p.fallback != null)
        p.name: jsonDecode(p.fallback!.replaceAll(r'\$', r'$')),
  };
  Map<String, List<String>> get enums => {
    for (final p in params)
      if (p.enumValues != null) p.name: p.enumValues!,
  };

  Map<String, String> get types => {for (final p in params) p.name: p.type};
  Map<String, Object?> get metadata => {
    'id': id,
    'target': target,
    'kind': route ? 'route' : 'action',
    if (route) ...{'path': path, 'external': external},
    'guards': guards,
    'params': types,
    if (route && (enums.isNotEmpty || separators.isNotEmpty))
      'adapter': adapter,
    if (bindings.isNotEmpty) 'pathParams': bindings,
    if (defaults.isNotEmpty) 'defaults': defaults,
    if (separators.isNotEmpty) 'separators': separators,
    if (enums.isNotEmpty) 'enums': enums,
    'required': [
      for (final p in params)
        if (p.required) p.name,
    ],
  };

  String argument(_Param p) {
    final key = _literal(p.name);
    final cast = 'args[$key] as ${p.dartType}';
    if (p.fallback != null)
      return 'args.containsKey($key) ? $cast : ${p.fallback}';
    return cast;
  }

  String get factory => [
    'source.$target create$target(Map<String,dynamic> args) => source.$target(${params.map((p) => '${p.name}: ${argument(p)}').join(', ')});',
    for (final p in params)
      if (p.enumType != null)
        '${p.enumType} decode${target}${_pascal(p.name)}(String value) => ${p.enumType}.values.byName(value);',
  ].join('\n');

  String get registration {
    final call =
        'source.$target(${params.map((p) => '${p.name}: ${argument(p)}').join(', ')})';
    final requiredNullable = [
      for (final p in params)
        if (p.required && p.type.endsWith('?')) p.name,
    ];
    final options = <String>[
      if (defaults.isNotEmpty) 'defaults: ${_literal(defaults)}',
      if (separators.isNotEmpty) 'separators: ${_literal(separators)}',
      if (enums.isNotEmpty)
        "enums: {${params.where((p) => p.enumType != null).map((p) => '${_literal(p.name)}: ${p.enumType}.values').join(', ')}}",
      if (requiredNullable.isNotEmpty)
        "requiredKeys: {${requiredNullable.map(_literal).join(', ')}}",
    ];
    final handler = returnsVoid ? '{ $call; return null; }' : '=> $call';
    return '''  registry.${route ? 'addRoute' : 'addAction'}(
    id: ${_literal(id)},${route ? '\n    path: ${_literal(path)}, external: $external,' : ''}
    guards: <String>${_literal(guards)},
    params: <String, String>${_literal(types)},${options.isEmpty ? '' : '\n    options: const GxParameters(${options.join(', ')}),'}
    handler: (Map<String, dynamic> args) $handler,
  );''';
  }

  String get client {
    var registry = 'registry';
    while (params.any((p) => p.name == registry)) {
      registry = '_$registry';
    }
    final named = params
        .map(
          (p) =>
              '${p.required ? 'required ' : ''}${p.dartType} ${p.name}${p.fallback == null ? '' : ' = ${p.fallback}'}',
        )
        .join(', ');
    final args = params.map((p) => '${_literal(p.name)}: ${p.name}').join(', ');
    return '''Future<Object?> $helper(GxRegistry $registry${named.isEmpty ? '' : ', {$named}'}) =>
    $registry.${route ? 'open' : 'invoke'}(${_literal(id)}, args: <String, dynamic>{$args});
''';
  }
}
