import 'dart:convert';
import 'dart:io';

part 'templates.dart';

String _name(String value) {
  if (!RegExp(r'^[a-z][a-z0-9]*(_[a-z][a-z0-9]*)*$').hasMatch(value) ||
      value.length > 60) {
    throw ArgumentError('Expected lower_snake_case: $value');
  }
  return value;
}

String _type(String name) =>
    name.split('_').map((s) => s[0].toUpperCase() + s.substring(1)).join();

class _Schema {
  final Map<String, String> tables;
  final List<String> daos;
  final Map<String, List<String>> releases;
  _Schema(this.tables, this.daos, this.releases);
  factory _Schema.load(String text) {
    final json = jsonDecode(text) as Map;
    final schema = _Schema(
      Map<String, String>.from(json['tables']),
      List<String>.from(json['daos']),
      (json['releases'] as Map).map(
        (k, v) => MapEntry(_name(k), List<String>.from(v)),
      ),
    );
    schema.tables.forEach((k, v) {
      _name(k);
      _name(v);
    });
    if (schema.releases.keys.first != 'init' ||
        schema.releases.values.first.isNotEmpty ||
        schema.releases.values.skip(1).any((e) => e.isEmpty) ||
        !schema.tables.keys.toSet().containsAll([
          ...schema.published,
          ...schema.daos,
        ]) ||
        schema.published.toSet().length != schema.published.length) {
      throw StateError('Invalid database history');
    }
    return schema;
  }
  Iterable<String> get published => releases.values.expand((v) => v);
  List<String> get pending =>
      tables.keys.where((t) => !published.contains(t)).toList();
  Map<String, String> files() => {
    'gx.json':
        '${const JsonEncoder.withIndent('  ').convert({'tables': tables, 'daos': daos, 'releases': releases})}\n',
    'lib/gx_database.dart': _database(this),
    for (final t in tables.keys)
      'lib/src/features/${tables[t]}/$t.dart': _table(t),
    for (final t in daos)
      'lib/src/features/${tables[t]}/${t}_dao.dart': _dao(t),
    'test/migration_test.dart': _verification(this),
  };
}

