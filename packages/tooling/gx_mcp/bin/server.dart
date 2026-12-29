import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:gx_mcp_protocol/gx_mcp_protocol.dart';
import 'package:gx_cli/gx_cli.dart';

void main(List<String> args) {
  if (args.isEmpty ||
      args.skip(1).any((s) => !['--write', '--build'].contains(s))) {
    stderr.writeln('gx-mcp PROJECT [--write] [--build]');
    exitCode = 64;
    return;
  }
  final root = Directory(Directory(args.first).resolveSymbolicLinksSync());
  final backend = GxBackend(
    root,
    args.contains('--write'),
    args.contains('--build'),
  );
  serveMcp(
    input: stdin,
    output: stdout,
    name: 'auto-module',
    version: '0.2.0',
    tools: backend.tools,
  );
}

class GxBackend {
  final Directory root;
  final tools = <McpTool>[];
  GxBackend(this.root, bool write, bool build) {
    expose(
      'gx_modules',
      'List GX modules, targets, dependencies and guards.',
      [],
      [],
      (_) => ['list'],
    );
    expose(
      'gx_doctor',
      'Check existing GX outputs and module graph without building.',
      [],
      [],
      (_) => ['doctor', '--check'],
    );
    expose(
      'gx_routes',
      'Read generated route and action metadata for each app.',
      [],
      [],
      (_) => [],
    );
    expose(
      'gx_migration_plan',
      'Preview adopting this Flutter app without writes or builders.',
      [],
      [],
      (_) => ['migrate', '--dry-run'],
    );
    expose(
      'gx_conversion_plan',
      'Preview legacy route conversion for an adopted project.',
      [],
      [],
      (_) => ['convert', '--dry-run'],
    );
    if (write) {
      expose(
        'gx_add_api',
        'Create an annotated Retrofit interface. name is module.resource.',
        ['name'],
        ['path'],
        (a) => ['add', 'api', a['name']!],
      );
      expose(
        'gx_add_interceptor',
        'Create an ordered Dio interceptor in a module.',
        ['name'],
        ['order'],
        (a) => ['add', 'interceptor', a['name']!],
      );
      expose(
        'gx_add_object_guard',
        'Create a deny-by-default typed guard.',
        ['name', 'module'],
        ['depends-on'],
        (a) => ['add', 'guard', a['name']!, '--object'],
      );
      expose(
        'gx_add_module',
        'Create a module. targets is mobile or desktop; omit for all.',
        ['name'],
        ['targets', 'requires', 'provides', 'guard'],
        (a) => ['add', 'module', a['name']!],
      );
      expose(
        'gx_add_page',
        'Create an internal page in its own folder. Pass flat as string true to place it directly in pages/.',
        ['name'],
        ['path', 'param', 'query', 'guard', 'guard-type', 'tab', 'flat'],
        (a) => ['add', 'page', a['name']!],
      );
      expose(
        'gx_add_login',
        'Create a parameterless login page for the guarded return flow.',
        ['name'],
        [],
        (a) => ['add', 'page', a['name']!, '--login'],
      );
      expose(
        'gx_add_action',
        'Create an annotated internal module action.',
        ['name'],
        ['param', 'guard', 'guard-type'],
        (a) => ['add', 'action', a['name']!],
      );
      expose(
        'gx_add_guard',
        'Create a deny-by-default guard.',
        ['name', 'module'],
        ['depends-on'],
        (a) => ['add', 'guard', a['name']!],
      );
    }
    if (build)
      expose(
        'gx_generate',
        'Execute trusted project builders and update generated files.',
        [],
        [],
        (_) => ['generate'],
      );
  }
  void expose(
    String name,
    String description,
    List<String> requiredKeys,
    List<String> optional,
    List<String> Function(Map<String, String>) command,
  ) {
    final keys = [...requiredKeys, ...optional];
    tools.add(
      McpTool(
        name: name,
        description: description,
        requiredKeys: requiredKeys,
        optionalKeys: optional,
        invoke: (a) async {
          if (a.values.any((v) => v.startsWith('-') || v.length > 256)) {
            throw FormatException('Invalid arguments');
          }
          final args = command(a);
          for (final k in keys) {
            if (k == 'flat' && a.containsKey(k)) {
              final flat = bool.tryParse(a[k]!);
              if (flat == null)
                throw FormatException('flat must be true or false');
              if (flat) args.add('--flat');
            } else if (k != 'name' && a.containsKey(k)) {
              args.add('--$k=${a[k]}');
            }
          }
          // Reject linked project trees. No client-selected paths or raw shell commands.
          checkTree(root);
          if (args.isEmpty) {
            final project = Project(root);
            return jsonEncode({
              for (final app in project.apps)
                app: jsonDecode(
                  File('${project.appDir(app)}/gx_manifest.json')
                      .readAsStringSync(),
                ),
            });
          }
          final out = StringBuffer();
          await runZoned(
            () => runGx(args, root),
            zoneSpecification: ZoneSpecification(
              print: (_, __, ___, s) => out.writeln(s),
            ),
          );
          return out.toString();
        },
      ),
    );
  }

  void checkTree(Directory dir) {
    for (final f in dir.listSync(followLinks: false)) {
      final name = f.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (f is Link) throw StateError('Linked path not allowed: ${f.path}');
      if (f is Directory &&
          ![
            '.git',
            '.dart_tool',
            'build',
            'ephemeral',
            'Pods',
            '.symlinks',
          ].contains(name))
        checkTree(f);
    }
  }
}
