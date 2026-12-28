import 'dart:io';

import 'package:gx_database_tools/gx_database_tools.dart';
import 'package:test/test.dart';

void main() {
  test('guard existing projects', () async {
    final root = Directory.systemTemp.createTempSync();
    addTearDown(() => root.deleteSync(recursive: true));
    Directory('${root.path}/database').createSync();
    File('${root.path}/database/keep').writeAsStringSync('keep');
    await expectLater(runDatabase(root, ['init']), throwsStateError);
  });
  test('Drift lifecycle', () async {
    final root = Directory.systemTemp.createTempSync();
    addTearDown(() => root.deleteSync(recursive: true));
    Future<void> run(String args) => runDatabase(root, args.split(' '));
    await run('init');
    await expectLater(
      run('add table ../users --module user'),
      throwsArgumentError,
    );
    await run('add table users --module user');
    await run('add dao users --module user');
    await run('diff');
    await expectLater(run('verify'), throwsStateError);
    await run('migrate create add_users');
    await run(
      'add table user_tags --module user --column label:text --column score:real --column payload:blob',
    );
    await run('add column users display_name:text');
    await expectLater(run('add column users id:int'), throwsArgumentError);
    await expectLater(
      run('add column users display_name:int'),
      throwsArgumentError,
    );
    await expectLater(
      run('map column users display_name --to data:blob'),
      throwsArgumentError,
    );
    await expectLater(run('verify'), throwsStateError);
    await run('migrate create add_tags');
    await run('map column users display_name --to title:text');
    await run('map column user_tags label --to number:int');
    await run('migrate create transform');
    await run('verify');
    final project = '${root.path}/database';
    File('$project/test/rollback_test.dart').writeAsStringSync(r'''
import 'dart:convert';
import 'dart:io';
import 'package:drift/native.dart';
import 'package:gx_database/gx_database.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  test('lossy mapping rolls back earlier rename and version', () async {
    final raw = sqlite3.openInMemory();
    addTearDown(raw.close);
    final snapshot = jsonDecode(File('drift_schemas/drift_schema_v3.json').readAsStringSync());
    for (final entry in snapshot['fixed_sql']) {
      raw.execute(entry['sql'].single['sql']);
    }
    raw.execute('PRAGMA user_version=3');
    raw.execute("INSERT INTO users(display_name) VALUES ('保留')");
    raw.execute("INSERT INTO user_tags(label) VALUES ('001')");
    final db = GxDatabase(NativeDatabase.opened(raw, closeUnderlyingOnClose:false));
    addTearDown(db.close);
    await expectLater(db.customSelect('SELECT 1').get(), throwsA(predicate((e) => e.toString().contains('Lossy conversion'))));
    expect(raw.select('PRAGMA user_version').single.values.single,3);
    expect(raw.select('SELECT display_name FROM users').single.values.single,'保留');
    expect(raw.select('SELECT label FROM user_tags').single.values.single,'001');
  });
}
''');
    final result = await Process.run('dart', [
      'test',
      'test/rollback_test.dart',
    ], workingDirectory: project);
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    final f = File('${root.path}/database/lib/src/features/user/users.dart');
    f.writeAsStringSync(f.readAsStringSync().replaceFirst('id =>', 'key =>'));
    await expectLater(run('diff'), throwsStateError);
    await expectLater(run('migrate create rename_id'), throwsStateError);
  }, timeout: Timeout(Duration(minutes: 6)));
}
