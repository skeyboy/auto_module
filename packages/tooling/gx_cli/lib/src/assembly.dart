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
  final objectGuards = <({String id, List<String> dependsOn})>[];
  final registrations = <({String path, String function})>[];
  final endpoints = <Map<String, dynamic>>[];

  _ModuleOutput(String src) {
    String relative(String path) =>
        p.relative(path, from: src).replaceAll('\\', '/');
    for (final folder in ['guards', 'pages', 'actions']) {
      for (final source in files(p.join(src, folder), '.dart')) {
        if (_generatedDart(source.path)) continue;
        final base = p.withoutExtension(source.path);
        final meta = File('$base.gx.json');
        if (folder == 'guards' && !meta.existsSync()) {
          final name = identifier(p.basename(base));
          guards.add((name: name, source: source.readAsStringSync()));
          registrations.add((
            path: relative(source.path),
            function: 'registerGuard',
          ));
          continue;
        }
        if (!meta.existsSync() || !File('$base.gx.dart').existsSync())
          throw StateError('Missing GX outputs for ${source.path}');
        final rows = jsonDecode(meta.readAsStringSync());
        if (rows is! List ||
            rows.isEmpty ||
            rows.any((r) => r is! Map<String, dynamic>))
          throw FormatException('Invalid metadata: ${meta.path}');
        final path = '${relative(base)}.gx.dart';
        var hasEndpoints = false;
        for (final row in rows.cast<Map<String, dynamic>>()) {
          if (row['kind'] == 'guard') {
            final String target = row['target'];
            if (!RegExp(r'^[A-Za-z][A-Za-z0-9_]*$').hasMatch(target))
              throw FormatException('Invalid guard class: $target');
            objectGuards.add((
              id: row['id'] as String,
              dependsOn: strings(row['dependsOn'] ?? []),
            ));
            registrations.add((path: path, function: 'register$target'));
          } else {
            if (folder == 'guards')
              throw StateError('Unexpected endpoint in ${source.path}');
            endpoints.add(row);
            hasEndpoints = true;
          }
        }
        if (hasEndpoints)
          registrations.add((
            path: path,
            function: 'registerGx${pascal(p.basename(base))}',
          ));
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
    await _prepareNetwork(pr, check);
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
        objectGuards: outputs.map(
          (id, output) => MapEntry(id, output.objectGuards),
        ),
        externalGuards: strings(pr.config['externalGuards'] ?? []),
      ),
  };
  if (check) await prepare();
  contractSource(pr, modules, check);
  for (final app in pr.apps) {
    final (:manifest, :builtins, modules: selected) = plans[app]!;
    final imports = StringBuffer(), body = StringBuffer();
    final aliases = <String, String>{};
    for (final m in selected) {
      final String id = m['id'];
      final prefix = modulePrefix(pr, id);
      String use(String rel) {
        return aliases.putIfAbsent('$prefix/$rel', () {
          final key = 'm${aliases.length}';
          imports.writeln("import '$prefix/$rel' as $key;");
          return key;
        });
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
    final network = _wireNetwork(pr, selected);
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
${network.imports}${pluginImports(pr)}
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
${network.before}  await configureGx(locator);
${network.after}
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
