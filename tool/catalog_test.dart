// Offline regression checks: dart tool/catalog_test.dart
import 'dart:io';

import 'package:gx_cli/gx_cli.dart';
import 'release.dart' show runRelease;

void expectFailure(void Function() action, String message) {
  try {
    action();
  } on StateError catch (e) {
    if (!e.message.contains(message)) rethrow;
    return;
  }
  throw StateError('Expected failure: $message');
}

void main() {
  final tool = File.fromUri(Platform.script).parent;
  final original = Directory.current;
  final fixture = tool.createTempSync('catalog-test-');
  const path = 'packages/tooling/gx_cli/lib/src/package_source.dart';
  final template = File('${tool.parent.path}/$path').readAsStringSync();
  try {
    Directory.current = fixture;
    const hosted = PackageSource.hosted();
    if (hosted.spec('.', 'gx_runtime') != '^$gxVersion') {
      throw StateError('Hosted resolution requires checkout');
    }
    for (final name in [
      'gx_cli',
      'gx_database_tools',
      'gx_database',
      'gx_contracts',
    ]) {
      try {
        hosted.spec('.', name);
        throw StateError('Allowed hosted dependency: $name');
      } on ArgumentError {
        // Expected for tooling and local packages.
      }
    }

    final catalog = File(path)..createSync(recursive: true);
    catalog.writeAsStringSync(template);
    File manifest(String group, String name) =>
        File('packages/$group/$name/pubspec.yaml')
          ..createSync(recursive: true)
          ..writeAsStringSync('name: $name\n');
    manifest('tooling', 'gx_cli');
    for (final entry in appPackageGroups.entries) {
      manifest(entry.value, entry.key);
    }
    manifest('plugins', 'gx_database');
    manifest('plugins', 'gx_contracts');
    manifest('runtime/gx_runtime/example', 'gx_nested');
    void sync() => runRelease(['--sync-catalog']);
    void check() => runRelease([]);
    void unchanged(String expected) {
      if (catalog.readAsStringSync() != expected)
        throw StateError('Unexpected catalog change');
    }

    sync();
    unchanged(template);
    final added = manifest('plugins', 'gx_new');
    expectFailure(check, 'Catalog drift');
    unchanged(template);
    sync();
    final updated = catalog.readAsStringSync();
    if (!updated.contains("'gx_new': 'plugins'"))
      throw StateError('Missing new plugin');
    sync();
    unchanged(updated);
    added.writeAsStringSync('name: gx_wrong\n');
    expectFailure(sync, 'incorrect name');
    added.deleteSync();
    expectFailure(sync, 'Missing or linked manifest');
    final link = Link(added.path)..createSync(catalog.absolute.path);
    expectFailure(sync, 'linked manifest');
    link.deleteSync();
    added.parent.deleteSync();
    final linkedPackage = Link(added.parent.path)
      ..createSync(catalog.parent.absolute.path);
    expectFailure(sync, 'Linked package');
    linkedPackage.deleteSync();
    expectFailure(check, 'Catalog drift');
    unchanged(updated);
    sync();
    unchanged(template);
    print('Catalog checks passed.');
  } finally {
    Directory.current = original;
    fixture.deleteSync(recursive: true);
  }
}
