/// Build-time validation for one GX host at a time.
library;

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';

part 'src/guards.dart';
part 'src/parameters.dart';

List<String> _names(dynamic value) {
  if (value == null) return [];
  if (value is! List || value.any((v) => v is! String || v.trim().isEmpty)) {
    throw FormatException('Expected a list of names: $value');
  }
  return value.cast<String>();
}

/// Stable provider-first ordering, rejecting duplicate or unsatisfied capabilities.
List<Map<String, dynamic>> validateGraph(List<Map<String, dynamic>> modules) {
  final ordered = <Map<String, dynamic>>[];
  final providers = <String>{};
  final ids = <String>{};
  for (final m in modules) {
    if (!ids.add(m['id'])) throw StateError('Duplicate module ${m['id']}');
    for (final feature in _names(m['provides'])) {
      if (!providers.add(feature))
        throw StateError('Duplicate capability $feature');
    }
  }
  final pending = [...modules];
  final ready = <String>{};
  while (pending.isNotEmpty) {
    final i = pending.indexWhere(
      (m) => ready.containsAll(_names(m['requires'])),
    );
    if (i < 0) {
      throw StateError(
        'Missing or cyclic dependencies: ${pending.map((m) => "${m['id']}: ${_names(m['requires']).toSet().difference(ready)}")}',
      );
    }
    ordered.add(pending[i]);
    ready.addAll(_names(pending.removeAt(i)['provides']));
  }
  return ordered;
}

/// Validates selected module declarations and their decoded `.gx.json` rows.
final class ContractValidator {
  /// Stateless; inputs may be shared across targets.
  const ContractValidator();

  /// Returns provider-first modules, merged manifest and session guards to install.
  /// [guards] maps module IDs to guard files (basename without suffix and source).
  ({
    List<Map<String, dynamic>> modules,
    List<Map<String, dynamic>> manifest,
    List<String> builtins,
  })
  validate(
    String app,
    List<Map<String, dynamic>> modules, {
    required Map<String, List<Map<String, dynamic>>> endpoints,
    Map<String, List<({String name, String source})>> guards = const {},
    Map<String, List<({String id, List<String> dependsOn})>> objectGuards =
        const {},
    Iterable<String> externalGuards = const [],
  }) {
    final selected = validateGraph(modules);
    final ids = <String>{}, patterns = <String>{};
    final manifest = <Map<String, dynamic>>[];
    final graph = _GuardGraph();
    graph.external.addAll(externalGuards);
    for (final module in selected) {
      final String owner = module['id'];
      final policies = _names(module['guards']);
      graph.needed.addAll(policies);
      graph.external.addAll(_names(module['externalGuards']));
      for (final file
          in guards[owner] ?? const <({String name, String source})>[]) {
        graph.read(file.name, file.source);
      }
      for (final guard
          in objectGuards[owner] ??
              const <({String id, List<String> dependsOn})>[]) {
        graph.addObject(guard.id, guard.dependsOn);
      }
      for (final row in endpoints[owner] ?? const <Map<String, dynamic>>[]) {
        final key = row['id'];
        if (key is! String ||
            !key.startsWith('$owner.') ||
            key.split('.').length != 2 ||
            key.endsWith('.') ||
            !ids.add(key)) {
          throw StateError('Duplicate or mismatched ID: $key');
        }
        final path = row['path'];
        if (!const {'route', 'action'}.contains(row['kind']) ||
            row['kind'] == 'route' && path == null ||
            row['kind'] == 'action' && path != null) {
          throw StateError('$key: inconsistent endpoint path');
        }
        final segments = <String>{};
        if (path != null) {
          if (path is! String || path != '/' && !_path.hasMatch(path)) {
            throw FormatException('Invalid path: $path');
          }
          final pattern = path.replaceAllMapped(RegExp(r':([a-z0-9_]+)'), (
            match,
          ) {
            if (!segments.add(match[1]!))
              throw StateError('$key: duplicate path parameter ${match[1]}');
            return ':';
          });
          if (!patterns.add(pattern))
            throw StateError('Ambiguous route $pattern');
        }
        _parameters(key, row, segments);
        final checks = {...policies, ..._names(row['guards'])};
        graph.needed.addAll(checks);
        manifest.add({...row, 'guards': checks.toList()});
      }
    }
    return (
      modules: selected,
      manifest: manifest,
      builtins: graph.validate(app),
    );
  }
}

final _path = RegExp(
  r'^/(?:[a-zA-Z0-9_-]+|:[a-z][a-z0-9_]*)(?:/(?:[a-zA-Z0-9_-]+|:[a-z][a-z0-9_]*))*$',
);
