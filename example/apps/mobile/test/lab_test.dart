import 'package:example_mobile/gx_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:gx_routing/gx_routing.dart';
import 'package:gx_runtime/gx_runtime.dart';
import 'package:material_ui/material_ui.dart';

Future<void> openLab(WidgetTester tester) async {
  final router = await bootstrapGx();
  addTearDown(() => GetIt.I.reset());
  await tester.pumpWidget(gxApp(router));
  await tester.pumpAndSettle();
  await tap(tester, '实验');
}

Future<void> tap(WidgetTester tester, String text) async {
  final target = find.text(text).first;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'filter: static route wins, list and enum survive both navigation modes',
    (tester) async {
      await openLab(tester);
      for (final entry in {
        '契约筛选 · 第 2 页': '第 2 页',
        'URL 筛选 · 默认页': '第 1 页',
      }.entries) {
        await tap(tester, entry.key);
        expect(find.text(entry.value), findsOneWidget);
        expect(find.text('状态：pending'), findsOneWidget);
        expect(find.text('A'), findsOneWidget);
        expect(find.text('B'), findsOneWidget);
        expect(find.text('订单 #42'), findsOneWidget);
        expect(find.text('订单 #73'), findsNothing);
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
      final registry = GetIt.I<GxRegistry>();
      expect(
        registry.resolvePath('/orders/filter', external: true).id,
        'profile.filter',
      );
      expect(
        () => registry.resolvePath('/catalog/lab', external: true),
        throwsStateError,
      );
      for (final query in [
        'status=unknown',
        'page=wrong',
        'tags=A&tags=B',
        'extra=1',
      ]) {
        expect(
          () => registry.resolvePath('/orders/filter?$query'),
          throwsArgumentError,
        );
      }
    },
  );
  for (final confirm in [false, true]) {
    testWidgets('pending refresh needs an explicit choice: $confirm', (
      tester,
    ) async {
      await openLab(tester);
      final session = GetIt.I<GxSession>();
      expect(
        session.replayPolicyFor('profile.approve'),
        ActionReplayPolicy.never,
      );
      await tap(tester, '刷新订单摘要');
      final pending = session.pendingAction!;
      expect(pending.actionId, 'catalog.refresh');
      await tester.tap(find.byKey(const Key('member')));
      await tester.pumpAndSettle();
      expect(find.text('登录完成，刷新尚未执行。是否继续？'), findsOneWidget);
      expect(find.byKey(const Key('refresh-result')), findsNothing);
      await tap(tester, confirm ? '确认刷新' : '放弃刷新');
      expect(find.text(confirm ? '已刷新：2 笔示例订单' : '已放弃，本次未执行'), findsOneWidget);
      expect(session.pendingAction, isNull);
      await expectLater(
        session.replayPendingAction(
          GetIt.I<GxRegistry>(),
          pending,
          confirmed: true,
        ),
        throwsStateError,
      );
    });
  }
  testWidgets('cancel login removes pending refresh', (tester) async {
    await openLab(tester);
    await tap(tester, '刷新订单摘要');
    await tap(tester, '取消登录');
    expect(GetIt.I<GxSession>().pendingAction, isNull);
    expect(find.text('已取消登录，未保留刷新请求'), findsOneWidget);
  });
}
