import 'package:example_desktop/gx_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:gx_l10n/gx_l10n.dart';
import 'package:gx_network/gx_network.dart';
import 'package:gx_routing/gx_routing.dart';
import 'package:gx_runtime/gx_runtime.dart';
import 'package:gx_state/gx_state.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'shared and owned counters remain independent across tabs and locale changes',
    (tester) async {
      final router = await bootstrapGx();
      addTearDown(() => GetIt.I.reset());
      await tester.pumpWidget(gxApp(router));
      await tester.pumpAndSettle();
      Future<void> tap(Finder item) async {
        final target = item.first;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap(find.text('实验'));
      await tap(find.byKey(const ValueKey('宿主共享')));
      expect(find.text('宿主共享：1'), findsOneWidget);
      expect(find.text('目录独立：0'), findsOneWidget);
      await tap(find.byKey(const ValueKey('目录独立')));
      await tap(find.byKey(const ValueKey('目录独立')));
      expect(find.text('目录独立：2'), findsOneWidget);
      await tap(find.text('English'));
      expect(find.text('插件文案：Retry'), findsOneWidget);
      await tap(find.text('中文'));
      expect(find.text('插件文案：重试'), findsOneWidget);
      await tap(find.text('跟随系统'));
      expect(GetIt.I<GxLocale>().value, isNull);
      await tap(find.text('首页'));
      await tap(find.text('实验'));
      expect(find.text('宿主共享：1'), findsOneWidget);
      expect(find.text('目录独立：2'), findsOneWidget);
      expect(router.stack.length, 1);
    },
  );
  test('failed install keeps borrowed container and can retry', () async {
    final locator = GetIt.asNewInstance();
    addTearDown(locator.reset);
    final borrowedDio = createGxDio();
    addTearDown(borrowedDio.close);
    final original = borrowedDio.interceptors.toList();
    locator.registerSingleton<Dio>(borrowedDio);
    final shared = ProviderContainer.test();
    final modules = GxModuleContainerRegistry(shared: shared);
    addTearDown(modules.dispose);
    locator.registerSingleton<ProviderContainer>(shared);
    locator.registerSingleton<GxModuleContainerRegistry>(modules);
    modules.registerModuleContainer('catalog', ProviderContainer.test());
    await expectLater(
      bootstrapGx(container: locator),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'reason',
          contains('Duplicate module: catalog'),
        ),
      ),
    );
    expect(locator<Dio>(), same(borrowedDio));
    expect(borrowedDio.interceptors, orderedEquals(original));
    expect(locator<ProviderContainer>(), same(shared));
    expect(locator.isRegistered<GxRegistry>(), isFalse);
    expect(locator.isRegistered<GxSession>(), isFalse);
    modules.unregisterModuleContainer('catalog');
    await bootstrapGx(container: locator);
    expect(borrowedDio.interceptors, hasLength(original.length + 2));
    expect(modules.containerFor('catalog'), isNot(same(shared)));
    expect(modules.containerFor('profile'), same(shared));
  });
}
