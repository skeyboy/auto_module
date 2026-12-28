import 'package:flutter/widgets.dart';
import 'package:gx_l10n/gx_l10n.dart';
import 'package:material_ui/material_ui.dart'
    show MaterialApp, Scaffold, TextButton;

void main() => runApp(const LanguageDemo());

class LanguageDemo extends StatefulWidget {
  const LanguageDemo({super.key});
  @override
  State<LanguageDemo> createState() => _LanguageDemoState();
}

class _LanguageDemoState extends State<LanguageDemo> {
  final selected = GxLocale(const Locale('en'));
  @override
  void dispose() {
    selected.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Locale?>(
    valueListenable: selected,
    builder: (_, locale, child) => MaterialApp(
      locale: locale,
      supportedLocales: GxL10n.supportedLocales,
      localizationsDelegates: GxL10n.delegates,
      home: Scaffold(
        body: Center(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => selected.value = locale?.languageCode == 'en'
                  ? const Locale('zh')
                  : const Locale('en'),
              child: Text(GxL10n.of(context).retry),
            ),
          ),
        ),
      ),
    ),
  );
}
