part of '../gx_runtime.dart';

/// Optional type information supplied by gx_builder. Legacy registrations may
/// omit it. Defaults are applied on omission only, never to malformed values.
class GxParameters {
  const GxParameters({
    this.defaults = const {},
    this.enums = const {},
    this.separators = const {},
    this.requiredKeys = const {},
  });
  final Map<String, Object?> defaults;
  final Map<String, List<Enum>> enums;
  final Map<String, String> separators;
  final Set<String> requiredKeys;

  GxParameters _freeze(Map<String, String> params, String id) {
    final keys = {
      ...defaults.keys,
      ...enums.keys,
      ...separators.keys,
      ...requiredKeys,
    };
    if (!params.keys.toSet().containsAll(keys) ||
        defaults.keys.any(requiredKeys.contains))
      throw ArgumentError('$id: invalid parameter options');
    for (final e in params.entries) {
      final type = e.value.replaceFirst(RegExp(r'\?$'), '');
      final values = enums[e.key];
      final separator = separators[e.key];
      if (type == 'List<String>') {
        if (values != null ||
            separator == null ||
            separator.runes.length != 1 ||
            separator.trim().isEmpty)
          throw ArgumentError('$id.${e.key}: list needs one separator');
      } else if (separator != null ||
          values != null &&
              (values.isEmpty ||
                  values.map((v) => v.name).toSet().length != values.length ||
                  values.map((v) => v.runtimeType).toSet().length != 1)) {
        throw ArgumentError('$id.${e.key}: invalid codec');
      }
    }
    return GxParameters(
      defaults: Map.unmodifiable(defaults),
      enums: Map.unmodifiable({
        for (final e in enums.entries) e.key: List<Enum>.unmodifiable(e.value),
      }),
      separators: Map.unmodifiable(separators),
      requiredKeys: Set.unmodifiable(requiredKeys),
    );
  }

  Object? _decode(String key, Object? value, bool url) {
    final values = enums[key];
    if (values != null) {
      if (value is Enum && values.contains(value)) return value;
      if (value is String) return values.byName(value);
      throw ArgumentError('Invalid enum: $key');
    }
    final separator = separators[key]!;
    final list = url && value is String ? value.split(separator) : value;
    if (list is! List ||
        list.any((item) => item is! String || item.contains(separator)))
      throw ArgumentError('Invalid list: $key');
    return List<String>.unmodifiable(list);
  }
}
