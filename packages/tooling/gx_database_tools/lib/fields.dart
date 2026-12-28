part of 'gx_database_tools.dart';

typedef _Layout = Map<String, Map<String, String>>;
const _types = {
  'text': 'TEXT',
  'int': 'INTEGER',
  'real': 'REAL',
  'blob': 'BLOB',
};
bool _operation(String op) => op.contains(' ');

String _getter(MapEntry<String, String> field) {
  final dart = _type(field.key);
  final builder = field.value == 'int' ? 'integer' : field.value;
  return "\n  ${_type(field.value)}Column get ${dart[0].toLowerCase()}${dart.substring(1)} => $builder().named('${field.key}').nullable()();";
}

// A bare table name is the original GX 0.1 release entry.
void _apply(_Layout layout, String op) {
  if (!_operation(op)) {
    layout[_name(op)] = {};
    return;
  }
  final parts = op.split(' ');
  if (parts.length != 4) throw ArgumentError('Invalid field operation');
  final [action, table, source, spec] = parts;
  final fields = layout[table];
  if (fields == null) throw ArgumentError('Unknown table: $table');
  final target = spec.split(':');
  final name = _name(target.first);
  final type = target.last;
  if (target.length != 2 ||
      !_types.containsKey(type) ||
      name == 'id' ||
      (fields.containsKey(name) && name != source)) {
    throw ArgumentError('Invalid or duplicate field: $spec');
  }
  if (action == 'add' && source == '-') {
    fields[name] = type;
    return;
  }
  final old = fields[source];
  if (action != 'map' ||
      old == null ||
      (source == name && old == type) ||
      (old != type && !const {'int:text', 'text:int'}.contains('$old:$type'))) {
    throw ArgumentError('Unsupported mapping: $op');
  }
  layout[table] = {
    for (final e in fields.entries)
      if (e.key == source) name: type else e.key: e.value,
  };
}

String _migration(_Layout layout, String op) {
  if (!_operation(op)) {
    _apply(layout, op);
    return "          await customStatement('${_sql(op)}');";
  }
  final [action, t, source, spec] = op.split(' ');
  final old = layout[t]!;
  _apply(layout, op);
  final [name, type] = spec.split(':');
  final sqlType = _types[type]!;
  String execute(String sql) =>
      '          await customStatement(${jsonEncode(sql)});';
  if (action == 'add')
    return execute('ALTER TABLE "$t" ADD COLUMN "$name" $sqlType NULL');
  if (type == old[source])
    return execute('ALTER TABLE "$t" RENAME COLUMN "$source" TO "$name"');
  // Reject unknown schema objects before a rebuild, including inbound FKs.
  final expected = {
    for (final e in layout.entries)
      e.key: _sql(e.key, e.key == t ? old : e.value),
  };
  final cast = 'CAST("$source" AS $sqlType)';
  final origin = _types[old[source]]!;
  final invalid =
      '''SELECT 1 FROM "$t" WHERE "$source" IS NOT NULL AND (typeof("$source") != '${origin.toLowerCase()}' OR CAST($cast AS $origin) IS NOT "$source") LIMIT 1''';
  final values = [
    '"id"',
    for (final column in old.keys) column == source ? cast : '"$column"',
  ];
  const temp = '_gx_copy';
  return '''          {
          const expected = ${jsonEncode(expected)};
          final objects = await customSelect("SELECT name, sql FROM sqlite_master WHERE name NOT GLOB 'sqlite_*'").get();
          if (objects.length != expected.length || objects.any((row) => expected[row.data['name']] != row.data['sql'])) {
            throw StateError('Unexpected schema before mapping $t.$source');
          }
          if ((await customSelect(${jsonEncode(invalid)}).get()).isNotEmpty) {
            throw StateError('Lossy conversion: $t.$source to $type');
          }
${execute(_sql(temp, layout[t]!))}
${execute('INSERT INTO "$temp" SELECT ${values.join(', ')} FROM "$t"')}
${execute("UPDATE sqlite_sequence SET seq = max(seq, coalesce((SELECT seq FROM sqlite_sequence WHERE name='$t'),0)) WHERE name='$temp'")}
${execute('DROP TABLE "$t"')}
${execute('ALTER TABLE "$temp" RENAME TO "$t"')}
          }''';
}

String _fieldVerification(_Schema s) {
  final tests = StringBuffer();
  final releases = s.releases.keys.toList();
  for (var start = 0; start <= releases.length; start++) {
    final before = start == 0
        ? <String, Map<String, String>>{}
        : s.layout(releases[start - 1]);
    tests.writeln('''  test('upgrade v$start and reopen', () async {
    final raw = sqlite3.openInMemory();
    addTearDown(raw.close);''');
    final checks = StringBuffer();
    for (final e in before.entries) {
      final t = e.key;
      final values = <String, String>{};
      var n = 10;
      for (final field in e.value.entries) {
        n++;
        values[field.key] = switch (field.value) {
          'int' => '$n',
          'text' => "'$n'",
          'real' => '$n.5',
          _ => "X'00${n.toRadixString(16).padLeft(2, '0')}'",
        };
      }
      tests.writeln('''    raw.execute(${jsonEncode(_sql(t, e.value))});
    raw.execute(${jsonEncode('INSERT INTO "$t" VALUES (${[42, ...values.values].join(', ')})')});
    raw.execute('INSERT INTO "$t" (id) VALUES (43), (99)');
    raw.execute('DELETE FROM "$t" WHERE id=99');''');
      for (final op
          in s.releases.values.skip(start).expand((v) => v).where(_operation)) {
        final [action, table, source, spec] = op.split(' ');
        if (table != t) continue;
        final [name, type] = spec.split(':');
        final value = action == 'add' ? 'NULL' : values.remove(source)!;
        values[name] = value == 'NULL'
            ? value
            : switch (type) {
                'int' => value.replaceAll("'", ''),
                'text' => value.startsWith("'") ? value : "'$value'",
                _ => value,
              };
      }
      checks.writeln(
        '''        expect(raw.select('SELECT id FROM "$t" ORDER BY id').map((r)=>r['id']), [42,43]);
        expect(raw.select("SELECT seq FROM sqlite_sequence WHERE name='$t'").single['seq'], 99);''',
      );
      for (final field in values.entries) {
        final col = '"${field.key}"';
        checks.writeln(
          '''        expect(raw.select(${jsonEncode('SELECT 1 FROM "$t" WHERE (id=42 AND $col IS ${field.value}) OR (id=43 AND $col IS NULL)')}).length,2);''',
        );
      }
    }
    tests.writeln('''    raw.execute('PRAGMA user_version = $start');
    for(var pass=0;pass<2;pass++){
      final db=GxDatabase(NativeDatabase.opened(raw,closeUnderlyingOnClose:false));
      try {
        await db.customSelect('SELECT 1').get();
        expect(raw.select('PRAGMA user_version').single.values.single, ${releases.length});
        expect(raw.select('PRAGMA integrity_check').single.values.single,'ok');
        expect(raw.select('PRAGMA foreign_key_check'),isEmpty);
        expect({for(final r in raw.select("SELECT name, sql FROM sqlite_master WHERE name NOT GLOB 'sqlite_*'")) r['name']:r['sql']}, expected);
$checks      } finally { await db.close(); }
    }
  });''');
  }
  final latest = s.layout(releases.last);
  return '''import 'package:drift/native.dart';
import 'package:gx_database/gx_database.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main(){
  const expected=${jsonEncode({for (final e in latest.entries) e.key: _sql(e.key, e.value)})};
$tests}
''';
}
