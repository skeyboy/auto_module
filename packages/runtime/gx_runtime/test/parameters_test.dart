import 'package:gx_runtime/gx_runtime.dart';
import 'package:test/test.dart';

enum Status { draft, active }

void main() {
  test('URL, direct calls, guard input and defaults agree', () async {
    final r = GxRegistry();
    int ran = 0;
    r.addGuard('check', (args) {
      expect(args['page'], 1);
      expect(args['status'], Status.active);
      expect(args['tags'], ['a,b', 'c']);
      return true;
    });
    r.addRoute(
      id: 'shop.list',
      path: '/shop',
      external: true,
      guards: ['check'],
      params: {'status': 'Status', 'tags': 'List<String>?', 'page': 'int'},
      options: const GxParameters(
        enums: {'status': Status.values},
        separators: {'tags': '|'},
        defaults: {'page': 1},
      ),
      handler: (args) => ++ran,
    );
    expect(await r.openPath('/shop?status=active&tags=a%2Cb%7Cc'), 1);
    expect(
      await r.open(
        'shop.list',
        args: {
          'status': Status.active,
          'tags': ['a,b', 'c'],
        },
      ),
      2,
    );
    for (final url in [
      '/shop?status=other',
      '/shop?status=active&page=bad',
      '/shop?status=active&tags=x&tags=y',
    ]) {
      await expectLater(r.openPath(url), throwsArgumentError);
    }
    expect(ran, 2);
  });
  test(
    'explicit null differs from missing and non-null defaults do not mask errors',
    () async {
      final r = GxRegistry();
      r.addAction(
        id: 'shop.search',
        guards: [],
        params: {'term': 'String?', 'flag': 'bool'},
        options: const GxParameters(
          defaults: {'term': 'fallback', 'flag': false},
        ),
        handler: (a) => a['term'],
      );
      expect(await r.invoke('shop.search'), 'fallback');
      expect(await r.invoke('shop.search', args: {'term': null}), isNull);
      await expectLater(
        r.invoke('shop.search', args: {'flag': null}),
        throwsArgumentError,
      );
    },
  );
}
