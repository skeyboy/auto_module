// Only validates or stages packages. Publishing requires an explicit manual step.
import 'dart:io';

import 'package:gx_cli/gx_cli.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';

void require(bool condition, String message) {
  if (!condition) throw StateError(message);
}

void main(List<String> args) {
  final root = File.fromUri(Platform.script).parent.parent;
  final original = Directory.current;
  try {
    Directory.current = root;
    runRelease(args);
  } on FormatException catch (error) {
    stderr.writeln(error.message);
    exitCode = 64;
  } on StateError catch (error) {
    stderr.writeln('Release check: ${error.message}');
    exitCode = 1;
  } finally {
    Directory.current = original;
  }
}

void runRelease(List<String> args) {
  if (args.isNotEmpty && !(args.length == 2 && args.first == '--stage'))
    throw FormatException('release.sh [--stage NEW_DIRECTORY]');
  final locations = <String, String>{};
  final manifests = <String, Map>{};
  final rendered = <String, String>{};
  final groups = Directory(
    'packages',
  ).listSync(followLinks: false).whereType<Directory>();
  for (final g in groups) {
    final group = p.basename(g.path);
    require(
      ['tooling', 'runtime', 'plugins', 'builders'].contains(group),
      'Unexpected group: $group',
    );
    for (final d in g.listSync(followLinks: false).whereType<Directory>()) {
      final name = p.basename(d.path);
      if (name.startsWith('.')) continue;
      final m = readMap(p.join(d.path, 'pubspec.yaml'));
      require(
        name == m['name'] && !locations.containsKey(name),
        'Duplicate or incorrect name: $name',
      );
      require(
        (appPackageGroups[name] ?? 'tooling') == group,
        'Wrong group for $name',
      );
      require(
        m['version'] == gxVersion && m['publish_to'] == 'none',
        'Check version and source publish guard: $name',
      );
      require(
        (m['description'] as String).length >= 60 &&
            m['description'].length <= 180,
        'Description: $name',
      );
      // GX quality gate; topics and examples are not mandatory for all pub packages.
      final topics = m['topics'];
      require(
        topics is List &&
            topics.isNotEmpty &&
            topics.length <= 5 &&
            topics.toSet().length == topics.length &&
            topics.every(
              (t) =>
                  t is String &&
                  RegExp(r'^[a-z][a-z0-9-]{0,30}[a-z0-9]$').hasMatch(t) &&
                  !t.contains('--'),
            ),
        'Invalid topics: $name',
      );
      String document(String path) {
        final file = File(p.join(d.path, path));
        require(
          file.existsSync() && file.lengthSync() > 0,
          'Missing or empty $name/$path',
        );
        return file.readAsStringSync().trim();
      }

      require(
        document('README.md').startsWith('# $name\n'),
        'README heading: $name',
      );
      final changes = document('CHANGELOG.md');
      require(
        changes.startsWith('## ${m['version']}\n') && changes.contains('\n- '),
        'Missing current changelog section: $name',
      );
      final example = File(p.join(d.path, 'example', 'main.dart')).existsSync()
          ? 'main.dart'
          : 'README.md';
      require(document('example/$example').isNotEmpty, 'Empty example: $name');
      locations[name] = d.path;
      manifests[name] = m;
    }
  }
  require(
    locations.keys.toSet().containsAll(appPackageGroups.keys),
    'Missing application packages',
  );
  final dependencies = <String, Set<String>>{};
  final url = Platform.environment['GX_REPOSITORY'];
  if (url != null)
    require(
      RegExp(r'^https://github\.com/[\w.-]+/[\w.-]+$').hasMatch(url),
      'Expected https://github.com/OWNER/REPO',
    );
  for (final entry in manifests.entries) {
    final name = entry.key, m = entry.value, dir = locations[name]!;
    final group = p.basename(p.dirname(dir));
    final yaml = YamlEditor(
      File(p.join(dir, 'pubspec.yaml')).readAsStringSync(),
    );
    yaml.remove(['publish_to']);
    if (url != null) {
      yaml.update(['repository'], url);
      yaml.update(['issue_tracker'], '$url/issues');
    }
    final refs = dependencies[name] = <String>{};
    for (final section in ['dependencies', 'dev_dependencies']) {
      for (final dep in (m[section] as Map? ?? {}).entries) {
        final String n = dep.key;
        if (dep.value is! Map || dep.value['path'] == null) {
          require(
            !n.startsWith('gx_'),
            'Expected local GX source for $name → $n',
          );
          continue;
        }
        require(
          locations[n] == p.normalize(p.join(dir, dep.value['path'])),
          'Unresolved path for $name → $n',
        );
        final other = p.basename(p.dirname(locations[n]!));
        require(
          group == 'tooling' ? other == 'tooling' : other != 'tooling',
          'Forbidden tooling dependency: $name → $n',
        );
        require(
          other != 'builders' || section == 'dev_dependencies',
          'Builder used at runtime: $name → $n',
        );
        refs.add(n);
        yaml.update([section, n], '^${manifests[n]!['version']}');
      }
    }
    if (name == 'gx_cli') refs.addAll(appPackageGroups.keys);
    final text = yaml.toString();
    require(
      !text.contains('publish_to:') &&
          !RegExp(r'^\s*path:\s+\.', multiLine: true).hasMatch(text),
      'Invalid output for $name',
    );
    require(loadYaml(text)['name'] == name, 'Invalid rendered manifest: $name');
    rendered[name] = text;
  }
  final ordered = <String>[];
  while (dependencies.isNotEmpty) {
    final ready =
        dependencies.keys
            .where((n) => ordered.toSet().containsAll(dependencies[n]!))
            .toList()
          ..sort();
    require(ready.isNotEmpty, 'Dependency cycle: $dependencies');
    ordered.addAll(ready);
    ready.forEach(dependencies.remove);
  }
  print('Release order (${ordered.length} packages): ${ordered.join(' → ')}');
  final license = File('LICENSE');
  if (!license.existsSync())
    print('Not ready to publish: select a license and add LICENSE.');
  if (url == null)
    print('Set GX_REPOSITORY to the actual GitHub repository before staging.');
  if (args.isEmpty) return;
  require(
    license.existsSync() && license.lengthSync() > 0 && url != null,
    'Missing LICENSE or GX_REPOSITORY',
  );
  final target = Directory(args.last).absolute;
  require(
    !p.isWithin(
          Directory('packages').absolute.path,
          p.normalize(target.path),
        ) &&
        FileSystemEntity.typeSync(target.path, followLinks: false) ==
            FileSystemEntityType.notFound,
    'Choose a new directory outside packages',
  );
  for (final name in ordered) {
    final dir = locations[name]!;
    final out = p.join(target.path, name);
    Directory(out).createSync(recursive: true);
    for (final item in [
      'lib',
      'bin',
      'build.yaml',
      'example',
      'README.md',
      'CHANGELOG.md',
    ]) {
      final src = p.join(dir, item);
      final files = Directory(src).existsSync()
          ? Directory(
              src,
            ).listSync(recursive: true, followLinks: false).whereType<File>()
          : [if (File(src).existsSync()) File(src)];
      for (final f in files) {
        final path = p.join(out, p.relative(f.path, from: dir));
        File(path).parent.createSync(recursive: true);
        f.copySync(path);
      }
    }
    license.copySync(p.join(out, 'LICENSE'));
    File(p.join(out, 'pubspec.yaml')).writeAsStringSync(rendered[name]!);
  }
  print('Staged in ${target.path}. No uploads performed.');
}
