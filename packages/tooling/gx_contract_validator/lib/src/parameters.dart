part of '../gx_contract_validator.dart';

void _parameters(String id, Map<String, dynamic> row, Set<String> segments) {
  Never invalid(String field) => throw StateError('$id: invalid $field');
  Map field(String name) {
    final value = row[name] ?? const {};
    return value is Map ? value : invalid(name);
  }

  final params = field('params');
  final enums = field('enums');
  final defaults = field('defaults');
  final separators = field('separators');
  final required = _names(row['required']);
  if (required.toSet().length != required.length ||
      !params.keys.toSet().containsAll([
        ...required,
        ...enums.keys,
        ...defaults.keys,
        ...separators.keys,
      ]))
    invalid('parameter metadata');
  if (row.containsKey('pathParams')) {
    final names = _names(row['pathParams']);
    if (row['pathParams'] == null ||
        names.length != segments.length ||
        !names.toSet().containsAll(segments))
      invalid('pathParams');
  }
  for (final name in segments) {
    final type = params[name];
    if (type is! String || type.endsWith('?'))
      throw StateError('$id: :$name needs a non-nullable parameter');
  }
  for (final name in params.keys) {
    final type = params[name];
    if (name is! String || name.isEmpty || type is! String)
      invalid('parameter $name');
    final nullable = type.endsWith('?');
    final base = nullable ? type.substring(0, type.length - 1) : type;
    final values = _names(enums[name]);
    const known = {'String', 'int', 'bool', 'double', 'num', 'List<String>'};
    if (known.contains(base)
        ? enums.containsKey(name)
        : !RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(base) ||
              values.isEmpty ||
              values.toSet().length != values.length)
      invalid('type $type for $name');
    if (segments.contains(name) &&
        (base == 'List<String>' ||
            defaults.containsKey(name) ||
            row.containsKey('required') && !required.contains(name)))
      invalid('path parameter $name');
    if (required.contains(name) && defaults.containsKey(name))
      invalid('required default $name');
    if (base == 'List<String>' || separators.containsKey(name)) {
      final sep = separators[name];
      if (base != 'List<String>' ||
          sep is! String ||
          sep.runes.length != 1 ||
          sep.trim().isEmpty)
        invalid('separator for $name');
    }
    if (defaults.containsKey(name)) {
      final v = defaults[name];
      final valid = v == null
          ? nullable
          : switch (base) {
              'String' => v is String,
              'int' => v is int,
              'bool' => v is bool,
              'double' || 'num' => v is num && v.isFinite,
              'List<String>' => v is List && v.every((e) => e is String),
              _ => values.contains(v),
            };
      if (!valid) invalid('default for $name');
    }
  }
}
