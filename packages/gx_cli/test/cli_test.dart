import 'dart:io';
import 'package:gx_cli/gx_cli.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('gx_test');
    File(
      '${root.path}/gx.yaml',
    ).writeAsStringSync('name: demo\nlayout: single\napps: [mobile]\n');
  });
  tearDown(() => root.deleteSync(recursive: true));
  Future<void> gx(List<String> argv) => runGx(argv, root);
  test('reject invalid paths and targets', () async {
    for (final args in [
      ['add', 'module', '../foo'],
      ['add', 'module', 'foo', '--targets', 'desktop'],
    ]) {
      await expectLater(gx(args), throwsFormatException);
    }
    expect(Project(root).modules, isEmpty);
  });
  test('deny overwrite and inconsistent path bindings', () async {
    await gx(['add', 'module', 'user']);
    await expectLater(gx(['add', 'module', 'user']), throwsStateError);
    await expectLater(
      gx(['add', 'page', 'user.detail', '--path', '/users/:id']),
      throwsFormatException,
    );
    await gx(['add', 'guard', 'owner', '--module', 'user']);
    await expectLater(
      gx(['add', 'guard', 'owner', '--module', 'user']),
      throwsA(isA<FileSystemException>()),
    );
  });
  test('cyclic capabilities fail before build', () async {
    await gx(['add', 'module', 'one', '--provides', 'a', '--requires', 'b']);
    await gx(['add', 'module', 'two', '--provides', 'b', '--requires', 'a']);
    await expectLater(
      gx(['doctor']),
      throwsA(predicate((e) => e.toString().contains('cyclic'))),
    );
  });
}
