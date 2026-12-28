part of '../gx_cli.dart';

const _pluginNames = {'network', 'l10n', 'state'};

Set<String> _plugins(Project pr) {
  final selected = strings(pr.config['plugins'] ?? const []).toSet();
  final unknown = selected.difference(_pluginNames);
  if (unknown.isNotEmpty) throw FormatException('Unknown plugins: $unknown');
  return selected;
}

Future<void> addPlugin(Project pr, String name) async {
  if (!_pluginNames.contains(name))
    throw FormatException('Unknown plugin: $name');
  final selected = _plugins(pr);
  final package = 'gx_$name';
  final location = p.join(await framework(), package);
  if (readMap(p.join(location, 'pubspec.yaml'))['name'] != package) {
    throw StateError('Expected $package in $location');
  }
  final hosts = pr.apps.map(pr.appDir).toList();
  // Check all hosts before writing any of them.
  for (final host in hosts) {
    final file = p.join(host, 'pubspec.yaml');
    final deps = readMap(file)['dependencies'] as Map;
    final old = deps[package];
    if (deps.containsKey(package) &&
        (old is! Map || old['path'] != p.relative(location, from: host))) {
      throw StateError('$package dependency already exists in $file');
    }
  }
  for (final host in hosts) {
    dependency(host, package, location);
  }
  if (selected.add(name)) {
    final names = _pluginNames.where(selected.contains).toList();
    update(p.join(pr.root.path, 'gx.yaml'), ['plugins'], names);
    pr.config['plugins'] = names;
  }
}

String pluginImports(Project pr) {
  final selected = _plugins(pr);
  return [
    "import 'package:material_ui/material_ui.dart' show MaterialApp;",
    if (selected.contains('network'))
      "import 'package:gx_core/gx_core.dart' show AuthTokenStore;",
    for (final name in _pluginNames.where(selected.contains))
      "import 'package:gx_$name/gx_$name.dart' as gx_$name;",
  ].join('\n');
}

String pluginSetup(Project pr) {
  final selected = _plugins(pr);
  return [
    if (selected.contains('network'))
      '''  if (!locator.isRegistered<gx_network.Dio>()) {
    locator.registerLazySingleton<gx_network.Dio>(
      () => gx_network.createGxDio(
        baseUrl: const String.fromEnvironment('GX_BASE_URL'),
        readToken: () => locator.isRegistered<gx_network.GxTokenSource>()
            ? locator<gx_network.GxTokenSource>().accessToken
            : locator.isRegistered<AuthTokenStore>() ? locator<AuthTokenStore>().accessToken : null,
      ),
      dispose: (dio) => dio.close(force: true),
    );
  }''',
    if (selected.contains('l10n'))
      '''  if (!locator.isRegistered<gx_l10n.GxLocale>()) {
    locator.registerSingleton<gx_l10n.GxLocale>(gx_l10n.GxLocale(), dispose: (value) => value.dispose());
  }''',
    if (selected.contains('state'))
      '''  if (!locator.isRegistered<gx_state.ProviderContainer>()) {
    locator.registerSingleton<gx_state.ProviderContainer>(gx_state.ProviderContainer(), dispose: (value) => value.dispose());
  }''',
  ].join('\n');
}

/// Emit at file scope in gx_app.dart, including when no plugins are selected.
String pluginWrapper(Project pr) {
  final selected = _plugins(pr);
  final locale = selected.contains('l10n');
  final state = selected.contains('state');
  var app = 'MaterialApp.router(routerConfig: config)';
  if (locale) {
    app = '''ValueListenableBuilder<Locale?>(
      valueListenable: locator<gx_l10n.GxLocale>(),
      builder: (_, locale, child) => MaterialApp.router(
        routerConfig: config,
        locale: locale,
        supportedLocales: gx_l10n.GxL10n.supportedLocales,
        localizationsDelegates: gx_l10n.GxL10n.delegates,
      ),
    )''';
  }
  if (state) {
    app =
        '''gx_state.GxStateScope(
    container: locator<gx_state.ProviderContainer>(),
    child: $app,
  )''';
  }
  return '''Widget gxApp(GxAppRouter router, {GetIt? container}) {
  final config = router.gxConfig();
${locale || state ? '  final locator = container ?? GetIt.I;\n' : ''}  return $app;
}''';
}
