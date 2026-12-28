part of '../gx_cli.dart';

String identifier(String value) {
  if (!RegExp(r'^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$').hasMatch(value) ||
      'class return void new case if this true false null var final const enum import export extends in is for do try throw while switch with else default break continue super as catch finally rethrow assert part library async await yield'
          .split(' ')
          .contains(value)) {
    throw FormatException('Expected lower_snake_case identifier: $value');
  }
  return value;
}

String pascal(String id) =>
    id.split('_').map((s) => s[0].toUpperCase() + s.substring(1)).join();
String camel(String id) => id[0] + pascal(id).substring(1);
List<String> strings(dynamic v) => List<String>.from(v as List);
Map<String, dynamic> readMap(String file) =>
    Map<String, dynamic>.from(loadYaml(File(file).readAsStringSync()) as Map);
void fresh(String path, String text) {
  final f = File(path);
  f.parent.createSync(recursive: true);
  f.createSync(exclusive: true);
  f.writeAsStringSync(text);
}

void update(String path, List<String> keys, dynamic value) {
  final file = File(path);
  final yaml = YamlEditor(file.readAsStringSync());
  yaml.update(keys, value);
  file.writeAsStringSync(yaml.toString());
}

void dependency(String dir, String name, String location) {
  final file = p.join(dir, 'pubspec.yaml');
  final existing = readMap(file)['dependencies'][name];
  final rel = p.relative(location, from: dir);
  if (existing != null) {
    if (existing is Map && existing['path'] == rel) return;
    throw StateError('$name dependency already exists in $file');
  }
  update(file, ['dependencies', name], {'path': rel});
}

Future<void> process(String cwd, String program, List<String> args) async {
  final res = await Process.run(
    program,
    args,
    workingDirectory: cwd,
    runInShell: Platform.isWindows,
  );
  if (res.exitCode != 0)
    throw StateError(
      '$cwd: $program ${args.join(' ')}\n${res.stdout}\n${res.stderr}',
    );
  if (Platform.environment['GX_DEBUG'] == '1') print(res.stdout);
}

class Project {
  final Directory root;
  final Map<String, dynamic> config;
  Project(this.root) : config = readMap(p.join(root.path, 'gx.yaml')) {
    identifier(name);
    validateApps(apps, single);
  }
  String get name => config['name'];
  bool get single => config['layout'] == 'single';
  List<String> get apps => strings(config['apps']);
  String appDir(String app) =>
      single ? root.path : p.join(root.path, 'apps', app);
  String get modulesDir => p.join(
    root.path,
    config['adopted'] == true
        ? (single ? 'lib/gx_modules' : 'packages/gx_modules')
        : (single ? 'lib/modules' : 'packages/modules'),
  );
  String moduleDir(String id) => p.join(modulesDir, identifier(id));
  String source(String id) =>
      single ? moduleDir(id) : p.join(moduleDir(id), 'lib');
  String package(String id) => '${name}_module_$id';
  List<Map<String, dynamic>> get modules {
    final folder = Directory(modulesDir);
    if (!folder.existsSync()) return [];
    final result = <Map<String, dynamic>>[];
    for (final dir
        in folder.listSync(followLinks: false).whereType<Directory>()) {
      final data = readMap(p.join(dir.path, 'module.yaml'));
      if (data['id'] != p.basename(dir.path))
        throw FormatException('Module ID mismatch: ${dir.path}');
      identifier(data['id']);
      result.add(data);
    }
    result.sort((a, b) => (a['id'] as String).compareTo(b['id']));
    return result;
  }
}

void validateApps(List<String> apps, bool single) {
  if (apps.isEmpty ||
      apps.toSet().length != apps.length ||
      apps.any((a) => !['mobile', 'desktop'].contains(a)) ||
      single && apps.length != 1)
    throw FormatException(
      'Choose mobile and/or desktop, only one for single layout',
    );
}

Future<String> framework() async => p.dirname(
  p.dirname(
    p.dirname(
      (await Isolate.resolvePackageUri(
        Uri.parse('package:gx_cli/gx_cli.dart'),
      ))!.toFilePath(),
    ),
  ),
);
Future<String> localDeps(String dir, {required bool builder}) async {
  final packages = await framework();
  String rel(String name) =>
      jsonEncode(p.relative(p.join(packages, name), from: dir));
  return """  material_ui: ^1.1.0
  get_it: ^9.2.1
  injectable: ^3.0.0
  auto_route: ^11.1.0
  gx_runtime:
    path: ${rel('gx_runtime')}
${builder ? '''  gx_annotations:
    path: ${rel('gx_annotations')}
''' : ''}dev_dependencies:
  build_runner: ^2.16.0
  injectable_generator: ^3.1.4
  auto_route_generator: ^10.7.0
${builder ? '''  gx_builder:
    path: ${rel('gx_builder')}
''' : ''}""";
}

Future<void> create(Directory cwd, String name, ArgResults opts) async {
  final apps = opts.multiOption('apps').isEmpty
      ? ['mobile']
      : opts.multiOption('apps');
  final single = opts.option('layout') == 'single';
  validateApps(apps, single);
  final root = Directory(p.join(cwd.path, name));
  if (FileSystemEntity.typeSync(root.path) != FileSystemEntityType.notFound)
    throw StateError('Destination exists: ${root.path}');
  root.createSync();
  for (final app in apps) {
    final dir = single ? root.path : p.join(root.path, 'apps', app);
    Directory(dir).createSync(recursive: true);
    final pkg = single ? name : '${name}_$app';
    await process(dir, 'flutter', [
      'create',
      '--empty',
      '--no-pub',
      '--platforms',
      app == 'mobile' ? 'android,ios' : 'linux,macos,windows',
      '--project-name',
      pkg,
      '.',
    ]);
    final pub = p.join(dir, 'pubspec.yaml');
    if (!single) update(pub, ['resolution'], 'workspace');
    final deps = readMap(pub);
    final parsed = loadYaml(
      'dependencies:\n${await localDeps(dir, builder: single)}',
    );
    for (final section in ['dependencies', 'dev_dependencies']) {
      for (final entry in (parsed[section] as Map? ?? {}).entries) {
        if (entry.key == 'material_ui' && deps[section][entry.key] != null)
          continue;
        if (deps[section][entry.key] != null)
          throw StateError('Conflicting dependency ${entry.key}');
        update(pub, [
          section,
          entry.key,
        ], entry.value is Map ? Map.from(entry.value) : entry.value);
      }
    }
    File(p.join(dir, 'lib/main.dart')).writeAsStringSync(appMain);
  }
  if (!single)
    fresh(p.join(root.path, 'pubspec.yaml'), '''name: ${name}_workspace
publish_to: none
environment:
  sdk: ^3.12.0
workspace: ${jsonEncode(apps.map((a) => 'apps/$a').toList())}
''');
  fresh(
    p.join(root.path, 'gx.yaml'),
    'name: $name\nlayout: ${opts.option('layout')}\napps: ${jsonEncode(apps)}\n',
  );
  await assemble(
    Project(root),
    check: false,
    offline: opts.flag('offline') || Platform.environment['GX_OFFLINE'] == '1',
  );
  print('Created ${root.path}.');
}
