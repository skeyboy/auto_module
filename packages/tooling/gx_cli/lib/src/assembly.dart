part of '../gx_cli.dart';

void generated(String file, String value, bool check) {
  final output = File(file);
  if (output.existsSync()) {
    final current = output.readAsStringSync();
    if (current == value) return;
    if (file.endsWith('.dart') && !current.startsWith(marker))
      throw StateError('Not GX-owned: $file');
  }
  if (check) throw StateError('Missing or stale $file; run gx generate');
  output.parent.createSync(recursive: true);
  output.writeAsStringSync(value);
}

List<File> files(String root, String suffix) {
  final d = Directory(root);
  if (!d.existsSync()) return [];
  return d
      .listSync(recursive: true, followLinks: false)
      .whereType<File>()
      .where((f) => f.path.endsWith(suffix))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));
}

List<Map<String, dynamic>> validateGraph(List<Map<String, dynamic>> modules) {
  final ordered = <Map<String, dynamic>>[];
  final providers = <String, String>{};
  for (final m in modules) {
    for (final feature in strings(m['provides'])) {
      if (providers.containsKey(feature))
        throw StateError('Duplicate capability $feature');
      providers[feature] = m['id'];
    }
  }
  final pending = [...modules];
  final ready = <String>{};
  while (pending.isNotEmpty) {
    final i = pending.indexWhere(
      (m) => ready.containsAll(strings(m['requires'])),
    );
    if (i < 0)
      throw StateError(
        'Missing or cyclic dependencies: ${pending.map((m) => "${m['id']}: ${strings(m['requires']).toSet().difference(ready)}")}',
      );
    ordered.add(pending[i]);
    ready.addAll(strings(pending.removeAt(i)['provides']));
  }
  return ordered;
}

