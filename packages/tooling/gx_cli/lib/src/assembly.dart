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

List<Map<String, dynamic>> validateGraph(List<Map<String, dynamic>> modules) =>
    contracts.validateGraph(modules);

/// Collect a module's builder output once, regardless of its target count.
class _ModuleOutput {
  final guards = <({String name, String source})>[];
  final registrations = <({String path, String function})>[];
  final endpoints = <Map<String, dynamic>>[];

  _ModuleOutput(String src) {
    String relative(String path) =>
        p.relative(path, from: src).replaceAll('\\', '/');
    for (final guard in files(p.join(src, 'guards'), '.dart')) {
      final name = identifier(p.basenameWithoutExtension(guard.path));
      guards.add((name: name, source: guard.readAsStringSync()));
      registrations.add((
        path: relative(guard.path),
        function: 'registerGuard',
      ));
    }
    for (final folder in ['pages', 'actions']) {
      for (final source in files(p.join(src, folder), '.dart')) {
        if (source.path.endsWith('.gx.dart') || source.path.endsWith('.g.dart'))
          continue;
        final base = p.withoutExtension(source.path);
        final meta = File('$base.gx.json');
        if (!meta.existsSync() || !File('$base.gx.dart').existsSync()) {
          throw StateError('Missing GX outputs for ${source.path}');
        }
        registrations.add((
          path: '${relative(base)}.gx.dart',
          function: 'registerGx${pascal(p.basename(base))}',
        ));
        final rows = jsonDecode(meta.readAsStringSync());
        if (rows is! List || rows.any((row) => row is! Map<String, dynamic>)) {
          throw FormatException('Invalid GX metadata: ${meta.path}');
        }
        endpoints.addAll(rows.cast<Map<String, dynamic>>());
      }
    }
  }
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
  final targets = {
    for (final app in pr.apps)
      app: modules.where((m) => strings(m['targets']).contains(app)).toList(),
  };
  for (final selected in targets.values) {
    validateGraph(selected);
  }
  // Builds need package stubs and AutoRoute inputs, not generated contracts.
  Future<void> prepare() async {
    await prepareContracts(pr, modules, check);
    if (pr.single) {
      routerSource(pr, pr.root.path, modules, check);
    } else {
      for (final m in modules) {
        routerSource(pr, pr.moduleDir(m['id']), [m], check);
      }
    }
  }

  if (!check) {
    await prepare();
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
  final outputs = <String, _ModuleOutput>{
    for (final m in modules) m['id']: _ModuleOutput(pr.source(m['id'])),
  };
  const validator = contracts.ContractValidator();
  final plans = {
    for (final target in targets.entries)
      target.key: validator.validate(
        target.key,
        target.value,
        endpoints: outputs.map((id, output) => MapEntry(id, output.endpoints)),
        guards: outputs.map((id, output) => MapEntry(id, output.guards)),
        externalGuards: strings(pr.config['externalGuards'] ?? []),
      ),
  };
  if (check) await prepare();
  contractSource(pr, modules, check);
  for (final app in pr.apps) {
    final (:manifest, :builtins, modules: selected) = plans[app]!;
    final imports = StringBuffer(), body = StringBuffer();
    var i = 0;
    for (final m in selected) {
      final String id = m['id'];
      final prefix = modulePrefix(pr, id);
      String use(String rel) {
        final key = 'm${i++}';
        imports.writeln("import '$prefix/$rel' as $key;");
        return key;
      }

      final services = use('services.dart');
      final policies = strings(m['guards']);
      body.writeln(
        '''    GxModule(id: ${jsonEncode(id)}, requires: ${jsonEncode(m['requires'])}, provides: ${jsonEncode(m['provides'])}, install: (services, registry) {
      $services.installServices(services);''',
      );
      if (policies.isNotEmpty)
        body.writeln(
          "      registry.addModuleGuards('$id', ${jsonEncode(policies)});",
        );
      for (final registration in outputs[id]!.registrations) {
        body.writeln(
          '      ${use(registration.path)}.${registration.function}(registry, services);',
        );
      }
      body.writeln('    }),');
    }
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
  if(locator.isRegistered<RootStackRouter>())throw StateError('RootStackRouter already registered');
  return bootstrapInScope(locator,()=>_initializeGx(locator,home));
}

Future<GxAppRouter> _initializeGx(GetIt locator, Widget? home) async {
  final registry = GxRegistry();
  final services = GxServices(locator);
  if(!locator.isRegistered<GxSession>()) {
    locator.registerSingleton<GxSession>(GxSession(),dispose:(session)=>session.dispose());
  }
  final session=locator<GxSession>();
  installSessionGuards(registry,session,${jsonEncode(builtins)});
  final router = GxAppRouter(registry, session, home: home);
  locator.registerSingleton<RootStackRouter>(router,dispose:(router)=>router.dispose());
  registerNavigators(locator,router);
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
