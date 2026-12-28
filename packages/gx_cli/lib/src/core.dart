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
  final roots = <String>[];
  for (final m in group) {
    final pages = p.join(pr.source(m['id']), 'pages');
    final rel = p.relative(pages, from: dir).replaceAll('\\', '/');
    roots.add(rel);
    for (final file in files(pages, '.dart')) {
      if (file.path.endsWith('.gx.dart') || file.path.endsWith('.g.dart'))
        continue;
      final text = file.readAsStringSync();
      needsKey |=
          text.contains('super.key') &&
          (text.contains('@PathParam') || text.contains('@QueryParam'));
      imports.writeln(
        "import '${p.relative(file.path, from: p.join(dir, 'lib')).replaceAll('\\', '/')}';",
      );
    }
  }
  final path = p.join(dir, 'lib/gx_routes.dart');
  if (imports.isEmpty) {
    generated(path, '$marker\n', check);
    return;
  }
  generated(path, '''$marker
import 'package:auto_route/auto_route.dart';
${needsKey ? "import 'package:flutter/widgets.dart' show Key;" : ''}
$imports
part 'gx_routes.gr.dart';
@AutoRouterConfig(replaceInRouteName: 'Page,Route', generateForDir: ${jsonEncode(roots)})
class GxFeatureRouter extends RootStackRouter {
  @override
  List<AutoRoute> get routes => const [];
}
''', check);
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
    routes.writeln(
      "    AutoRoute(page: $alias.$name.page, path: '${row['path']}', fullMatch: true, guards: [policy('$id')]),",
    );
  }
  final hasRoot = pages.any((page) => page['path'] == '/');
  if (hasRoot)
    throw FormatException('The root / is reserved for the host landing page');
  generated(p.join(dir, 'lib/gx_router.dart'), '''$marker
import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gx_runtime/gx_runtime.dart';
$routeImports
class GxAppRouter extends RootStackRouter {
  GxAppRouter(this.registry, {this.home});
  final GxRegistry registry;
  final Widget? home;

  AutoRouteGuard policy(String id) => AutoRouteGuard.simple((resolver, router) async {
    final match = resolver.route;
    var allowed = false;
    try {
      final path = match.params.rawMap;
      final query = match.queryParams.rawMap;
      if (!query.keys.any(path.containsKey)) {
        await registry.authorize(id, {...path, ...query});
        allowed = true;
      }
    } catch (_) {
      // Fail closed. Permission checks never instantiate a page.
    }
    resolver.next(allowed);
  });

  RouterConfig<UrlState> gxConfig() => config(deepLinkBuilder: (link) {
    if (link.uri.path == '/') return link;
    try {
      registry.resolvePath(link.uri.toString(), external: true);
      return link;
    } catch (_) {
      return link.initial ? DeepLink.defaultPath : DeepLink.none;
    }
  });

  @override
  List<AutoRoute> get routes => [
${hasRoot ? '' : '''    NamedRouteDef(name: 'GxLanding', path: '/', initial: true,
        builder: (_, data) => home ?? const Scaffold(body: Center(child: Text('GX · Ready')))),'''}
$routes  ];
}
''', check);
}
