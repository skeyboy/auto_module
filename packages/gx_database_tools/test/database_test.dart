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
    await run('add table user_tags --module user');
    await run('migrate create add_tags');
    await run('verify');
    final f = File('${root.path}/database/lib/src/features/user/users.dart');
    f.writeAsStringSync(f.readAsStringSync().replaceFirst('id =>', 'key =>'));
    await expectLater(run('diff'), throwsStateError);
    await expectLater(run('migrate create rename_id'), throwsStateError);
  }, timeout: Timeout(Duration(minutes: 6)));
}
