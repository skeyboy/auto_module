import 'dart:io';
import 'package:gx_operations/gx_operations.dart';

Future<void> main(List<String> args) async {
  var n = 0;
  final done = watchProject(Directory(args.single), () async {
    final i = ++n;
    print('start $i');
    File('${args.single}/gx_app.dart').writeAsStringSync('$i');
    await Future<void>.delayed(const Duration(milliseconds: 700));
    print('end $i');
    if (i == 1) throw StateError('expected failure');
  });
  print('ready');
  await done;
  print('stopped');
}
