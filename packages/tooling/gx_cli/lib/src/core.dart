part of '../gx_cli.dart';

String modulePrefix(Project pr, String id) => pr.single
    ? '${pr.config['adopted'] == true ? 'gx_modules' : 'modules'}/$id'
    : 'package:${pr.package(id)}';

// AutoRoute emits the strongly typed classes into a module-local part file.
void routerSource(
  Project pr,
  String dir,
  List<Map<String, dynamic>> group,
  bool check,
) {
  final imports = StringBuffer();
  var needsKey = false;
  var needsCollection = false;
  final roots = <String>[];
  for (final m in group) {
    final pages = p.join(pr.source(m['id']), 'pages');
    final rel = p.relative(pages, from: dir).replaceAll('\\', '/');
    roots.add(rel);
    for (final file in files(pages, '.dart')) {
      if (file.path.endsWith('.gx.dart') || file.path.endsWith('.g.dart'))
        continue;
      final text = file.readAsStringSync();
      needsCollection |=
          RegExp(r'\bList\s*<\s*String\s*>').hasMatch(text) &&
          text.contains('separators:');
      needsKey |=
          text.contains('super.key') &&
          (text.contains('@PathParam') || text.contains('@QueryParam'));
      imports.writeln(
        "import '${p.relative(file.path, from: p.join(dir, 'lib')).replaceAll('\\', '/')}';",
      );
    }
  }
  if (needsCollection) {
    final file = p.join(dir, 'pubspec.yaml');
    if (readMap(file)['dependencies']['collection'] == null) {
      if (check) throw StateError('Missing collection dependency: $file');
      update(file, ['dependencies', 'collection'], '^1.19.1');
    }
  }
  final path = p.join(dir, 'lib/gx_routes.dart');
  if (imports.isEmpty) {
    generated(path, '$marker\n', check);
    return;
  }
  generated(path, '''$marker
import 'package:auto_route/auto_route.dart';
${needsCollection ? "import 'package:collection/collection.dart' show ListEquality;\n" : ''}${needsKey ? "import 'package:flutter/widgets.dart' show Key;" : ''}
$imports
part 'gx_routes.gr.dart';
@AutoRouterConfig(replaceInRouteName: 'Page,Route', generateForDir: ${jsonEncode(roots)})
class GxFeatureRouter extends RootStackRouter {
  @override
  List<AutoRoute> get routes => const [];
}
''', check);
}

String adapterPath(Project pr, Map row) {
  final adapter = row['adapter'];
  if (adapter is! String ||
      !RegExp(
        r'^(?:[a-zA-Z0-9_]+/)*[a-zA-Z0-9_]+\.gx\.dart$',
      ).hasMatch(adapter))
    throw FormatException('Invalid generated adapter for ${row['id']}');
  return pr.single
      ? adapter
      : 'package:${pr.package((row['id'] as String).split('.').first)}/$adapter';
}

