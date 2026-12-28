import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gx_l10n/gx_l10n.dart';

void main() {
  testWidgets('regional Chinese, live updates and unsupported fallback', (
    tester,
  ) async {
    final locale = GxLocale(const Locale('zh', 'CN'));
    addTearDown(locale.dispose);
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: locale,
        builder: (_, value, child) => WidgetsApp(
          color: const Color(0xff000000),
          locale: value,
          supportedLocales: GxL10n.supportedLocales,
          localizationsDelegates: GxL10n.delegates,
          builder: (context, child) => Text(GxL10n.of(context).retry),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('重试'), findsOneWidget);
    locale.value = const Locale('fr');
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
  });
}
