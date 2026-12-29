part of '../gx_cli.dart';

/// Scaffold plain Retrofit declarations. The official generator owns `.g.dart`;
/// GX only owns the per-library registration adapter and host assembly.
Future<void> _networkFeature(
  Project pr,
  String kind,
  String name,
  ArgResults opts,
) async {
  final parts = name.split('.');
  if (parts.length != 2) throw FormatException('Expected module.name');
  final module = identifier(parts.first), member = identifier(parts.last);
  if (!pr.modules.any((m) => m['id'] == module))
    throw StateError('Unknown module $module');
  final api = kind == 'api';
  final file = '${module}_${member}_$kind';
  final type =
      '${pascal(module)}${pascal(member)}${api ? 'Api' : 'Interceptor'}';
  final order = int.tryParse(opts.option('order') ?? '0');
  if (order == null) throw FormatException('Invalid --order');
  final path = routePath(opts.option('path') ?? '/$member');
  if (path.contains(':') || path.contains('{'))
    throw FormatException('Provide a static collection path, e.g. /orders');
  final dir = p.join(pr.source(module), 'network');
  final target = p.join(dir, '$file.dart');
  fresh(
    target,
    api
        ? '''import 'package:dio/dio.dart' hide Headers;
import 'package:retrofit/retrofit.dart';

part '$file.g.dart';

// Replace this model with the response contract of your server.
class ${type}Response {
  const ${type}Response(this.id);
  final int id;
  factory ${type}Response.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if(id is! int) throw const FormatException('Expected integer id');
    return ${type}Response(id);
  }
}

@RestApi()
abstract class $type {
  factory $type(Dio dio, {String? baseUrl}) = _$type;

  @GET('${path == '/' ? '' : path}/{id}')
  Future<${type}Response> getById(@Path('id') int id, {@Query('source') String? source});
}
'''
        : '''import 'package:gx_network/gx_network.dart';

@GxInterceptor(order: $order)
class $type extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    // Add application-specific metadata here. Never log authorization headers.
    handler.next(options);
  }
}
''',
  );
  await addPlugin(pr, 'network');
  await process(pr.root.path, 'dart', ['format', target]);
  print('Added $kind $name. Run gx generate.');
}

bool _generatedDart(String path) => const [
  '.gx.dart',
  '.gxnet.dart',
  '.g.dart',
  '.gr.dart',
  '.module.dart',
  '.config.dart',
  '.freezed.dart',
].any(path.endsWith);

Future<void> _prepareNetwork(Project pr, bool check) async {
  final enabled = _plugins(pr).contains('network');
  final source = await PackageSource.resolve(pr);
  final dirs = <String>{if (enabled && pr.single) pr.root.path};
  for (final m in pr.modules) {
    final id = m['id'] as String;
    if (!files(
      p.join(pr.source(id), 'network'),
      '.dart',
    ).any((f) => !_generatedDart(f.path)))
      continue;
    if (!enabled) throw StateError('$id/network requires gx add network');
    dirs.add(pr.single ? pr.root.path : pr.moduleDir(id));
  }
  for (final dir in dirs) {
    source.ensure(dir, 'gx_network', check: check);
    final file = p.join(dir, 'pubspec.yaml');
    final pub = readMap(file);
    for (final (section, key, version) in const [
      ('dependencies', 'dio', '^5.9.2'),
      ('dependencies', 'retrofit', '^4.10.0'),
      ('dev_dependencies', 'retrofit_generator', '^10.3.4'),
    ]) {
      if (pub[section]?[key] != null) continue;
      if (check) throw StateError('Missing $key in $file; run gx generate');
      update(file, [section, key], version);
    }
  }
}

typedef _Binding = ({String path, String kind, String name, int order});
List<_Binding> _networkBindings(String src) {
  final out = <_Binding>[];
  for (final file in files(p.join(src, 'network'), '.dart')) {
    if (_generatedDart(file.path)) continue;
    final base = p.withoutExtension(file.path);
    final meta = File('$base.gxnet.json');
    if (!meta.existsSync()) {
      if (RegExp(
        r'@(?:\w+\.)?(RestApi|GxInterceptor)\b',
      ).hasMatch(file.readAsStringSync()))
        throw StateError(
          'Missing network metadata for ${file.path}; run gx generate',
        );
      continue;
    }
    final adapter = File('$base.gxnet.dart');
    if (!adapter.existsSync()) throw StateError('Missing ${adapter.path}');
    for (final row in jsonDecode(meta.readAsStringSync()) as List) {
      final String kind = row['kind'], name = row['name'];
      if (!['api', 'interceptor'].contains(kind) ||
          !RegExp(r'^[A-Za-z][A-Za-z0-9_]*$').hasMatch(name))
        throw FormatException('Invalid binding in ${meta.path}');
      if (kind == 'api' && !File('$base.g.dart').existsSync())
        throw StateError('Missing Retrofit output: $base.g.dart');
      out.add((
        path: p.relative(adapter.path, from: src).replaceAll('\\', '/'),
        kind: kind,
        name: name,
        order: (row['order'] ?? 0) as int,
      ));
    }
  }
  return out;
}

({String imports, String before, String after}) _wireNetwork(
  Project pr,
  List<Map<String, dynamic>> modules,
) {
  final imports = StringBuffer(), before = StringBuffer();
  final handlers = <({String key, int order, String call})>[];
  final seen = <String>{};
  final aliases = <String, String>{};
  for (final module in modules) {
    final String id = module['id'];
    for (final binding in _networkBindings(pr.source(id))) {
      final name = binding.name;
      if (!seen.add('$id.$name'))
        throw StateError('Duplicate network binding $id.$name');
      final path = '${modulePrefix(pr, id)}/${binding.path}';
      final alias = aliases.putIfAbsent(path, () {
        final a = 'net${aliases.length}';
        imports.writeln("import '$path' as $a;");
        return a;
      });
      if (binding.kind == 'api') {
        before.writeln('  $alias.register$name(locator);');
      } else {
        handlers.add((
          key: '$id.$name',
          order: binding.order,
          call: '$alias.create$name(locator)',
        ));
      }
    }
  }
  handlers.sort(
    (a, b) => a.order == b.order
        ? a.key.compareTo(b.key)
        : a.order.compareTo(b.order),
  );
  final after = handlers.isEmpty
      ? ''
      : '''  final detach = gx_network.installGxInterceptors(locator<gx_network.Dio>(), [
${handlers.map((h) => '    ${h.call},').join('\n')}
  ]);
  locator.registerSingleton<void Function()>(detach,instanceName:'gx.network.detach',dispose:(remove)=>remove());''';
  return (imports: imports.toString(), before: before.toString(), after: after);
}
