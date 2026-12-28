part of '../gx_cli.dart';

/// Adopt an existing Flutter project alongside its original entry point.
Future<void> adopt(Directory root, bool dry, bool offline) async {
  final config = File(p.join(root.path, 'gx.yaml'));
  if (config.existsSync()) {
    final project = Project(root);
    print(
      'GX already configured; ${dry ? 'no changes' : 'refreshing outputs'}',
    );
    if (!dry) await assemble(project, check: false, offline: offline);
    return;
  }
  final source = await PackageSource.resolve();
  final top = readMap(p.join(root.path, 'pubspec.yaml'));
  final single = top['workspace'] == null;
  final apps = single
      ? ['mobile']
      : [
          for (final app in ['mobile', 'desktop'])
            if (File(
              p.join(root.path, 'apps', app, 'pubspec.yaml'),
            ).existsSync())
              app,
        ];
  validateApps(apps, single);
  final name = identifier(top['name']);
  final existing = <String, String>{}, writes = <String, String>{};
  final moduleDir = Directory(
    p.join(root.path, single ? 'lib/gx_modules' : 'packages/gx_modules'),
  );
  if (moduleDir.existsSync())
    throw StateError('Existing GX module directory: ${moduleDir.path}');
  writes[config.path] =
      'name: $name\npackageSource: ${source.mode}\nlayout: ${single ? 'single' : 'workspace'}\napps: ${jsonEncode(apps)}\nadopted: true\n';
  for (final app in apps) {
    final dir = single ? root.path : p.join(root.path, 'apps', app);
    final path = p.join(dir, 'pubspec.yaml');
    final pub = readMap(path);
    if (pub['dependencies']?['flutter'] == null ||
        !File(p.join(dir, 'lib/main.dart')).existsSync())
      throw StateError('Expected Flutter app at $dir');
    final text = File(path).readAsStringSync();
    existing[path] = text;
    final editor = YamlEditor(text);
    final deps = loadYaml(
      'dependencies:\n${source.dependencies(dir, builder: single)}',
    );
    for (final section in ['dependencies', 'dev_dependencies']) {
      if (pub[section] == null) editor.update([section], <String, dynamic>{});
      for (final e in (deps[section] as Map).entries) {
        final current = pub[section]?[e.key];
        if (current != null) {
          if (e.key.toString().startsWith('gx_'))
            throw StateError('Existing GX dependency ${e.key}');
          continue;
        }
        editor.update([
          section,
          e.key,
        ], e.value is Map ? Map.from(e.value) : e.value);
      }
    }
    writes[path] = editor.toString();
    for (final rel in [
      'gx_manifest.json',
      'lib/gx_app.dart',
      'lib/gx_navigators.dart',
      'lib/gx_di.dart',
      'lib/gx_di.config.dart',
      'lib/gx_router.dart',
      'lib/gx_routes.dart',
      'lib/gx_routes.gr.dart',
      'lib/main_gx.dart',
    ]) {
      final f = p.join(dir, rel);
      if (FileSystemEntity.typeSync(f) != FileSystemEntityType.notFound)
        throw StateError('Existing file: $f');
    }
    final main = File(p.join(dir, 'lib/main.dart')).readAsStringSync();
    final match = RegExp(
      r'void\s+main\s*\(\s*\)\s*(?:=>|\{)\s*runApp\(\s*(const\s+)?([A-Z]\w*)\(\)\s*\)\s*;',
    ).firstMatch(main);
    final useLegacy =
        match != null && RegExp('class ${match[2]}\\b').hasMatch(main);
    writes[p.join(dir, 'lib/main_gx.dart')] = useLegacy
        ? "import 'main.dart' as original;\n${appMain.replaceFirst('bootstrapGx()', 'bootstrapGx(home: ${match[1] ?? ''}original.${match[2]}())')}"
        : appMain;
    print(
      '$app: add GetIt + Injectable + AutoRoute + GX, lib/main_gx.dart; original main preserved. ${useLegacy ? 'Wrap existing widget.' : 'Custom startup: integrate manually.'}',
    );
  }
  if (dry) return;
  final lock = File(p.join(root.path, 'pubspec.lock'));
  if (lock.existsSync()) existing[lock.path] = lock.readAsStringSync();
  try {
    for (final entry in writes.entries) {
      File(entry.key).writeAsStringSync(entry.value);
    }
    await assemble(Project(root), check: false, offline: offline);
    print('Run flutter run -t lib/main_gx.dart from the selected app.');
  } catch (e) {
    for (final entry in existing.entries) {
      File(entry.key).writeAsStringSync(entry.value);
    }
    for (final path in writes.keys.where((k) => !existing.containsKey(k))) {
      final f = File(path);
      if (f.existsSync() && f.readAsStringSync() == writes[path])
        f.deleteSync();
    }
    for (final app in apps) {
      final dir = single ? root.path : p.join(root.path, 'apps', app);
      for (final rel in [
        'gx_manifest.json',
        'lib/gx_app.dart',
        'lib/gx_navigators.dart',
        'lib/gx_di.dart',
        'lib/gx_di.config.dart',
        'lib/gx_router.dart',
        'lib/gx_routes.dart',
        'lib/gx_routes.gr.dart',
      ]) {
        final f = File(p.join(dir, rel));
        if (f.existsSync()) f.deleteSync();
      }
    }
    if (!existing.containsKey(lock.path) && lock.existsSync())
      lock.deleteSync();
    rethrow;
  }
}
