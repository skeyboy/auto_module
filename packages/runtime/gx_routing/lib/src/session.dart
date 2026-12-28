part of '../gx_routing.dart';

/// The current lifecycle state of an in-memory session.
enum GxStatus { anonymous, authenticated, expired }

/// Only opt in for idempotent, parameterless actions protected by session guards.
enum ActionReplayPolicy { never, onceAfterConfirmation }

/// A single confirmation target. Identity distinguishes repeated requests.
final class GxPendingAction {
  GxPendingAction._(this.actionId, this._installation);
  final String actionId;
  final Object _installation;
}

/// Host supplies trusted identities and grants, never URL parameters.
class GxSession extends ChangeNotifier {
  final _policies = <String, ActionReplayPolicy>{};
  final _installations = Expando<Object>();
  GxPendingAction? _pending;
  bool _disposed = false;

  ActionReplayPolicy replayPolicyFor(String actionId) =>
      _policies[actionId] ?? ActionReplayPolicy.never;

  /// Setting [ActionReplayPolicy.never] revokes the entry and any pending use.
  void registerReplayPolicy(String actionId, ActionReplayPolicy policy) {
    if (_disposed) throw StateError('Session disposed');
    if (actionId.isEmpty || actionId.trim() != actionId) {
      throw ArgumentError.value(actionId, 'actionId');
    }
    if (policy == ActionReplayPolicy.never) {
      _policies.remove(actionId);
      if (_pending?.actionId == actionId) _pending = null;
    } else {
      _policies[actionId] = policy;
    }
  }

  GxPendingAction? get pendingAction => _pending;

  /// Explicit staging path. The original login challenge still reaches the UI.
  /// First pending action wins. No arguments, handlers or credentials are kept.
  Future<Object?> invokeWithReplay(GxRegistry registry, String actionId) async {
    final installation = _installations[registry];
    if (_disposed || installation == null) {
      throw StateError('Expected an active registry with session guards');
    }
    final start = revision;
    final eligible =
        status == GxStatus.anonymous &&
        replayPolicyFor(actionId) == ActionReplayPolicy.onceAfterConfirmation;
    try {
      return await registry.invoke(actionId);
    } on GxLoginRequired catch (challenge) {
      // Do not stage a handler failure masquerading as a guard challenge.
      if (identical(challenge, installation) &&
          eligible &&
          !_disposed &&
          start == revision &&
          replayPolicyFor(actionId) ==
              ActionReplayPolicy.onceAfterConfirmation) {
        _pending ??= GxPendingAction._(actionId, installation);
      }
      rethrow;
    }
  }

  /// Pass the exact request displayed to the user. Declining discards it.
  Future<Object?> replayPendingAction(
    GxRegistry registry,
    GxPendingAction request, {
    required bool confirmed,
  }) async {
    if (!identical(request, _pending) ||
        !identical(request._installation, _installations[registry])) {
      throw StateError('Unknown pending action or registry');
    }
    if (!confirmed) {
      _pending = null;
      return null;
    }
    if (!signedIn) throw StateError('Not signed in');
    // Consume before dispatch, including on guard denial or handler failure.
    _pending = null;
    return await registry.invoke(request.actionId);
  }

  GxStatus _status = GxStatus.anonymous;
  String? _user;
  Set<String> _roles = const {}, _permissions = const {};
  int _revision = 0;
  Timer? _expiry;
  DateTime? _expiresAt;

  /// Increments whenever the identity or grants change.
  int get revision => _revision;
  GxStatus get status => _status;
  String? get userId => _user;
  Set<String> get roles => _roles;
  Set<String> get permissions => _permissions;

  /// Whether the authenticated session has not yet expired.
  bool get signedIn =>
      _status == GxStatus.authenticated &&
      (_expiresAt?.isAfter(DateTime.now()) ?? true);

  /// Installs a trusted identity and schedules expiration when supplied.
  void signIn(
    String userId, {
    Set<String> roles = const {},
    Set<String> permissions = const {},
    DateTime? expiresAt,
  }) {
    if (userId.trim().isEmpty) throw ArgumentError('Missing user ID');
    if (expiresAt != null && !expiresAt.isAfter(DateTime.now())) {
      expire();
      return;
    }
    if (_status != GxStatus.anonymous) _pending = null;
    _expiry?.cancel();
    _expiresAt = expiresAt;
    if (expiresAt != null)
      _expiry = Timer(expiresAt.difference(DateTime.now()), expire);
    _user = userId;
    _roles = Set.unmodifiable(roles);
    _permissions = Set.unmodifiable(permissions);
    _status = GxStatus.authenticated;
    _changed();
  }

  /// Replaces grants for the current identity without extending its lifetime.
  void updateGrants({
    required Set<String> roles,
    required Set<String> permissions,
  }) {
    if (!signedIn) throw StateError('Not signed in');
    signIn(
      _user!,
      roles: roles,
      permissions: permissions,
      expiresAt: _expiresAt,
    );
  }

  /// Discards the identity, roles and permissions.
  void signOut() => _clear(GxStatus.anonymous);

  /// Clears grants and marks the session expired rather than anonymous.
  void expire() => _clear(GxStatus.expired);
  void _clear(GxStatus status) {
    _pending = null;
    _expiry?.cancel();
    _expiresAt = null;
    _status = status;
    _user = null;
    _roles = const {};
    _permissions = const {};
    _changed();
  }

  void _changed() {
    _revision++;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _pending = null;
    _revision++;
    _expiry?.cancel();
    super.dispose();
  }
}

/// Signals that the current navigation needs an authenticated session.
class GxLoginRequired implements Exception {
  const GxLoginRequired();
}

/// Registers signed-in checks and the role and permission guards named by the host.
void installSessionGuards(
  GxRegistry registry,
  GxSession session,
  List<String> policies,
) {
  registry.sessionRevision = () => session.revision;
  final challenge = GxLoginRequired();
  registry.addGuard('signed_in', (_) {
    if (!session.signedIn) throw challenge;
    return true;
  });
  for (final policy in policies.toSet()) {
    final role = policy.startsWith('role_');
    if (!role && !policy.startsWith('permission_')) continue;
    final grant = policy.substring(role ? 5 : 11);
    if (grant.isEmpty) throw ArgumentError('Empty grant: $policy');
    registry.addGuard(
      policy,
      (_) =>
          session.signedIn &&
          (role ? session.roles : session.permissions).contains(grant),
      dependsOn: ['signed_in'],
    );
  }
  session._installations[registry] = challenge;
}
