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

  test('nested and flat pages coexist without duplicating IDs', () async {
    await gx(['add', 'module', 'user']);
    await gx(['add', 'guard', 'owner', '--module', 'user', '--object']);
    await gx(['add', 'page', 'user.order_detail', '--guard-type', 'owner']);
    await gx([
      'add',
      'page',
      'user.profile',
      '--guard-type',
      'owner',
      '--flat',
    ]);
    final dir = '${root.path}/lib/modules/user/pages';
    final nested = File('$dir/order_detail/user_order_detail.dart');
    final flat = File('$dir/user_profile.dart');
    expect(
      nested.readAsStringSync(),
      contains("import '../../guards/owner.dart';"),
    );
    expect(flat.readAsStringSync(), contains("import '../guards/owner.dart';"));
    expect(nested.readAsStringSync(), contains('class UserOrderDetailPage'));
    await expectLater(gx(['add', 'page', 'user.profile']), throwsStateError);
    await expectLater(
      gx(['add', 'page', 'user.order_detail', '--flat']),
      throwsStateError,
    );
    expect(Directory('$dir/profile').existsSync(), isFalse);
    expect(File('$dir/user_order_detail.dart').existsSync(), isFalse);
    await expectLater(
      gx(['add', 'action', 'user.refresh', '--flat']),
      throwsFormatException,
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
