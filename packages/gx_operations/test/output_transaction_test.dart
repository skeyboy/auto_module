import 'dart:io';
import 'package:gx_operations/gx_operations.dart';
import 'package:test/test.dart';

void main() {
  test(
    'watch failure restores generated outputs, not edits to source',
    () async {
      final dir = Directory.systemTemp.createTempSync('watch_tx_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final input = File('${dir.path}/page.dart')..writeAsStringSync('before');
      final output = File('${dir.path}/page.gx.dart')
        ..writeAsStringSync('generated');
      final extra = File('${dir.path}/gx_navigators.dart');
      await expectLater(
        transaction(dir, () async {
          input.writeAsStringSync('edited');
          output.deleteSync();
          extra.writeAsStringSync('partial');
          throw StateError('failed');
        }, outputsOnly: true),
        throwsStateError,
      );
      expect(input.readAsStringSync(), 'edited');
      expect(output.readAsStringSync(), 'generated');
      expect(extra.existsSync(), isFalse);
    },
  );
}
