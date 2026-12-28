import 'dart:convert';

import 'package:analyzer/dart/constant/value.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:build/build.dart';

/// Builds registration adapters and JSON metadata for annotated Dart libraries.
Builder gxBuilder(BuilderOptions options) => _GxBuilder();

class _GxBuilder implements Builder {
  @override
  final buildExtensions = const {
    '.dart': ['.gx.dart', '.gx.json'],
  };

  @override
  Future<void> build(BuildStep step) async {
    final input = step.inputId;
    if (input.path.endsWith('.gx.dart') ||
        !await step.resolver.isLibrary(input))
      return;
    final library = await step.inputLibrary;
    final entries = <_Entry>[];
    final helpers = <String>{};
    for (final element in <Element>[
      ...library.classes,
      ...library.topLevelFunctions,
    ]) {
      for (final annotation in element.metadata.annotations) {
        final value = annotation.computeConstantValue();
        final type = value?.type?.element;
        if (type?.library?.uri.toString() !=
            'package:gx_annotations/gx_annotations.dart')
          continue;
        if (type?.name != 'GxRoute' && type?.name != 'GxAction') continue;
        final entry = _Entry(element, value!, type!.name == 'GxRoute');
        if (!helpers.add(entry.helper))
          throw StateError('Duplicate helper: ${entry.helper}');
        entries.add(entry);
      }
    }
    if (entries.isEmpty) return;
    final file = input.path.split('/').last;
    final suffix = _pascal(file.substring(0, file.length - 5));
    final code =
        '''// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:gx_runtime/gx_runtime.dart';
import ${_literal(Uri.encodeComponent(file))} as source;

void registerGx$suffix(GxRegistry registry, GxServices services) {
${entries.map((e) => e.registration).join('\n')}
}

${entries.map((e) => e.client).join('\n')}
''';
    final json = const JsonEncoder.withIndent(
      '  ',
    ).convert([for (final e in entries) e.metadata]);
    await step.writeAsString(
      input.changeExtension('.gx.dart'),
      '${code.trimRight()}\n',
    );
    await step.writeAsString(input.changeExtension('.gx.json'), '$json\n');
  }
}

String _literal(Object? value) => jsonEncode(value).replaceAll(r'$', r'\$');
String _pascal(String value) => value
    .split(RegExp('[^a-zA-Z0-9]+'))
    .where((s) => s.isNotEmpty)
    .map((s) => s[0].toUpperCase() + s.substring(1))
    .join();

typedef _Param = ({String name, String type, bool required, String? fallback});

_Param _parameter(FormalParameterElement p, String id) {
  final name = p.displayName;
  final t = p.type;
  final base = t.isDartCoreInt
      ? 'int'
      : t.isDartCoreString
      ? 'String'
      : t.isDartCoreBool
      ? 'bool'
      : null;
  if (!p.isNamed || base == null || name.startsWith('_')) {
    throw StateError(
      '$id: unsupported parameter $name ($t); expected named int, String or bool, optionally nullable',
    );
  }
  final nullable = t.nullabilitySuffix == NullabilitySuffix.question;
  String? fallback;
  if (p.hasDefaultValue) {
    final v = p.computeConstantValue();
    final raw = v?.toStringValue() ?? v?.toIntValue() ?? v?.toBoolValue();
    if (raw == null && !(nullable && v?.isNull == true))
      throw StateError('$id: unsupported default for $name');
    fallback = _literal(raw);
  } else if (!nullable && !p.isRequiredNamed) {
    throw StateError('$id: $name requires a default value or required');
  }
  return (
    name: name,
    type: nullable ? '$base?' : base,
    required: p.isRequiredNamed,
    fallback: fallback,
  );
}

class _Entry {
  final bool route;
  final String target;
  final List<_Param> params = [];
  late final String id, helper;
  late final List<String> guards;
  String? path;
  bool external = false;
  bool returnsVoid = false;

  _Entry(Element element, DartObject value, this.route)
    : target = element.displayName {
    String field(String key) => value.getField(key)!.toStringValue()!;
    final module = field('module');
    final name = field('name');
    id = '$module.$name';
    helper = '${route ? 'open' : 'invoke'}${_pascal(module)}${_pascal(name)}';
    guards = [
      for (final g in value.getField('guards')!.toListValue()!)
        g.toStringValue()!,
    ];
    if (element.isPrivate || _pascal(module).isEmpty || _pascal(name).isEmpty)
      throw StateError('$id: invalid name or private target $target');
    final ExecutableElement callable;
    if (route && element is ClassElement) {
      final ctor = element.unnamedConstructor;
      if (ctor == null || (element.isAbstract && !ctor.isFactory))
        throw StateError('$id: expected callable unnamed constructor');
      callable = ctor;
      path = field('path');
      external = value.getField('external')!.toBoolValue()!;
    } else if (!route && element is TopLevelFunctionElement) {
      callable = element;
      returnsVoid = element.returnType is VoidType;
    } else {
      throw StateError(
        '$id: GxRoute requires a class and GxAction a top-level function',
      );
    }
    for (final p in callable.formalParameters) {
      if (route && p.displayName == 'key' && p.isOptionalNamed) continue;
      if (route && p.displayName == 'key')
        throw StateError('$id: key must be optional and named');
      params.add(_parameter(p, id));
    }
    for (final segment in path?.split('/') ?? <String>[]) {
      if (segment.startsWith(':') &&
          !params.any(
            (p) => p.name == segment.substring(1) && !p.type.endsWith('?'),
          )) {
        throw StateError('$id: $segment needs a non-nullable parameter');
      }
    }
  }

  Map<String, String> get types => {for (final p in params) p.name: p.type};
  Map<String, Object?> get metadata => {
    'id': id,
    'target': target,
    'kind': route ? 'route' : 'action',
    if (route) ...{'path': path, 'external': external},
    'guards': guards,
    'params': types,
    'required': [
      for (final p in params)
        if (p.required) p.name,
    ],
  };

  String argument(_Param p) {
    final key = _literal(p.name);
    final cast = 'args[$key] as ${p.type}';
    if (p.fallback != null)
      return 'args.containsKey($key) ? $cast : ${p.fallback}';
    return cast;
  }

  String get registration {
    final call =
        'source.$target(${params.map((p) => '${p.name}: ${argument(p)}').join(', ')})';
    final handler = returnsVoid ? '{ $call; return null; }' : '=> $call';
    return '''  registry.${route ? 'addRoute' : 'addAction'}(
    id: ${_literal(id)},${route ? '\n    path: ${_literal(path)}, external: $external,' : ''}
    guards: <String>${_literal(guards)},
    params: <String, String>${_literal(types)},
    handler: (Map<String, dynamic> args) $handler,
  );''';
  }

  String get client {
    var registry = 'registry';
    while (params.any((p) => p.name == registry)) {
      registry = '_$registry';
    }
    final named = params
        .map(
          (p) =>
              '${p.required ? 'required ' : ''}${p.type} ${p.name}${p.fallback == null ? '' : ' = ${p.fallback}'}',
        )
        .join(', ');
    final args = params.map((p) => '${_literal(p.name)}: ${p.name}').join(', ');
    return '''Future<Object?> $helper(GxRegistry $registry${named.isEmpty ? '' : ', {$named}'}) =>
    $registry.${route ? 'open' : 'invoke'}(${_literal(id)}, args: <String, dynamic>{$args});
''';
  }
}
