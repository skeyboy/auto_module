import 'package:example_mobile/gx_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('typed order → login → denial → grant → path order → approval', (
    tester,
  ) async {
    final router = await bootstrapGx();
    addTearDown(() => GetIt.I.reset());
    await tester.pumpWidget(gxApp(router));
    await tester.pumpAndSettle();
    Future<void> tap(Finder finder) async {
      await tester.tap(finder.first);
      await tester.pumpAndSettle();
    }

    expect(find.byType(NavigationBar), findsOneWidget);
    await tap(find.byKey(const Key('typed')));
    expect(find.text('模拟登录'), findsOneWidget);
    await tap(find.byKey(const Key('member')));
    expect(find.text('订单 #42'), findsOneWidget);
    expect(find.text('来源：navigator'), findsOneWidget);
    expect(find.text('Retrofit · GET /orders/42 · 离线响应'), findsOneWidget);
    await tap(find.text('模拟审批'));
    expect(find.text('已拒绝：需要管理员权限'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(find.text('账户'));
    await tap(find.byKey(const Key('switch')));
    expect(find.text('当前身份 · 管理员'), findsOneWidget);
    await tap(find.byKey(const Key('path')));
    expect(find.text('订单 #73'), findsOneWidget);
    expect(find.text('来源：url'), findsOneWidget);
    await tap(find.text('模拟审批'));
    expect(find.text('订单 #73 模拟审批通过'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
