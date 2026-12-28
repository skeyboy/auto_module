import 'dart:io';
import 'package:gx_operations/gx_operations.dart';

Future<void> main() async {
  final dir = await Directory.systemTemp.createTemp('gx-example-');
  try {
    final file = File('${dir.path}/note.txt')..writeAsStringSync('before');
    try {
      await transaction(dir, () async {
        file.writeAsStringSync('partial');
        throw StateError('Generation failed');
      });
    } on StateError {
      print(file.readAsStringSync()); // before
    }
  } finally {
    await dir.delete(recursive: true);
  }
}
