part of 'gx_database_tools.dart';

const _pubspec = '''name: gx_database
version: 0.2.0
publish_to: none
environment:
  sdk: ^3.12.0
dependencies:
  drift: ^2.36.0
dev_dependencies:
  drift_dev: ^2.36.0
  build_runner: ^2.15.0
  sqlite3: ^3.9.0
  test: ^1.31.0
hooks:
  user_defines:
    sqlite3:
      source: system
''';

String _table(String t, Map<String, String> fields) =>
    '''part of '../../../gx_database.dart';

@DataClassName('${_type(t)}Row')
class ${_type(t)} extends Table {
  @override
  String get tableName => '$t';

  IntColumn get id => integer().autoIncrement()();${fields.entries.map(_getter).join()}
}
''';
String _dao(String t) =>
    '''part of '../../../gx_database.dart';

@DriftAccessor(tables: [${_type(t)}])
class ${_type(t)}Dao extends DatabaseAccessor<GxDatabase> with _\$${_type(t)}DaoMixin {
  ${_type(t)}Dao(super.attachedDatabase);

  Future<List<${_type(t)}Row>> all() => select(${_type(t)[0].toLowerCase()}${_type(t).substring(1)}).get();
}
''';
String _sql(String t, [Map<String, String> fields = const {}]) =>
    'CREATE TABLE "$t" ("id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT${fields.entries.map((e) => ', "${e.key}" ${_types[e.value]} NULL').join()})';
String _database(_Schema s) {
  final parts = [
    for (final e in s.tables.entries)
      "part 'src/features/${e.value}/${e.key}.dart';",
    for (final t in s.daos) "part 'src/features/${s.tables[t]}/${t}_dao.dart';",
  ];
  final steps = <String>[];
  final layout = <String, Map<String, String>>{};
  var v = 0;
  for (final e in s.releases.entries) {
    v++;
    if (v == 1) continue;
    steps.add('''        if (from < $v && to >= $v) {
          // ${e.key}
${e.value.map((op) => _migration(layout, op)).join('\n')}
        }''');
  }
  return '''import 'package:drift/drift.dart';

part 'gx_database.g.dart';
${parts.join('\n')}

@DriftDatabase(
  tables: [${s.tables.keys.map(_type).join(', ')}],
  daos: [${s.daos.map((t) => '${_type(t)}Dao').join(', ')}],
)
class GxDatabase extends _\$GxDatabase {
  GxDatabase(super.executor);

  @override
  int get schemaVersion => $v;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      if (from < 1 || from >= to) throw StateError('Unsupported migration');
      await transaction(() async {
${steps.join('\n')}${s.custom ? "\n        await customStatement('PRAGMA user_version = $v');" : ''}
      });
    },
  );
}
''';
}

String _verification(_Schema s) =>
    '''import 'package:drift/native.dart';
import 'package:gx_database/gx_database.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

const steps = <Map<String, String>>[
${s.releases.values.map((ts) => '  {${ts.map((t) => "'$t': '${_sql(t)}'").join(', ')}},').join('\n')}
];

'''
    r'''
void main() {
  for (var from = 0; from < steps.length; from++) {
    final start = from;
    test('open v$start and reopen', () async {
      final raw = sqlite3.openInMemory();
      addTearDown(raw.close);
      final seeded = <String>[];
      for (final step in steps.take(start)) {
        for (final entry in step.entries) {
          raw.execute(entry.value);
          raw.execute('INSERT INTO "${entry.key}" VALUES (42)');
          seeded.add(entry.key);
        }
      }
      raw.execute('PRAGMA user_version = $start');
      for (var pass = 0; pass < 2; pass++) {
        final db = GxDatabase(NativeDatabase.opened(raw, closeUnderlyingOnClose: false));
        try {
          await db.customSelect('SELECT 1').get();
          expect(raw.select('PRAGMA user_version').single.values.single, steps.length);
          expect(raw.select('PRAGMA integrity_check').single.values.single, 'ok');
          expect(raw.select('PRAGMA foreign_key_check'), isEmpty);
          final names = steps.expand((s) => s.keys);
          expect(raw.select("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'").map((r)=>r['name']), unorderedEquals(names));
          for (final name in names) {
            final col = raw.select('PRAGMA table_info("$name")').single;
            expect([col['name'],col['type'],col['pk'],col['notnull']], ['id','INTEGER',1,1]);
            expect(raw.select('PRAGMA index_list("$name")'), isEmpty);
            expect(raw.select('PRAGMA foreign_key_list("$name")'), isEmpty);
            if (seeded.contains(name)) {
              expect(raw.select('SELECT id FROM "$name"').single['id'], 42);
            }
          }
        } finally {
          await db.close();
        }
      }
    });
  }
}
''';
