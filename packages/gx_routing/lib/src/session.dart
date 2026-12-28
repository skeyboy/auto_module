part of '../gx_routing.dart';

enum GxStatus { anonymous, authenticated, expired }

/// Host supplies trusted identities and grants, never URL parameters.
class GxSession extends ChangeNotifier {
  GxStatus _status = GxStatus.anonymous;
  String? _user;
  Set<String> _roles = const {}, _permissions = const {};
  int _revision = 0;
  Timer? _expiry;
  DateTime? _expiresAt;
  int get revision => _revision;
  GxStatus get status => _status;
  String? get userId => _user;
  Set<String> get roles => _roles;
  Set<String> get permissions => _permissions;
  bool get signedIn =>
      _status == GxStatus.authenticated &&
      (_expiresAt?.isAfter(DateTime.now()) ?? true);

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

  void signOut() => _clear(GxStatus.anonymous);
  void expire() => _clear(GxStatus.expired);
  void _clear(GxStatus status) {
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
    _expiry?.cancel();
    super.dispose();
  }
}

class GxLoginRequired implements Exception {
  const GxLoginRequired();
}

void installSessionGuards(
  GxRegistry registry,
  GxSession session,
  List<String> policies,
) {
  registry.sessionRevision = () => session.revision;
  registry.addGuard('signed_in', (_) {
    if (!session.signedIn) throw const GxLoginRequired();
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
}
