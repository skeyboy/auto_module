import 'package:get_it/get_it.dart';
import 'package:gx_runtime/gx_runtime.dart';
import 'package:test/test.dart';

void main() {
  test(
    'failed bootstrap disposes only its own bindings and permits retry',
    () async {
      final locator = GetIt.asNewInstance();
      addTearDown(locator.reset);
      locator.registerSingleton<String>('host');
      var disposed = false;
      final failure = StateError('test failed at DI stage');
      await expectLater(
        bootstrapInScope(locator, () async {
          locator.registerSingleton<GxRegistry>(
            GxRegistry(),
            dispose: (_) async {
              disposed = true;
            },
          );
          throw failure;
        }),
        throwsA(same(failure)),
      );
      expect(disposed, isTrue);
      expect(locator<String>(), 'host');
      expect(locator.isRegistered<GxRegistry>(), isFalse);
      await bootstrapInScope(locator, () async {
        locator.registerSingleton<GxRegistry>(GxRegistry());
      });
      expect(locator.isRegistered<GxRegistry>(), isTrue);
      await expectLater(
        bootstrapInScope(locator, () async {}),
        throwsStateError,
      );
    },
  );
}
