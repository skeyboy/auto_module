import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gx_state/gx_state.dart';

void main() {
  testWidgets('module scopes isolate roots and fall back to shared', (
    tester,
  ) async {
    final shared = ProviderContainer.test();
    final modules = GxModuleContainerRegistry(shared: shared);
    addTearDown(modules.dispose);
    final provider = Provider((_) => Object());
    final seen = <String, Object>{};
    for (final id in ['a', 'b']) {
      modules.registerModuleContainer(id, ProviderContainer.test());
    }
    await tester.pumpWidget(
      GxStateScope(
        container: shared,
        child: Column(
          children: [
            for (final id in ['a', 'b', 'c'])
              GxModuleStateScope(
                registry: modules,
                moduleId: id,
                child: Consumer(
                  builder: (_, ref, child) {
                    seen[id] = ref.watch(provider);
                    return const SizedBox();
                  },
                ),
              ),
          ],
        ),
      ),
    );
    expect(seen.values.toSet(), hasLength(3));
    expect(seen['c'], same(shared.read(provider)));
    expect(seen['a'], same(modules.containerFor('a').read(provider)));
    await tester.pumpWidget(const SizedBox());
  });

  test('ownership, duplicates, unregister and idempotent shutdown', () {
    final shared = ProviderContainer.test();
    final borrowed = ProviderContainer.test();
    final modules = GxModuleContainerRegistry(shared: shared);
    var disposed = 0;
    final provider = Provider((ref) {
      ref.onDispose(() => disposed++);
      return Object();
    });
    shared.read(provider);
    borrowed.read(provider);
    modules.registerModuleContainer('a', borrowed);
    for (final id in ['b', 'c']) {
      modules.registerModuleContainer(
        id,
        ProviderContainer()..read(provider),
        ownership: GxContainerOwnership.owned,
      );
    }
    expect(
      () => modules.registerModuleContainer('a', shared),
      throwsStateError,
    );
    expect(
      () => modules.registerModuleContainer('d', shared),
      throwsArgumentError,
    );
    expect(
      () => modules.registerModuleContainer(
        'd',
        borrowed,
        ownership: GxContainerOwnership.owned,
      ),
      throwsArgumentError,
    );
    expect(() => modules.containerFor(' '), throwsArgumentError);
    modules.unregisterModuleContainer('b');
    expect(disposed, 1);
    expect(modules.containerFor('b'), same(shared));
    modules.dispose();
    modules.dispose();
    expect(disposed, 2);
    expect(() => modules.containerFor('a'), throwsStateError);
  });
}
