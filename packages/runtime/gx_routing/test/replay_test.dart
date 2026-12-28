import 'package:flutter_test/flutter_test.dart';
import 'package:gx_runtime/gx_runtime.dart';
import 'package:gx_routing/gx_routing.dart';

void main() {
  const id = 'audit.read';
  const once = ActionReplayPolicy.onceAfterConfirmation;
  final challenge = throwsA(isA<GxLoginRequired>());
  late GxSession s;
  late GxRegistry r;
  late int runs;
  late bool fail;
  setUp(() {
    runs = 0;
    fail = false;
    s = GxSession();
    addTearDown(s.dispose);
    r = GxRegistry();
    installSessionGuards(r, s, ['permission_read']);
    r.addAction(
      id: id,
      guards: ['permission_read'],
      params: {},
      handler: (_) {
        runs++;
        if (fail) throw const FormatException();
        return runs;
      },
    );
  });
  Future<GxPendingAction> stage() async {
    s.registerReplayPolicy(id, once);
    await expectLater(s.invokeWithReplay(r, id), challenge);
    return s.pendingAction!;
  }

  void login() => s.signIn('alice', permissions: {'read'});
  Future<Object?> confirm(GxPendingAction p) =>
      s.replayPendingAction(r, p, confirmed: true);

  test('whitelist and explicit invocation both required', () async {
    expect(s.replayPolicyFor(id), ActionReplayPolicy.never);
    s.registerReplayPolicy('other', once);
    await expectLater(s.invokeWithReplay(r, id), challenge);
    expect(s.pendingAction, isNull);
    s.registerReplayPolicy(id, once);
    await expectLater(r.invoke(id), challenge);
    expect(s.pendingAction, isNull);
    login();
    expect(await s.invokeWithReplay(r, id), 1);
    expect(s.pendingAction, isNull);
  });
  test(
    'no automatic dispatch, original registry only, concurrent consume once',
    () async {
      final p = await stage();
      await expectLater(confirm(p), throwsStateError);
      login();
      expect(runs, 0);
      final other = GxRegistry();
      installSessionGuards(other, s, []);
      await expectLater(
        s.replayPendingAction(other, p, confirmed: true),
        throwsStateError,
      );
      final result = confirm(p);
      await expectLater(confirm(p), throwsStateError);
      expect(await result, 1);
      expect(runs, 1);
    },
  );
  test('handler login errors do not create a second dispatch', () async {
    s.registerReplayPolicy('public.read', once);
    r.addAction(
      id: 'public.read',
      guards: [],
      params: {},
      handler: (_) {
        runs++;
        throw const GxLoginRequired();
      },
    );
    await expectLater(s.invokeWithReplay(r, 'public.read'), challenge);
    expect(runs, 1);
    expect(s.pendingAction, isNull);
  });
  test('decline and stale confirmation cannot run another request', () async {
    final old = await stage();
    login();
    await s.replayPendingAction(r, old, confirmed: false);
    expect(s.pendingAction, isNull);
    s.signOut();
    await stage();
    login();
    await expectLater(confirm(old), throwsStateError);
    expect(runs, 0);
  });
  test('denied and throwing replays are consumed', () async {
    final denied = await stage();
    s.signIn('alice');
    await expectLater(confirm(denied), throwsStateError);
    expect(s.pendingAction, isNull);
    expect(runs, 0);
    s.signOut();
    final p = await stage();
    login();
    fail = true;
    await expectLater(confirm(p), throwsFormatException);
    await expectLater(confirm(p), throwsStateError);
    expect(runs, 1);
  });
  test('session transitions and policy removal invalidate intent', () async {
    for (final change in <void Function()>[
      () => s.signOut(),
      () => s.expire(),
      () => s.signIn('bob'),
      () => s.updateGrants(roles: {}, permissions: {}),
      () => s.registerReplayPolicy(id, ActionReplayPolicy.never),
    ]) {
      s.signOut();
      final p = await stage();
      login();
      change();
      expect(s.pendingAction, isNull);
      await expectLater(confirm(p), throwsStateError);
    }
    expect(runs, 0);
  });
  test('expired sessions and late anonymous failures cannot stage', () async {
    s.registerReplayPolicy(id, once);
    final result = s.invokeWithReplay(r, id);
    s.signOut();
    await expectLater(result, challenge);
    expect(s.pendingAction, isNull);
    s.expire();
    await expectLater(s.invokeWithReplay(r, id), challenge);
    expect(s.pendingAction, isNull);
  });
}
