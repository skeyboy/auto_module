import 'package:example_desktop/gx_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('cancel login, resume URL once, then expire the session', (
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

    expect(find.byType(NavigationRail), findsOneWidget);
    await tap(find.text('账户'));
    await tap(find.text('取消登录'));
    expect(router.stack.length, 1);
    await tap(find.byKey(const Key('path')));
    await tap(find.byKey(const Key('admin')));
    expect(find.text('订单 #73'), findsOneWidget);
    expect(find.text('来源：url'), findsOneWidget);
    expect(router.stack.length, 2);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(find.text('打开受保护的账户页'));
    await tap(find.text('模拟会话过期'));
    expect(find.text('当前身份 · 访客'), findsOneWidget);
    expect(router.stack.length, 1);
    await tap(find.byKey(const Key('typed')));
    expect(find.text('模拟登录'), findsOneWidget);
  });
}
