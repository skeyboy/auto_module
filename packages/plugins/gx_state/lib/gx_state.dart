import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
export 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shares the host's container with widgets. The host owns its lifecycle.
class GxStateScope extends StatelessWidget {
  const GxStateScope({super.key, required this.container, required this.child});
  final ProviderContainer container;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      UncontrolledProviderScope(container: container, child: child);
}

/// The registry disposes only containers explicitly transferred to it.
enum GxContainerOwnership { borrowed, owned }

/// Configure before mounting scopes. The shared fallback is always borrowed.
final class GxModuleContainerRegistry {
  GxModuleContainerRegistry({required this.shared});

  final ProviderContainer shared;
  final _modules = <String, ProviderContainer>{};
  final _owned = Set<ProviderContainer>.identity();
  bool _disposed = false;

  void _check(String moduleId) {
    if (_disposed) throw StateError('Registry disposed');
    if (moduleId.isEmpty || moduleId.trim() != moduleId) {
      throw ArgumentError.value(moduleId, 'moduleId');
    }
  }

  /// Register a distinct root container, never a child of the shared container.
  void registerModuleContainer(
    String moduleId,
    ProviderContainer container, {
    GxContainerOwnership ownership = GxContainerOwnership.borrowed,
  }) {
    _check(moduleId);
    if (_modules.containsKey(moduleId)) {
      throw StateError('Duplicate module: $moduleId');
    }
    if (identical(container, shared) ||
        _modules.values.any((other) => identical(container, other))) {
      throw ArgumentError('Expected a distinct module container');
    }
    _modules[moduleId] = container;
    if (ownership == GxContainerOwnership.owned) _owned.add(container);
  }

  ProviderContainer containerFor(String moduleId) {
    _check(moduleId);
    return _modules[moduleId] ?? shared;
  }

  /// Unmount the module's widgets first. Borrowed containers remain usable.
  void unregisterModuleContainer(String moduleId) {
    _check(moduleId);
    final container = _modules.remove(moduleId);
    if (container != null && _owned.remove(container)) container.dispose();
  }

  /// Unmount all module scopes before closing this registry.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _modules.clear();
    for (final container in _owned) {
      container.dispose();
    }
    _owned.clear();
  }
}

/// Borrows the module container or the registry's shared fallback.
class GxModuleStateScope extends StatelessWidget {
  const GxModuleStateScope({
    super.key,
    required this.registry,
    required this.moduleId,
    required this.child,
  });

  final GxModuleContainerRegistry registry;
  final String moduleId;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      GxStateScope(container: registry.containerFor(moduleId), child: child);
}
