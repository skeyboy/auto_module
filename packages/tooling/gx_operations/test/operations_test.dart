import 'dart:convert';
import 'dart:io';
import 'package:gx_operations/gx_operations.dart';
import 'package:test/test.dart';

void main() {
  late Directory root;
  File file(String path) => File('${root.path}/$path');
  void write(String path, String text) {
    file(path).parent.createSync(recursive: true);
    file(path).writeAsStringSync(text);
  }

  setUp(() {
    root = Directory.systemTemp.createTempSync('gx_ops_');
    write('gx.yaml', 'before');
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('success keeps changes', () async {
    await transaction(root, () async {
      file('gx.yaml').deleteSync();
      write('lib/main.dart', 'new');
    });
    expect(file('gx.yaml').existsSync(), isFalse);
    expect(file('lib/main.dart').readAsStringSync(), 'new');
  });

  test(
    'rollback restores binary, generated files, directories and original error',
    () async {
      write('lib/a.gx.dart', 'old');
      file('blob').writeAsBytesSync([0, 255]);
      write('keep', 'user');
      file('keep').setLastModifiedSync(DateTime(2020));
      final modified = file('keep').lastModifiedSync();
      final error = StateError('boom');
      await expectLater(
        transaction(root, () async {
          await file('gx.yaml').writeAsString('after');
          file('blob').deleteSync();
          write('blob/child', 'new');
          file('lib/a.gx.dart').parent.deleteSync(recursive: true);
          write('lib', 'replacement');
          write('new/folder/file', 'added');
          for (final cache in ['.git', 'build', '.dart_tool']) {
            write('app/$cache/x', 'untouched');
          }
          throw error;
        }),
        throwsA(same(error)),
      );
      expect(file('gx.yaml').readAsStringSync(), 'before');
      expect(file('lib/a.gx.dart').readAsStringSync(), 'old');
      expect(file('blob').readAsBytesSync(), [0, 255]);
      expect(file('keep').lastModifiedSync(), modified);
      expect(file('new/folder').parent.existsSync(), isFalse);
      for (final cache in ['.git', 'build', '.dart_tool']) {
        expect(file('app/$cache/x').readAsStringSync(), 'untouched');
      }
    },
  );

  test('link replacement never redirects restoration', () async {
    write('lib/a.dart', 'original');
    write('.git/a.dart', 'private');
    final dir = file('lib/a.dart').parent;
    await expectLater(
      transaction(root, () async {
        dir.deleteSync(recursive: true);
        Link(dir.path).createSync(file('.git/a.dart').parent.path);
        throw StateError('failure');
      }),
      throwsStateError,
    );
    expect(file('lib/a.dart').readAsStringSync(), 'original');
    expect(file('.git/a.dart').readAsStringSync(), 'private');
  }, skip: Platform.isWindows);

  test(
    'watch debounces, queues during failure, ignores outputs, drains on SIGINT',
    () async {
      final child = await Process.start(Platform.resolvedExecutable, [
        'test/watch_child.dart',
        root.path,
      ]);
      addTearDown(() {
        child.kill();
      });
      final errors = child.stderr.transform(utf8.decoder).join();
      final lines = child.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      final seen = <String>[];
      await for (final line in lines.timeout(const Duration(seconds: 8))) {
        seen.add(line);
        switch (line) {
          case 'ready':
            for (final name in [
              'a.g.dart',
              'a.gx.json',
              'api.gxnet.json',
              'api.gxnet.dart',
              'gx_routes.gr.dart',
              'gx_manifest.json',
              '.git/x.dart',
              'build/a.dart',
              '.dart_tool/input.yaml',
            ]) {
              write(name, 'ignored');
            }
            await Future<void>.delayed(const Duration(milliseconds: 700));
            write('lib/source.dart', 'a');
            write('lib/source.dart', 'b');
          case 'start 1':
            file('lib/source.dart').deleteSync();
          case 'end 2':
            await Future<void>.delayed(const Duration(milliseconds: 700));
            write('gx.yaml', 'changed');
          case 'start 3':
            expect(child.kill(ProcessSignal.sigint), isTrue);
        }
      }
      expect(await child.exitCode, 0);
      expect(await errors, contains('expected failure'));
      expect(seen, [
        'ready',
        'start 1',
        'end 1',
        'start 2',
        'end 2',
        'start 3',
        'end 3',
        'stopped',
      ]);
    },
    skip: Platform.isWindows,
  );
}