/// Builds the module graph and host registries, or compares existing outputs.
Future<void> assemble(
  Project pr, {
  required bool check,
  required bool offline,
}) async {
  final modules = pr.modules;
  for (final m in modules) {
    validateApps(strings(m['targets']), pr.single);
    if (!pr.apps.toSet().containsAll(strings(m['targets'])))
      throw FormatException('Invalid targets for ${m['id']}');
  }
  for (final app in pr.apps) {
    validateGraph(
      modules.where((m) => strings(m['targets']).contains(app)).toList(),
    );
  }
  await prepareContracts(pr, modules, check);
  if (pr.single) {
    routerSource(pr, pr.root.path, modules, check);
  } else {
    for (final m in modules) {
      routerSource(pr, pr.moduleDir(m['id']), [m], check);
    }
  }
  if (!check) {
    await process(pr.root.path, 'flutter', [
      'pub',
      'get',
      if (offline) '--offline',
    ]);
    for (final dir
        in pr.single
            ? [pr.root.path]
            : modules.map((m) => pr.moduleDir(m['id']))) {
      print('Building ${p.basename(dir)}');
      await process(dir, 'dart', ['run', 'build_runner', 'build']);
    }
  }
  contractSource(pr, modules, check);
  for (final app in pr.apps) {
    final selected = validateGraph(
      modules.where((m) => strings(m['targets']).contains(app)).toList(),
    );
    final imports = StringBuffer(), body = StringBuffer();
    final manifest = <dynamic>[];
    final ids = <String>{},
        patterns = <String>{},
        guards = <String>{},
        needed = <String>{};
    var i = 0;
    for (final m in selected) {
      final String id = m['id'];
      final src = pr.source(id);
      final prefix = modulePrefix(pr, id);
      String use(String rel) {
        final key = 'm${i++}';
        imports.writeln("import '$prefix/$rel' as $key;");
        return key;
      }

      final services = use('services.dart');
      final policies = strings(m['guards']);
      needed.addAll(policies);
      body.writeln(
        '''    GxModule(id: ${jsonEncode(id)}, requires: ${jsonEncode(m['requires'])}, provides: ${jsonEncode(m['provides'])}, install: (services, registry) {
      $services.installServices(services);''',
      );
      if (policies.isNotEmpty)
        body.writeln(
          "      registry.addModuleGuards('$id', ${jsonEncode(policies)});",
        );
      for (final guard in files(p.join(src, 'guards'), '.dart')) {
        final key = identifier(p.basenameWithoutExtension(guard.path));
        if (!guards.add(key)) throw StateError('Duplicate guard $key');
        body.writeln(
          '      ${use('guards/$key.dart')}.registerGuard(registry, services);',
        );
      }
      for (final folder in ['pages', 'actions']) {
        for (final source in files(p.join(src, folder), '.dart')) {
          if (source.path.endsWith('.gx.dart') ||
              source.path.endsWith('.g.dart'))
            continue;
          final base = p.withoutExtension(source.path);
          final meta = File('$base.gx.json');
          if (!meta.existsSync() || !File('$base.gx.dart').existsSync())
            throw StateError('Missing GX outputs for ${source.path}');
          final rel = p.relative(base, from: src).replaceAll('\\', '/');
          final handle = use('$rel.gx.dart');
          body.writeln(
            '      $handle.registerGx${pascal(p.basename(base))}(registry, services);',
          );
          final list = jsonDecode(meta.readAsStringSync()) as List;
          for (final row in list) {
            final String key = row['id'];
            if (!key.startsWith('$id.') || !ids.add(key))
              throw StateError('Duplicate or mismatched ID: $key');
            if (row['path'] != null) {
              final pattern = routePath(
                row['path'],
              ).replaceAll(RegExp(r':[a-z0-9_]+'), ':');
              if (!patterns.add(pattern))
                throw StateError('Ambiguous route $pattern');
            }
            final checks = {...policies, ...strings(row['guards'] ?? [])};
            needed.addAll(checks);
            manifest.add({...row as Map, 'guards': checks.toList()});
          }
        }
      }
      body.writeln('    }),');
    }
    final builtins =
        needed
            .where(
              (g) =>
                  g == 'signed_in' ||
                  g.startsWith('role_') ||
                  g.startsWith('permission_'),
            )
            .toList()
          ..sort();
    if (builtins.any(guards.contains))
      throw StateError('Reserved permission guard');
    guards.addAll(builtins);
    if (!guards.containsAll(needed))
      throw StateError('$app: missing guards ${needed.difference(guards)}');
    final dir = pr.appDir(app);
    hostCore(pr, app, selected, manifest, check);
    navigatorSource(pr, dir, manifest, check);
    generated(p.join(dir, 'lib/gx_app.dart'), '''$marker
import 'package:auto_route/auto_route.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:gx_runtime/gx_runtime.dart';
import 'package:gx_routing/gx_routing.dart';
import 'gx_navigators.dart';
import 'gx_di.dart';
import 'gx_router.dart';
$imports
${pluginImports(pr)}
${pluginWrapper(pr)}
Future<GxAppRouter> bootstrapGx({GetIt? container, Widget? home}) async {
  final locator = container ?? GetIt.I;
  final registry = GxRegistry();
  final services = GxServices(locator);
  if(!locator.isRegistered<GxSession>()) {
    locator.registerSingleton<GxSession>(GxSession(),dispose:(session)=>session.dispose());
  }
  final session=locator<GxSession>();
  installSessionGuards(registry,session,${jsonEncode(builtins)});
  final router = GxAppRouter(registry, session, home: home);
  registerNavigators(locator,router);
  locator.registerSingleton<RootStackRouter>(router);
  locator.registerSingleton<GxRegistry>(registry);
${pluginSetup(pr)}
  await configureGx(locator);
  installModules([
$body  ], services, registry);
  return router;
}
''', check);
    generated(
      p.join(dir, 'gx_manifest.json'),
      '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
      check,
    );
    if (!check) await process(dir, 'dart', ['run', 'build_runner', 'build']);
    print('$app: ${selected.length} modules, ${manifest.length} endpoints');
  }
}
