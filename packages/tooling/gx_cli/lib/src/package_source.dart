part of '../gx_cli.dart';

/// This is deliberately the entire allow-list for generated apps. Tooling
/// packages must never become app dependencies, even via a CLI plugin.
const appPackageGroups = {
  'gx_annotations': 'runtime',
  'gx_core': 'runtime',
  'gx_runtime': 'runtime',
  'gx_routing': 'runtime',
  'gx_builder': 'builders',
  'gx_network': 'plugins',
  'gx_l10n': 'plugins',
  'gx_state': 'plugins',
};
const gxVersion = '0.2.0';

/// Resolves framework dependencies from a source checkout or a hosted release.
class PackageSource {
  final String? root;
  const PackageSource.hosted() : root = null;
  const PackageSource.local(String path) : root = path;
  String get mode => root == null ? 'hosted' : 'local';

  static Future<PackageSource> resolve([Project? project]) async {
    final mode =
        project?.config['packageSource'] ??
        Platform.environment['GX_PACKAGE_SOURCE'];
    if (mode == 'hosted') return const PackageSource.hosted();
    if (mode != null && mode != 'local')
      throw FormatException('packageSource must be local or hosted');
    final uri = await Isolate.resolvePackageUri(
      Uri.parse('package:gx_cli/gx_cli.dart'),
    );
    if (uri?.scheme == 'file') {
      final cli = p.dirname(p.dirname(uri!.toFilePath()));
      final packages = p.dirname(p.dirname(cli));
      if (p.basename(cli) == 'gx_cli' &&
          p.basename(p.dirname(cli)) == 'tooling' &&
          p.basename(packages) == 'packages')
        return PackageSource.local(packages);
    }
    if (mode == 'local')
      throw StateError(
        'Local packages require a GX checkout. Run bin/gx from the framework repo.',
      );
    return const PackageSource.hosted();
  }

  /// Returns a pubspec dependency value for an allowed application package.
  Object spec(String dir, String name) {
    final group = appPackageGroups[name];
    if (group == null) throw ArgumentError('Not an application package: $name');
    if (root == null) return '^$gxVersion';
    final location = p.join(root!, group, name);
    if (readMap(p.join(location, 'pubspec.yaml'))['name'] != name)
      throw StateError('Expected $name in $location');
    return {'path': p.relative(location, from: dir).replaceAll('\\', '/')};
  }

  /// Checks or adds a framework dependency without replacing unrelated paths.
  void ensure(
    String dir,
    String name, {
    bool check = false,
    String section = 'dependencies',
  }) {
    final file = p.join(dir, 'pubspec.yaml');
    final deps = readMap(file)[section] as Map?;
    final old = deps?[name];
    final wanted = spec(dir, name);
    if (old == wanted ||
        old is Map && wanted is Map && old['path'] == wanted['path'])
      return;
    if (old is String && wanted is String)
      return; // keep explicit compatible pins; pub resolves constraints
    final legacy =
        root != null &&
        old is Map &&
        old['path'] is String &&
        p.equals(p.normalize(p.join(dir, old['path'])), p.join(root!, name));
    if (old != null && !legacy)
      throw StateError(
        'Conflicting $name in $file. Check packageSource in gx.yaml.',
      );
    if (check)
      throw StateError('Missing or outdated $name in $file; run gx generate');
    update(file, [section, name], wanted);
  }

  String dependencies(String dir, {required bool builder}) {
    String pkg(String name) => '  $name: ${jsonEncode(spec(dir, name))}\n';
    return '''  material_ui: ^1.1.0
  get_it: ^9.2.1
  injectable: ^3.0.0
  auto_route: ^11.1.0
${pkg('gx_runtime')}${builder ? pkg('gx_annotations') : ''}dev_dependencies:
  build_runner: ^2.16.0
  injectable_generator: ^3.1.4
  auto_route_generator: ^10.7.0
${builder ? pkg('gx_builder') : ''}''';
  }
}
