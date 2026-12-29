import 'package:example_mobile/gx_app.dart';
import 'package:example_module_profile/network/profile_orders_api.dart';
import 'package:example_module_profile/network/profile_trace_interceptor.dart';
import 'package:example_module_profile/network/profile_fixture_interceptor.dart';
import 'package:example_module_profile/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:gx_network/gx_network.dart';
import 'package:gx_routing/gx_routing.dart';

void main() {
  test(
    'Retrofit client is lazy, scoped and uses ordered injected interceptors',
    () async {
      final host = GetIt.asNewInstance();
      addTearDown(host.reset);
      final dio = createGxDio();
      addTearDown(dio.close);
      host.registerSingleton<Dio>(dio);
      final initial = dio.interceptors.toList();
      final router = await bootstrapGx(container: host);
      final api = host<ProfileOrdersApi>();
      expect(host<ProfileOrdersApi>(), same(api));
      final installed = dio.interceptors.skip(initial.length).toList();
      expect(installed, hasLength(2));
      expect(installed.first, isA<ProfileTraceInterceptor>());
      expect(installed.last, isA<ProfileFixtureInterceptor>());
      expect(
        (installed.first as ProfileTraceInterceptor).feature,
        same(host<ProfileFeature>()),
      );
      final order = await api.getById(42, source: 'one & two');
      expect(order.id, 42);
      expect(order.source, 'one & two');
      expect(order.feature, 'profile');
      expect(order.approved, isFalse);
      expect((await api.approve(73, {'approved': true})).approved, isTrue);
      await expectLater(
        guardGxApi(() => api.approve(73, {'approved': false})),
        throwsA(isA<GxNetworkFailure>()),
      );
      await expectLater(
        router.registry.authorize('profile.order', {'id': 42}),
        throwsA(isA<GxLoginRequired>()),
      );
      host<GxSession>().signIn('demo');
      await router.registry.authorize('profile.order', {'id': 42});
      await expectLater(
        router.registry.authorize('profile.order', {'id': -1}),
        throwsStateError,
      );
      await expectLater(
        router.registry.invoke('profile.approve', args: {'id': 42}),
        throwsStateError,
      );
      await host.popScope();
      expect(dio.interceptors, orderedEquals(initial));
      expect(host.isRegistered<ProfileOrdersApi>(), isFalse);
      expect(host<Dio>(), same(dio));
    },
  );
}
