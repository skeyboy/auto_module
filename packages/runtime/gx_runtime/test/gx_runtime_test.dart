import 'package:gx_runtime/gx_runtime.dart';
import 'package:test/test.dart';

void main() {
  late GxRegistry r;
  late GxServices services;
  late List<String> log;
  setUp(() {
    r = GxRegistry();
    services = GxServices();
    log = [];
  });
  GxModule module(
    String id, {
    List<String> needs = const [],
    List<String> offers = const [],
  }) => GxModule(
    id: id,
    requires: needs,
    provides: offers,
    install: (s, r) {
      log.add(id);
    },
  );
  test('typed services reject missing and duplicate bindings', () {
    expect(() => services.get<num>(), throwsStateError);
    services.register<num>(2);
    expect(services.get<num>(), 2);
    expect(() => services.register<num>(3), throwsStateError);
    expect(() => services.get<int>(), throwsStateError);
  });
  test('modules install in sorted dependency layers', () {
    installModules(
      [
        module('a', needs: ['db']),
        module('z'),
        module('b', offers: ['db']),
      ],
      services,
      r,
    );
    expect(log, ['b', 'z', 'a']);
  });
  test('invalid graphs have no installer side effects', () {
    for (final graph in [
      [module('a'), module('a')],
      [
        module('a', needs: ['missing']),
      ],
      [
        module('a', offers: ['x']),
        module('b', offers: ['x']),
      ],
      [
        module('a', needs: ['b'], offers: ['a']),
        module('b', needs: ['a'], offers: ['b']),
      ],
    ]) {
      expect(
        () => installModules([module('free'), ...graph], services, r),
        throwsStateError,
      );
      expect(log, isEmpty);
    }
  });
  void route() => r.addRoute(
    id: 'shop.item',
    path: '/shop/:id',
    external: true,
    guards: ['owner'],
    params: {'id': 'int', 'new': 'bool?', 'q': 'String?'},
    handler: (a) {
      log.add('route');
      return a;
    },
  );
  void action(String id) => r.addAction(
    id: id,
    guards: [],
    params: {'id': 'int'},
    handler: (a) async {
      log.add('action');
      return a['id'];
    },
  );
  test(
    'URL decoding, optional query, static priority, external restriction',
    () async {
      route();
      r.addGuard('owner', (a) => a['id'] is int);
      r.addRoute(
        id: 'shop.hot',
        path: '/shop/hot',
        external: false,
        guards: [],
        params: {},
        handler: (_) => 42,
      );
      expect(await r.openPath('/shop/3?new=false&q=A%20B', external: true), {
        'id': 3,
        'new': false,
        'q': 'A B',
      });
      expect(await r.open('shop.item', args: {'id': 3}), {
        'id': 3,
        'new': null,
        'q': null,
      });
      expect(await r.openPath('/shop/hot'), 42);
      await expectLater(
        r.openPath('/shop/hot', external: true),
        throwsStateError,
      );
    },
  );
  test('invalid input never reaches guards or handlers', () async {
    route();
    action('shop.buy');
    r.addGuard('owner', (_) {
      log.add('guard');
      return true;
    });
    for (final url in [
      '/shop/x',
      '/shop/1?new=1',
      '/shop/2?id=2',
      '/shop/2?q=a&q=b',
      '/shop/1?other=1',
    ]) {
      await expectLater(r.openPath(url), throwsArgumentError);
    }
    await expectLater(r.open('shop.item'), throwsArgumentError);
    await expectLater(
      r.invoke('shop.buy', args: {'id': '2'}),
      throwsArgumentError,
    );
    await expectLater(r.open('shop.buy'), throwsStateError);
    expect(log, isEmpty);
  });
  test('path schema and collisions checked at registration', () {
    route();
    expect(route, throwsStateError);
    void other(String type) => r.addRoute(
      id: 'other',
      path: '/shop/:x',
      external: true,
      guards: [],
      params: {'x': type},
      handler: (_) => null,
    );
    expect(() => other('int?'), throwsArgumentError);
    expect(() => other('String'), throwsStateError);
  });
  test(
    'module guards work across entries, dependencies deduplicate, prefix is bounded',
    () async {
      route();
      action('shop.buy');
      action('shopping.buy');
      r.addModuleGuards('shop', ['owner', 'auth']);
      r.addGuard('owner', (a) {
        log.add('owner');
        return true;
      }, dependsOn: ['auth']);
      r.addGuard('auth', (a) async {
        log.add('auth');
        return a['id'] == 1;
      });
      await r.openPath('/shop/1');
      await r.open('shop.item', args: {'id': 1});
      expect(await r.invoke('shop.buy', args: {'id': 1}), 1);
      await expectLater(
        r.invoke('shop.buy', args: {'id': 2}),
        throwsStateError,
      );
      await expectLater(r.openPath('/shop/2'), throwsStateError);
      await r.invoke('shopping.buy', args: {'id': 2});
      expect(log, [
        'auth',
        'owner',
        'route',
        'auth',
        'owner',
        'route',
        'auth',
        'owner',
        'action',
        'auth',
        'auth',
        'action',
      ]);
    },
  );
  test('missing and cyclic guards fail before checks', () async {
    route();
    r.addGuard('owner', (_) {
      log.add('owner');
      return true;
    }, dependsOn: ['auth']);
    await expectLater(r.openPath('/shop/1'), throwsStateError);
    r.addGuard('auth', (_) => true, dependsOn: ['owner']);
    await expectLater(r.openPath('/shop/1'), throwsStateError);
    expect(log, isEmpty);
  });
  test('async guard exceptions propagate without handler execution', () async {
    route();
    r.addGuard('owner', (_) async => throw FormatException());
    await expectLater(r.openPath('/shop/1'), throwsFormatException);
    expect(log, isEmpty);
  });
}
