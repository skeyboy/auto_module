# gx_l10n

Supply English and Chinese loading and retry labels, Flutter localization delegates and a locale notifier for live language changes.

`GxLocale` 设为 null 时跟随系统。`GxL10n.of(context)` 必须在注册 delegates 的子树中调用。本包不生成业务翻译词条。

## Installation

Flutter SDK and Dart ^3.12.0. For the hosted release:

```sh
flutter pub add gx_l10n
```

## GX integration

Run `gx add l10n` and `gx generate`. The generated `gxApp(router)` binds the notifier and delegates. For manual integration set `supportedLocales` and `localizationsDelegates` on MaterialApp as in the example. Press Retry to switch languages.

## Example

```dart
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
```
