library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';
import 'package:gx_database_tools/gx_database_tools.dart';
part 'src/project.dart';
part 'src/scaffold.dart';
part 'src/assembly.dart';
part 'src/core.dart';
part 'src/adopt.dart';

const usage = '''GX — Flutter application framework
  gx create <name> [--layout single|workspace] [--apps mobile,desktop]
  gx init --adopt [--dry-run] [--offline]  (alias: gx migrate)
  gx add module <id> [--targets mobile] [--requires session] [--provides session] [--guard auth] [--base /users]
  gx add page <module.name> [--path /users/:id] [--param id:int] [--query 'q:String?'] [--guard auth] [--external]
  gx add action <module.name> [--param id:int] [--guard auth]
  gx add guard <id> --module <id> [--depends-on auth]
  gx add database | gx db add table|dao <name> --module <id>
  gx db diff | gx db migrate create <name> | gx db verify
  gx generate [--offline] | gx doctor [--check] | gx list
Run gx generate after editing or adding features. GX_OFFLINE=1 enables cached dependencies.''';

Future<void> runGx(List<String> argv, Directory root) async {
  if (argv.isEmpty || ['help', '-h', '--help'].contains(argv.first)) {
    print(usage);
    return;
  }
  final parser = ArgParser()
    ..addOption(
      'layout',
      defaultsTo: 'workspace',
      allowed: ['workspace', 'single'],
    )
    ..addOption('base')
    ..addOption('module')
    ..addOption('path')
    ..addFlag('external', negatable: false)
    ..addFlag('adopt', negatable: false)
    ..addFlag('dry-run', negatable: false)
    ..addFlag('check', negatable: false)
    ..addFlag('offline', negatable: false);
  for (final opt in [
    'apps',
    'targets',
    'requires',
    'provides',
    'param',
    'query',
    'guard',
    'depends-on',
  ]) {
    parser.addMultiOption(opt);
  }
  if (argv.first == 'db') {
    Project(root);
    await runDatabase(root, argv.skip(1).toList());
    return;
  }
  final opts = parser.parse(argv);
  final offline =
      opts.flag('offline') || Platform.environment['GX_OFFLINE'] == '1';
  switch (opts.rest) {
    case ['init'] when opts.flag('adopt'):
    case ['migrate']:
      await adopt(root, opts.flag('dry-run'), offline);
    case ['create', final name]:
      await create(root, identifier(name), opts);
    case ['add', 'database']:
      final project = Project(root);
      await runDatabase(root, ['init']);
      final name =
          readMap(p.join(root.path, 'database/pubspec.yaml'))['name'] as String;
      for (final app in project.apps) {
        dependency(project.appDir(app), name, p.join(root.path, 'database'));
      }
    case ['add', final kind, final name]:
      await scaffold(Project(root), kind, name, opts);
    case ['generate']:
      await assemble(Project(root), offline: offline, check: false);
    case ['doctor']:
      await assemble(Project(root), offline: offline, check: true);
    case ['list']:
      print(const JsonEncoder.withIndent('  ').convert(Project(root).modules));
    default:
      throw FormatException(usage);
  }
}
