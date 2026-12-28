import 'dart:convert';
import 'dart:io';
import 'package:gx_legacy/gx_legacy.dart';
import 'package:test/test.dart';

const module = 'lib/gx_modules/legacy';
const source = '''
class HomePage extends StatelessWidget {const HomePage({super.key});}
final routes={'/home': (_) => const HomePage(), '/': (_) => HomePage(), '/dynamic': (ctx) => buildPage(ctx)};
void main()=>runApp(MaterialApp(routes:routes));
class Paths {static const game='/games/:articleId';}
final routes2=[AutoRoute(page: GameRoute.page,path:Paths.game), AutoRoute(page: PrivateRoute.page,path:'/private',guards:[Auth()])];
''';
const page = '''
@RoutePage(name:'GameRoute')
class GameDetailPage extends ConsumerStatefulWidget {
 const GameDetailPage({super.key,@PathParam('articleId') required this.id,@QueryParam('q') this.keyword,this.enabled});
 final int id;
 final String? keyword;
 final bool? enabled;
}
''';
void main() {
  late Directory root;
  File file(String path) => File('${root.path}/$path');
  void write(String path, String text) => file(path)
    ..createSync(recursive: true)
    ..writeAsStringSync(text);
  String read(String path) => file(path).readAsStringSync();
  Future<void> run() => convertLegacy(root, dryRun: false);
  setUp(() {
    root = Directory.systemTemp.createTempSync('legacy_');
    write(
      'gx.yaml',
      'name: sample\nlayout: single\napps: [mobile]\nadopted: true',
    );
    write(
      'pubspec.yaml',
      'name: sample\ndependencies:\n  flutter: {sdk: flutter}',
    );
    write('lib/main.dart', source);
    write('lib/ui/page.dart', page);
  });
  tearDown(() => root.deleteSync(recursive: true));
  test('preview, original sources, annotations, deny by default', () async {
    await convertLegacy(root, dryRun: true);
    expect(file('gx_legacy_report.json').existsSync(), isFalse);
    expect(Directory('${root.path}/lib/gx_modules').existsSync(), isFalse);
    await run();
    expect(read('lib/main.dart'), source);
    expect(read('lib/ui/page.dart'), page);
    expect(
      read('$module/pages/legacy_home.dart'),
      contains('original.HomePage()'),
    );
    final wrapper = read('$module/pages/legacy_game_detail.dart');
    for (final text in [
      '@RoutePage()',
      '@GxRoute(',
      'external: false',
      '../../../ui/page.dart',
      '/games/:article_id',
      "@PathParam('article_id') required this.article_id",
      "@QueryParam('q') this.q",
      'original.GameDetailPage(id: article_id, keyword: q, enabled: enabled)',
    ]) {
      expect(wrapper, contains(text));
    }
    expect(read('$module/module.yaml'), contains('guards: [legacy_review]'));
    expect(
      read('$module/guards/legacy_review.dart'),
      contains('async => false'),
    );
    final report = jsonDecode(read('gx_legacy_report.json'));
    expect(report['routes'], hasLength(2));
    expect(report['skipped'], hasLength(3));
    await expectLater(run(), throwsStateError);
  });
  test('skip duplicate patterns and incompatible types', () async {
    write('lib/main.dart', '''
 @RoutePage() class OtherPage extends StatelessWidget {OtherPage({required this.data}); final Object data;}
 final routes=[AutoRoute(page:GameRoute.page,path:'/a/:articleId'),AutoRoute(page:GameRoute.page,path:'/a/:id'),AutoRoute(page:OtherRoute.page,path:'/other')];
 ''');
    await run();
    final report = read('gx_legacy_report.json');
    expect(report, contains('duplicate path pattern'));
    expect(report, contains('unsupported type'));
    expect(file('$module/module.yaml').existsSync(), isFalse);
  });
  test('workspace reports without creating modules', () async {
    write('gx.yaml', 'layout: workspace\napps: [mobile]\nadopted: true');
    write('apps/mobile/lib/main.dart', source);
    write('packages/game/lib/page.dart', page);
    await run();
    expect(jsonDecode(read('gx_legacy_report.json'))['routes'], hasLength(2));
    expect(file('$module/module.yaml').existsSync(), isFalse);
  });
  test('reject non-adopted project and report collisions', () async {
    write('gx_legacy_report.json', 'keep');
    await expectLater(run(), throwsStateError);
    expect(read('gx_legacy_report.json'), 'keep');
    expect(file('$module/module.yaml').existsSync(), isFalse);
    file('gx.yaml').deleteSync();
    await expectLater(run(), throwsStateError);
  });
  test('refuse symlinked output', () async {
    Link('${root.path}/lib/gx_modules').createSync('${root.path}/lib/ui');
    await expectLater(run(), throwsStateError);
    expect(file('lib/ui/legacy/module.yaml').existsSync(), isFalse);
  }, skip: Platform.isWindows);
}
