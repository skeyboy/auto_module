import 'dart:convert';

import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/nullability_suffix.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:build/build.dart';

Builder gxNetworkBuilder(BuilderOptions options) => _NetworkBuilder();

class _NetworkBuilder implements Builder {
  @override
  final buildExtensions = const {
    '.dart': ['.gxnet.dart', '.gxnet.json'],
  };

  static final _network = RegExp(
    r'^lib/(?:(?:gx_)?modules/(?:[^/]+/)+)?network/',
  );
  static final _generated = RegExp(
    r'\.(?:g|gx|gxnet|freezed|config|gr|mocks|gen)\.dart$',
  );

  @override
  Future<void> build(BuildStep step) async {
    final input = step.inputId;
    if (!_network.hasMatch(input.path) ||
        _generated.hasMatch(input.path) ||
        !await step.resolver.isLibrary(input))
      return;
    final library = await step.inputLibrary;
    final rows = <Map<String, Object>>[];
    final imports = <String, String>{};
    final functions = StringBuffer();
    final names = <String>{};
    for (final cls in library.classes) {
      final name = cls.displayName;
      Never fail(String message) =>
          throw StateError('${input.path}: $name: $message');
      for (final annotation in cls.metadata.annotations) {
        final value = annotation.computeConstantValue();
        final target = annotation.element;
        final type =
            value?.type?.element ??
            (target is ConstructorElement ? target.enclosingElement : null);
        final api = _matches(type, 'retrofit', 'RestApi');
        if (!api && !_matches(type, 'gx_network', 'GxInterceptor')) continue;
        if (value == null) fail('Invalid constant annotation @${type?.name}');
        if (!names.add(name)) fail('Duplicate network declaration');
        if (cls.isPrivate || cls.typeParameters.isNotEmpty) {
          fail('Expected a public non-generic class');
        }
        final ctor = cls.unnamedConstructor;
        if (api) {
          if (!cls.isAbstract ||
              ctor == null ||
              !ctor.isFactory ||
              !_acceptsDio(ctor)) {
            fail(
              '@RestApi requires an abstract class with factory $name(Dio dio, {String? baseUrl})',
            );
          }
          rows.add({'kind': 'api', 'name': name});
          functions.writeln('''
void register$name(GetIt locator) {
  if (locator.isRegistered<source.$name>()) return;
  locator.registerLazySingleton<source.$name>(() => source.$name(locator<Dio>()));
}
''');
        } else {
          final order = value.getField('order')?.toIntValue();
          if (order == null)
            fail('@GxInterceptor requires a constant int order');
          if (cls.isAbstract ||
              !cls.allSupertypes.any(
                (t) => _matches(t.element, 'dio', 'Interceptor'),
              )) {
            fail('@GxInterceptor requires a concrete Dio Interceptor');
          }
          if (ctor == null) fail('Expected an unnamed constructor');
          final args = <String>[];
          for (final p in ctor.formalParameters.where((p) => p.isRequired)) {
            Never invalid() => fail(
              'Unsupported dependency ${p.displayName}: ${p.type}; expected a public, non-nullable interface type',
            );
            if (p.isNamed && p.isPrivate) invalid();
            final dependency = _dependency(p.type, library, imports, invalid);
            final label = p.isNamed ? '${p.displayName}: ' : '';
            args.add('${label}locator<$dependency>()');
          }
          rows.add({'kind': 'interceptor', 'name': name, 'order': order});
          functions.writeln('''
Interceptor create$name(GetIt locator) {
  if (locator.isRegistered<source.$name>()) return locator<source.$name>();
  return source.$name(${args.join(', ')});
}
''');
        }
      }
    }
    if (rows.isEmpty) return;
    final file = Uri.encodeComponent(input.path.split('/').last);
    final code =
        '''// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import ${_quote(file)} as source;
${imports.entries.map((e) => 'import ${_quote(e.key)} as ${e.value};\n').join()}
$functions''';
    await step.writeAsString(
      input.changeExtension('.gxnet.dart'),
      '${code.trimRight()}\n',
    );
    await step.writeAsString(
      input.changeExtension('.gxnet.json'),
      '${jsonEncode(rows)}\n',
    );
  }
}

String _quote(String value) => jsonEncode(value).replaceAll(r'$', r'\$');

bool _matches(Element? element, String package, String name) =>
    element?.name == name &&
    element?.library?.uri.toString().startsWith('package:$package/') == true;

bool _acceptsDio(ConstructorElement ctor) {
  final params = ctor.formalParameters;
  return params.isNotEmpty &&
      params.first.isRequiredPositional &&
      _matches(params.first.type.element, 'dio', 'Dio') &&
      params.skip(1).every((p) => !p.isRequired);
}

String _dependency(
  DartType type,
  LibraryElement owner,
  Map<String, String> imports,
  Never Function() invalid,
) {
  if (type is! InterfaceType ||
      type.element.isPrivate ||
      type.nullabilitySuffix != NullabilitySuffix.none)
    invalid();
  final library = type.element.library;
  final uri = library.uri;
  if (uri.scheme != 'package' && uri.scheme != 'dart') invalid();
  final prefix = library == owner
      ? 'source'
      : imports.putIfAbsent(uri.toString(), () => 'dep${imports.length}');
  final args = type.typeArguments
      .map((t) => _dependency(t, owner, imports, invalid))
      .join(', ');
  return '$prefix.${type.element.displayName}${args.isEmpty ? '' : '<$args>'}';
}
