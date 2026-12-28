part of '../gx_runtime.dart';

/// Runs a generated host bootstrap in a dedicated GetIt scope. Successful
/// registrations live until the scope is removed or the container is reset.
/// A failing host installer must not mutate registrations in earlier scopes.
Future<T> bootstrapInScope<T>(
  GetIt locator,
  Future<T> Function() initialize,
) async {
  const name = 'gx.bootstrap';
  if (locator.hasScope(name) || locator.isRegistered<GxRegistry>()) {
    throw StateError(
      'GX already initialized or initializing in this container',
    );
  }
  locator.pushNewScope(scopeName: name);
  try {
    return await initialize();
  } catch (error, stack) {
    try {
      await locator.dropScope(name);
    } catch (cleanup) {
      Error.throwWithStackTrace(
        StateError(
          'GX initialization failed: $error; rollback failed: $cleanup',
        ),
        stack,
      );
    }
    rethrow;
  }
}