/// Manages a standalone gx_database in a trusted project's database/ directory.
Future<void> runDatabase(Directory root, List<String> args) async {
  final dir = Directory('${root.absolute.path}/database');
  File file(String path) => File('${dir.path}/$path');
  if (FileSystemEntity.isLinkSync(dir.path))
    throw StateError('Linked database');
  final init = args.length == 1 && args.first == 'init';
  if (init) {
    if (dir.existsSync() && dir.listSync().isNotEmpty)
      throw StateError('database is not empty');
    dir.createSync();
  } else {
    for (final entity in dir.listSync(recursive: true, followLinks: false)) {
      if (entity is Link && !entity.path.startsWith('${dir.path}/.dart_tool/'))
        throw StateError('Unexpected link: $entity');
    }
  }
  final schema = init
      ? _Schema({}, [], {'init': []})
      : _Schema.load(file('gx.json').readAsStringSync());
  final before = init ? <String, String>{} : schema.files();
  void check(Map<String, String> files) {
    for (final entry in files.entries) {
      if (file(entry.key).readAsStringSync() != entry.value)
        throw StateError(
          'Unsupported change in ${entry.key}; refusing to overwrite',
        );
    }
    if (!init) {
      for (final entity in Directory(
        '${dir.path}/lib',
      ).listSync(recursive: true)) {
        if (entity is File &&
            !entity.path.endsWith('.g.dart') &&
            !files.containsKey(entity.path.substring(dir.path.length + 1)))
          throw StateError('Unregistered source: $entity');
      }
    }
  }

  check(before);
  // Drift serializes the SQLite DDL independently of the migration template.
  void checkSnapshot(File source, Iterable<String> names) {
    final snapshot = jsonDecode(source.readAsStringSync()) as Map;
    final actual = <String, String>{
      for (final item in (snapshot['fixed_sql'] as List? ?? []))
        item['name']: (item['sql'] as List).single['sql'],
    };
    if ((snapshot['entities'] as List).length != names.length ||
        actual.length != names.length ||
        names.any(
          (t) =>
              actual[t] !=
              "${_sql(t).replaceFirst('CREATE TABLE ', 'CREATE TABLE IF NOT EXISTS ')};",
        )) {
      throw StateError('Unsupported Drift snapshot: ${source.path}');
    }
  }

  if (!init) {
    final names = <String>[];
    var v = 0;
    for (final batch in schema.releases.values) {
      names.addAll(batch);
      checkSnapshot(file('drift_schemas/drift_schema_v${++v}.json'), names);
    }
  }
  var publish = init;
  var verify = false;
  switch (args) {
    case ['init']:
      break;
    case ['add', final kind, final t, '--module', final module]:
      _name(t);
      _name(module);
      if (kind == 'table' && !schema.tables.containsKey(t)) {
        schema.tables[t] = module;
      } else if (kind == 'dao' &&
          schema.tables[t] == module &&
          !schema.daos.contains(t)) {
        schema.daos.add(t);
      } else {
        throw ArgumentError('Invalid or duplicate $kind $module/$t');
      }
    case ['diff']:
      stdout.writeln(
        schema.pending.isEmpty
            ? 'No changes'
            : schema.pending.map((t) => '+ table $t').join('\n'),
      );
      return;
    case ['migrate', 'create', final name]:
      if (schema.releases.containsKey(_name(name)) || schema.pending.isEmpty)
        throw StateError('Expected new migration name and pending tables');
      schema.releases[name] = schema.pending;
      publish = true;
    case ['verify']:
      if (schema.pending.isNotEmpty)
        throw StateError('Create migration first: ${schema.pending}');
      verify = true;
    default:
      throw ArgumentError(
        'Expected init, add table|dao NAME --module MODULE, diff, migrate create NAME or verify',
      );
  }
  final next = schema.files();
  if (init) next['pubspec.yaml'] = _pubspec;
  final version = schema.releases.length;
  final dump = 'drift_schemas/drift_schema_v$version.json';
  if (publish && file(dump).existsSync())
    throw StateError('Snapshot exists: $dump');
  for (final path in next.keys) {
    if (!before.containsKey(path) && file(path).existsSync())
      throw StateError('Conflict: $path');
  }
  Future<void> dart(List<String> command) async {
    final result = await Process.run(
      Platform.resolvedExecutable.endsWith('dart')
          ? Platform.resolvedExecutable
          : 'dart',
      command,
      workingDirectory: dir.path,
    );
    if (result.exitCode != 0)
      throw StateError(
        'dart ${command.join(' ')}\n${result.stdout}\n${result.stderr}',
      );
  }

  final changed = <String>[];
  try {
    for (final entry in next.entries) {
      if (before[entry.key] == entry.value) continue;
      final f = file(entry.key);
      f.parent.createSync(recursive: true);
      changed.add(entry.key);
      f.writeAsStringSync(entry.value);
    }
    if (!file('.dart_tool/package_config.json').existsSync())
      await dart([
        'pub',
        'get',
        if (Platform.environment['GX_OFFLINE'] == '1') '--offline',
      ]);
    await dart(['run', 'build_runner', 'build']);
    await dart(['analyze', '--no-fatal-warnings']);
    if (publish || verify) {
      await dart(['test', 'test/migration_test.dart']);
      final temp = dir.createTempSync('.snapshot-');
      try {
        final candidate = File('${temp.path}/schema.json');
        await dart([
          'run',
          'drift_dev',
          'schema',
          'dump',
          'lib/gx_database.dart',
          candidate.path,
        ]);
        checkSnapshot(candidate, schema.published);
        if (publish) {
          file(dump).parent.createSync();
          candidate.renameSync(file(dump).path);
        } else if (file(dump).readAsStringSync() !=
            candidate.readAsStringSync()) {
          throw StateError('Drift schema differs from $dump');
        }
      } finally {
        temp.deleteSync(recursive: true);
      }
    }
  } catch (_) {
    for (final path in changed.reversed) {
      if (before.containsKey(path)) {
        file(path).writeAsStringSync(before[path]!);
      } else if (file(path).existsSync()) {
        file(path).deleteSync();
      }
    }
    rethrow;
  }
  stdout.writeln('gx_database v$version: ${args.join(' ')} OK');
}