void hostCore(
  Project pr,
  String app,
  List<Map<String, dynamic>> modules,
  List<dynamic> manifest,
  bool check,
) {
  final dir = pr.appDir(app);
  final imports = StringBuffer(),
      external = StringBuffer(),
      routes = StringBuffer();
  final seen = <String>{};
  for (final m in modules) {
    final String id = m['id'];
    if (!pr.single) {
      imports.writeln(
        "import 'package:${pr.package(id)}/gx_injection.module.dart';",
      );
      external.writeln(
        '    ExternalModule(${pascal(pr.package(id))}PackageModule),',
      );
    }
  }
  final restricted = pr.config['adopted'] == true;
  final scopes = restricted ? "generateForDir: ['lib/gx_modules']," : '';
  generated(p.join(dir, 'lib/gx_di.dart'), '''$marker
import 'package:get_it/get_it.dart';
import 'package:injectable/injectable.dart';
import 'gx_di.config.dart';
$imports
@lazySingleton
class GxHost {
  String get target => '$app';
}

@InjectableInit(initializerName: 'initGx', $scopes externalPackageModulesBefore: [
$external  ])
Future<void> configureGx(GetIt locator) async {
  await Future.sync(() => locator.initGx());
}
''', check);
  final routeImports = StringBuffer();
  final pages = manifest.where((e) => e['kind'] == 'route').toList()
    ..sort((a, b) {
      final aa = (a['path'] as String).split('/'),
          bb = (b['path'] as String).split('/');
      for (var i = 0; i < aa.length && i < bb.length; i++) {
        if (aa[i].startsWith(':') != bb[i].startsWith(':'))
          return aa[i].startsWith(':') ? 1 : -1;
      }
      return (a['path'] as String).compareTo(b['path']);
    });
  final labels = <String, String>{};
  String? login;
  for (final m in modules) {
    final id = m['id'];
    for (final tab in (m['tabs'] as Map? ?? {}).entries) {
      labels['$id.${tab.key}'] = tab.value as String;
    }
    if (m['login'] != null) {
      if (login != null) throw StateError('Multiple login routes in $app');
      login = '$id.${m['login']}';
    }
  }
  final order = pr.config['tabs']?[app] != null
      ? strings(pr.config['tabs'][app])
      : labels.keys.toList();
  if (order.toSet().length != order.length ||
      !labels.keys.toSet().containsAll(order) ||
      order.length == 1)
    throw StateError('Expected zero or at least two unique tab IDs for $app');
  final tabEntries = <String, String>{};
  String? loginPath;
  for (final row in pages) {
    final String id = row['id'];
    final mod = identifier(id.split('.').first);
    identifier(id.split('.').last);
    final String target = row['target'];
    if (!RegExp(r'^[A-Z][a-zA-Z0-9]*Page$').hasMatch(target))
      throw StateError('Expected <Name>Page: $target');
    final name = '${target.substring(0, target.length - 4)}Route';
    final alias = pr.single ? 'single' : 'route$mod';
    if (seen.add(alias))
      routeImports.writeln(
        "import '${pr.single ? 'gx_routes.dart' : 'package:${pr.package(mod)}/gx_routes.dart'}' as $alias;",
      );
    if (id == login) {
      if ((row['guards'] as List).isNotEmpty ||
          (row['params'] as Map).isNotEmpty ||
          order.contains(id))
        throw StateError(
          'Login must be a public, argument-free standalone page',
        );
      loginPath = row['path'];
    }
    if (order.contains(id)) {
      if ((row['params'] as Map).isNotEmpty ||
          id == order.first && (row['guards'] as List).isNotEmpty)
        throw StateError(
          'Tabs cannot have parameters; first tab must be public',
        );
      final label = jsonEncode(labels[id]).replaceAll(r'$', r'\$');
      tabEntries[id] = "GxTab('$id',$label,'${row['path']}',$alias.$name.page)";
    } else {
      var page = '$alias.$name.page';
      if (row['enums'] != null || row['separators'] != null) {
        final codec = 'adapter_${id.replaceAll('.', '_')}';
        routeImports.writeln("import '${adapterPath(pr, row)}' as $codec;");
        page =
            "$page.copyWith(builder: (data) => $codec.create$target(registry.decodeRoute('$id', {...data.params.rawMap, ...data.queryParams.rawMap})))";
      }
      routes.writeln(
        "    AutoRoute(page: $page, path: '${row['path']}', fullMatch: true, guards: [policy('$id')]),",
      );
    }
  }
  if (login != null && loginPath == null ||
      !tabEntries.keys.toSet().containsAll(order))
    throw StateError('Missing configured login/tab page for $app');
  if (pages.any((page) => page['path'] == '/'))
    throw FormatException('The root / is reserved for the host landing page');
  generated(p.join(dir, 'lib/gx_router.dart'), """$marker
import 'package:auto_route/auto_route.dart';
import 'package:gx_routing/gx_routing.dart';
$routeImports
class GxAppRouter extends GxRouter {
  GxAppRouter(super.registry, super.session, {super.home}) : super(desktop: ${app == 'desktop'}, loginPath: ${jsonEncode(loginPath)});
  @override
  List<GxTab> get tabs => [${order.map((id) => tabEntries[id]).join(', ')}];
  @override
  List<AutoRoute> get pages => [
$routes  ];
}
""", check);
}
