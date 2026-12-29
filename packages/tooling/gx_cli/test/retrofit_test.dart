import 'dart:io';
import 'package:gx_cli/gx_cli.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  File file(String name) => File('${root.path}/$name');
  Future<void> gx(List<String> args) => runGx(args, root);
  setUp(() async {
    root = Directory.systemTemp.createTempSync('gx_retrofit_');
    file('gx.yaml').writeAsStringSync(
      'name: test_app\nlayout: single\napps: [mobile]\npackageSource: hosted\n',
    );
    file('pubspec.yaml').writeAsStringSync(
      'name: test_app\ndependencies: {}\ndev_dependencies: {}\n',
    );
    await gx(['add', 'module', 'shop']);
  });
  tearDown(() => root.deleteSync(recursive: true));
  test(
    'opt-in API config and interceptor order survive repeated plugin installation',
    () async {
      expect(
        file('pubspec.yaml').readAsStringSync(),
        isNot(contains('retrofit')),
      );
      await gx(['add', 'api', 'shop.items']);
      await gx(['add', 'interceptor', 'shop.trace', '--order', '20']);
      final pub = readMap(file('pubspec.yaml').path);
      expect(pub['dependencies']['gx_network'], '^$gxVersion');
      expect(pub['dependencies']['retrofit'], isNotNull);
      expect(pub['dev_dependencies']['retrofit_generator'], isNotNull);
      final api = file('lib/modules/shop/network/shop_items_api.dart');
      expect(api.readAsStringSync(), contains('@RestApi()'));
      final text = api.readAsStringSync();
      expect(
        file(
          'lib/modules/shop/network/shop_trace_interceptor.dart',
        ).readAsStringSync(),
        contains('@GxInterceptor(order: 20)'),
      );
      await gx(['add', 'network']);
      expect(readMap(file('pubspec.yaml').path), pub);
      await expectLater(
        gx(['add', 'api', 'shop.items']),
        throwsA(isA<FileSystemException>()),
      );
      expect(api.readAsStringSync(), text);
    },
  );
  test('legacy and object scaffolds coexist', () async {
    await gx(['add', 'guard', 'legacy', '--module', 'shop']);
    await gx([
      'add',
      'guard',
      'owner',
      '--object',
      '--module',
      'shop',
      '--depends-on',
      'signed_in',
    ]);
    await gx([
      'add',
      'page',
      'shop.detail',
      '--guard',
      'legacy',
      '--guard-type',
      'owner',
    ]);
    expect(
      file('lib/modules/shop/guards/legacy.dart').readAsStringSync(),
      contains('void registerGuard'),
    );
    expect(
      file('lib/modules/shop/guards/owner.dart').readAsStringSync(),
      contains('class OwnerGuard'),
    );
    final page = file(
      'lib/modules/shop/pages/detail/shop_detail.dart',
    ).readAsStringSync();
    expect(page, contains('OwnerGuard'));
    expect(page, contains('legacy'));
  });
}
