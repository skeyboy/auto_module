import 'package:flutter_test/flutter_test.dart';
import 'package:gx_runtime/gx_runtime.dart';
import 'package:gx_routing/gx_routing.dart';

void main() {
  test(
    'anonymous, authenticated, changed roles, revoked and expired',
    () async {
      final session = GxSession();
      addTearDown(session.dispose);
      final r = GxRegistry();
      installSessionGuards(r, session, ['role_admin', 'permission_audit']);
      int ran = 0;
      r.addAction(
        id: 'audit.read',
        guards: ['role_admin', 'permission_audit'],
        params: {},
        handler: (_) => ++ran,
      );
      await expectLater(
        r.invoke('audit.read'),
        throwsA(isA<GxLoginRequired>()),
      );
      session.signIn('alice', roles: {'admin'});
      await expectLater(r.invoke('audit.read'), throwsStateError);
      session.updateGrants(roles: {'admin'}, permissions: {'audit'});
      expect(await r.invoke('audit.read'), 1);
      session.updateGrants(roles: {}, permissions: {'audit'});
      await expectLater(r.invoke('audit.read'), throwsStateError);
      session.signIn('alice', expiresAt: DateTime(2001));
      expect(session.status, GxStatus.expired);
      expect(session.permissions, isEmpty);
      await expectLater(
        r.invoke('audit.read'),
        throwsA(isA<GxLoginRequired>()),
      );
      expect(ran, 1);
    },
  );
  test('logout during async policy cancels dispatch', () async {
    final s = GxSession()..signIn('alice');
    addTearDown(s.dispose);
    final r = GxRegistry();
    installSessionGuards(r, s, []);
    r.addGuard('wait', (_) async {
      s.signOut();
      return true;
    });
    r.addAction(
      id: 'user.save',
      guards: ['signed_in', 'wait'],
      params: {},
      handler: (_) => fail('stale action ran'),
    );
    await expectLater(r.invoke('user.save'), throwsStateError);
  });
}
