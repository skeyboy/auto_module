import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;

/// Null follows the device locale; setting a locale rebuilds the host app.
class GxLocale extends ValueNotifier<Locale?> {
  GxLocale([super.value]);
}

/// Localized retry and loading labels for English and Chinese.
class GxL10n {
  const GxL10n(this.locale);
  final Locale locale;
  /// Locales accepted by the GX delegate.
  static const supportedLocales = [Locale('en'), Locale('zh')];
  /// GX and Material delegates to install on the host application.
  static const delegates = <LocalizationsDelegate<dynamic>>[
    _Delegate(),
    ...GlobalMaterialLocalizations.delegates,
  ];
  /// Looks up the nearest GX localization in the widget tree.
  static GxL10n of(BuildContext context) =>
      Localizations.of<GxL10n>(context, GxL10n)!;
  String get retry => locale.languageCode == 'zh' ? '重试' : 'Retry';
  String get loading => locale.languageCode == 'zh' ? '加载中…' : 'Loading…';
}

class _Delegate extends LocalizationsDelegate<GxL10n> {
  const _Delegate();
  @override
  bool isSupported(Locale locale) => GxL10n.supportedLocales.any(
    (item) => item.languageCode == locale.languageCode,
  );
  @override
  Future<GxL10n> load(Locale locale) => SynchronousFuture(GxL10n(locale));
  @override
  bool shouldReload(_Delegate old) => false;
}
