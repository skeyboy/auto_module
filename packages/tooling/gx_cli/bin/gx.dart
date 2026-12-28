import 'dart:io';
import 'package:gx_cli/gx_cli.dart';

Future<void> main(List<String> args) async {
  try {
    await runGx(args, Directory.current);
  } catch (e, stack) {
    stderr.writeln('gx: $e');
    if (Platform.environment['GX_DEBUG'] == '1') stderr.writeln(stack);
    exitCode = 1;
  }
}
