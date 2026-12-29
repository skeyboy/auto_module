library;

import 'dart:convert';

import 'package:gx_contract_validator/gx_contract_validator.dart' as contracts;

import 'dart:io';
import 'dart:isolate';

import 'package:args/args.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';
import 'package:yaml_edit/yaml_edit.dart';
import 'package:gx_database_tools/gx_database_tools.dart';
import 'package:gx_legacy/gx_legacy.dart';
import 'package:gx_operations/gx_operations.dart';
part 'src/plugins.dart';
part 'src/network.dart';
part 'src/project.dart';
part 'src/package_source.dart';
part 'src/scaffold.dart';
part 'src/assembly.dart';
part 'src/core.dart';
part 'src/contracts.dart';
part 'src/adopt.dart';

/// Command syntax displayed by the command-line help screen.
const usage = '''GX — Flutter application framework
  gx create <name> [--layout single|workspace] [--apps mobile,desktop]
  gx init --adopt [--dry-run] [--offline]  (alias: gx migrate)
  gx add module <id> [--targets mobile] [--requires session] [--provides session] [--guard auth] [--base /users]
  gx add page <module.name> [--flat] [--path /users/:id] [--param id:int] [--query 'q:String?'] [--query page:int=1] [--separator 'tags=|'] [--guard auth] [--external] [--tab Label | --login]
    Default: pages/<name>/<module>_<name>.dart; --flat: pages/<module>_<name>.dart
  gx add action <module.name> [--param id:int] [--guard auth]
  gx add api <module.name> [--path /items]
  gx add interceptor <module.name> [--order 0]
  gx add guard <id> --module <id> [--depends-on auth] [--object]
  gx add page|action <module.name> --guard-type <id> [--guard signed_in]
  gx add database | gx db add table|dao <name> --module <id>
  gx db add column <table> <name:type> | gx db map column <table> <old> --to <new:type>
  gx db diff | gx db migrate create <name> | gx db verify
  gx convert [--dry-run] | gx add network|l10n|state
  gx watch [--offline] | gx generate [--watch] [--offline] | gx doctor [--check] | gx list
Run gx generate after editing or adding features. GX_OFFLINE=1 enables cached dependencies.''';

/// Runs one GX command relative to the supplied directory and propagates errors.
Future<void> runGx(List<String> argv, Directory root) async {
  if (argv.isEmpty || ['help', '-h', '--help'].contains(argv.first)) {
    print(usage);
    return;
  }
  if (argv.first == '--version') {
    print(gxVersion);
    return;
  }
  if (argv.first == 'create') {
    if (argv.length < 2) throw FormatException(usage);
    final path = p.join(root.path, identifier(argv[1]));
    if (FileSystemEntity.typeSync(path, followLinks: false) !=
        FileSystemEntityType.notFound)
      throw StateError('Destination exists: $path');
    final dir = Directory(path)..createSync();
    try {
      await _execute(argv, root);
    } catch (_) {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
      rethrow;
    }
    return;
  }
  if (argv.first == 'watch' ||
      argv.first == 'generate' && argv.contains('--watch')) {
    if (argv.skip(1).any((arg) => !['--offline', '--watch'].contains(arg)))
      throw FormatException(usage);
    Future<void> generate() => transaction(
      root,
      () => _execute([
        'generate',
        if (argv.contains('--offline')) '--offline',
      ], root),
      outputsOnly: true,
    );
    await generate();
    print('Watching ${root.path} (Ctrl+C to stop)');
    await watchProject(root, generate);
    return;
  }
  if (argv.contains('--dry-run') &&
      !['convert', 'migrate', 'init'].contains(argv.first))
    throw FormatException('Unsupported --dry-run');
  if (['doctor', 'list'].contains(argv.first) || argv.contains('--dry-run'))
    return _execute(argv, root);
  if (!File(p.join(root.path, 'pubspec.yaml')).existsSync() &&
      !File(p.join(root.path, 'gx.yaml')).existsSync())
    throw StateError('Not a Flutter project');
  await transaction(root, () => _execute(argv, root));
}

Future<void> _execute(List<String> argv, Directory root) async {
  final parser = ArgParser()
    ..addOption(
      'layout',
      defaultsTo: 'workspace',
      allowed: ['workspace', 'single'],
    )
    ..addFlag('flat', negatable: false)
    ..addFlag('object', negatable: false)
    ..addOption('order')
    ..addOption('tab')
    ..addFlag('login', negatable: false)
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
    'separator',
    'guard',
    'guard-type',
    'depends-on',
  ]) {
    parser.addMultiOption(opt, splitCommas: opt != 'separator');
  }
  if (argv.first == 'db') {
    Project(root);
    await runDatabase(root, argv.skip(1).toList());
    return;
  }
  final opts = parser.parse(argv);
  if (opts.flag('flat') &&
      !(opts.rest.length == 3 &&
          opts.rest[0] == 'add' &&
          opts.rest[1] == 'page')) {
    throw FormatException('--flat is only supported by gx add page');
  }
  final offline =
      opts.flag('offline') || Platform.environment['GX_OFFLINE'] == '1';
  switch (opts.rest) {
    case ['init'] when opts.flag('adopt'):
    case ['migrate']:
      await adopt(root, opts.flag('dry-run'), offline);
    case ['create', final name]:
      await create(root, identifier(name), opts);
    case ['convert']:
      await convertLegacy(root, dryRun: opts.flag('dry-run'));
    case ['add', final plugin] when _pluginNames.contains(plugin):
      await addPlugin(Project(root), plugin);
    case ['add', 'database']:
      final project = Project(root);
      await runDatabase(root, ['init']);
      final name =
          readMap(p.join(root.path, 'database/pubspec.yaml'))['name'] as String;
      for (final app in project.apps) {
        dependency(project.appDir(app), name, p.join(root.path, 'database'));
      }
    case ['add', final kind, final name]
        when kind == 'api' || kind == 'interceptor':
      await _networkFeature(Project(root), kind, name, opts);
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
