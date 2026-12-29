import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

const _ignored = {
  '.git',
  '.dart_tool',
  '.pub-cache',
  '.pub',
  '.cache',
  '.gradle',
  '.build',
  'build',
  'node_modules',
  'Pods',
};

String _name(FileSystemEntity entry) =>
    entry.path.split(Platform.pathSeparator).last;

Iterable<FileSystemEntity> _walk(Directory root) sync* {
  if (FileSystemEntity.typeSync(root.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    throw FileSystemException('Expected a project directory', root.path);
  }
  for (final entry in root.listSync(followLinks: false)) {
    if (_ignored.contains(_name(entry))) continue;
    yield entry;
    if (entry is Directory) yield* _walk(entry);
  }
}

bool _equal(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _managed(FileSystemEntity e) {
  final name = _name(e);
  return _outputs.contains(name) ||
      _suffixes.any(name.endsWith) ||
      name.endsWith('_contracts.dart') ||
      name == 'pubspec.lock';
}

/// Restores the project snapshot if the callback throws. Use exclusive writes
/// for a full snapshot, or outputsOnly to preserve concurrent source edits.
Future<void> transaction(
  Directory root,
  Future<void> Function() run, {
  bool outputsOnly = false,
}) async {
  final project = Directory(root.resolveSymbolicLinksSync());
  final dirs = <String>{};
  final links = <String, String>{};
  final files = <String, Uint8List>{};
  for (final entry in _walk(project)) {
    if (entry is Directory) dirs.add(entry.path);
    if (outputsOnly && !_managed(entry)) continue;
    if (entry is Link) links[entry.path] = entry.targetSync();
    if (entry is File) files[entry.path] = entry.readAsBytesSync();
  }
  try {
    await run();
  } catch (original) {
    final failures = <FileSystemException>[];
    void restore(void Function() action) {
      try {
        action();
      } on FileSystemException catch (e) {
        failures.add(e);
      }
    }

    // Remove new entries and conflicting types, children first. Never delete
    // recursively: a new directory may contain an excluded cache or repository.
    final current = <FileSystemEntity>[];
    restore(() => current.addAll(_walk(project)));
    if (failures.isNotEmpty) {
      throw StateError('Cannot roll back $original: ${failures.first}');
    }
    for (final entry in current.reversed) {
      if (outputsOnly && !_managed(entry)) continue;
      final path = entry.path;
      restore(() {
        if (entry is Directory && dirs.contains(path)) return;
        if (entry is File && files.containsKey(path)) return;
        if (entry is Link && links[path] == entry.targetSync()) return;
        if (entry is Directory && entry.listSync(followLinks: false).isNotEmpty)
          return;
        entry.deleteSync();
      });
    }
    // Recheck parents in order. If a link could not be removed, never write
    // through it or attempt to restore any of its descendants.
    final safe = {project.path};
    for (final path in dirs) {
      final dir = Directory(path);
      if (!safe.contains(dir.parent.path)) continue;
      restore(() {
        if (FileSystemEntity.typeSync(path, followLinks: false) ==
            FileSystemEntityType.notFound) {
          dir.createSync();
        }
        if (FileSystemEntity.typeSync(path, followLinks: false) !=
            FileSystemEntityType.directory) {
          throw FileSystemException('Cannot restore directory', path);
        }
        safe.add(path);
      });
    }
    files.forEach((path, bytes) {
      final file = File(path);
      if (!safe.contains(file.parent.path)) return;
      restore(() {
        final type = FileSystemEntity.typeSync(path, followLinks: false);
        if (type == FileSystemEntityType.file) {
          if (_equal(bytes, file.readAsBytesSync())) return;
        } else {
          file.createSync(exclusive: true);
        }
        file.writeAsBytesSync(bytes);
      });
    });
    links.forEach((path, target) {
      final link = Link(path);
      if (!safe.contains(link.parent.path)) return;
      restore(() {
        if (!link.existsSync()) link.createSync(target);
      });
    });
    if (failures.isNotEmpty) {
      throw StateError(
        'Incomplete rollback of $original: ${failures.join('; ')}',
      );
    }
    rethrow;
  }
}

const _outputs = {
  'gx_app.dart',
  'gx_navigators.dart',
  'gx_di.dart',
  'gx_router.dart',
  'gx_routes.dart',
  'main_gx.dart',
  'gx_manifest.json',
  'generated_plugin_registrant.dart',
};
const _suffixes = [
  '.gx.dart',
  '.gxnet.dart',
  '.gxnet.json',
  '.module.dart',
  '.gx.json',
  '.g.dart',
  '.gr.dart',
  '.config.dart',
  '.freezed.dart',
  '.mocks.dart',
  '.gen.dart',
  '.drift.dart',
];
const _inputs = ['.dart', '.yaml', '.yml', '.json', '.sql', '.drift'];

Map<String, Uint8List> _sources(Directory root) {
  final result = <String, Uint8List>{};
  for (final entry in _walk(root).whereType<File>()) {
    final name = _name(entry);
    if (name.endsWith('_contracts.dart') ||
        !_inputs.any(name.endsWith) ||
        _outputs.contains(name) ||
        _suffixes.any(name.endsWith))
      continue;
    result[entry.path] = entry.readAsBytesSync();
  }
  return result;
}

/// Watch source changes until SIGINT, allowing an active [generate] to finish.
/// No initial generation. Failed generations are retried on the next change.
Future<void> watchProject(
  Directory root,
  Future<void> Function() generate,
) async {
  final project = Directory(root.resolveSymbolicLinksSync());
  final stop = Completer<void>();
  final signal = ProcessSignal.sigint.watch().listen((_) {
    if (!stop.isCompleted) stop.complete();
  });
  try {
    var previous = _sources(project);
    var dirty = false;
    while (!stop.isCompleted) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (stop.isCompleted) break;
      final Map<String, Uint8List> next;
      try {
        next = _sources(project);
      } on FileSystemException catch (e) {
        if (!project.existsSync()) rethrow;
        stderr.writeln('GX watch: $e');
        continue;
      }
      if (next.length != previous.length ||
          next.entries.any((e) {
            final old = previous[e.key];
            return old == null || !_equal(old, e.value);
          })) {
        previous = next;
        dirty = true;
        continue;
      }
      if (!dirty) continue;
      dirty = false;
      // Retain the pre-generation baseline so edits during the await survive.
      try {
        await generate();
      } catch (e, stack) {
        stderr.writeln('GX generation failed: $e\n$stack');
      }
    }
  } finally {
    await signal.cancel();
  }
}
