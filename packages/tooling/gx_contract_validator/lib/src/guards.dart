part of '../gx_contract_validator.dart';

bool _builtin(String name) =>
    name == 'signed_in' ||
    name.startsWith('role_') ||
    name.startsWith('permission_');

// Only unconditional calls on the registry parameter count. In particular,
// callbacks, local functions and conditional registrations are not evidence.
Iterable<Expression> _expressions(FunctionBody body) sync* {
  if (body is ExpressionFunctionBody) yield body.expression;
  if (body is BlockFunctionBody) {
    for (final statement
        in body.block.statements.whereType<ExpressionStatement>()) {
      yield statement.expression;
    }
  }
}

String? _literal(AstNode node) =>
    node is StringLiteral ? node.stringValue : null;

class _GuardGraph {
  final external = <String>{};
  final needed = <String>{};
  final dependencies = <String, List<String>>{};
  final dynamicFiles = <String>{};
  final files = <String>{};

  void addObject(String name, List<String> deps) {
    if (!files.add(name)) throw StateError('Duplicate guard $name');
    if (name.trim().isEmpty || deps.any((e) => e.trim().isEmpty))
      throw StateError('Invalid guard $name');
    dependencies[name] = List.unmodifiable(deps);
    needed.addAll(deps);
  }

  void read(String name, String source) {
    if (!files.add(name)) throw StateError('Duplicate guard $name');
    final result = parseString(content: source, throwIfDiagnostics: false);
    final functions = result.unit.declarations
        .whereType<FunctionDeclaration>()
        .where((f) => f.name.lexeme == 'registerGuard');
    if (result.errors.isNotEmpty || functions.length != 1)
      throw StateError('$name.dart: invalid registerGuard');
    final function = functions.single.functionExpression;
    final registry = function.parameters?.parameters.firstOrNull?.name?.lexeme;
    if (registry == null)
      throw StateError('$name.dart: missing registry parameter');
    var found = false;
    for (final expression in _expressions(function.body)) {
      final calls = expression is CascadeExpression
          ? expression.cascadeSections
          : [expression];
      for (final call in calls.whereType<MethodInvocation>()) {
        if (call.methodName.name != 'addGuard' ||
            call.realTarget?.toSource() != registry)
          continue;
        final args = call.argumentList.arguments;
        final id = args.isEmpty ? null : _literal(args.first);
        if (id == null) {
          dynamicFiles.add(name);
          continue;
        }
        if (id != name)
          throw StateError('Guard ID mismatch: $name.dart registers $id');
        if (found) throw StateError('Duplicate guard $name');
        found = true;
        final deps = <String>[];
        for (final arg in args.whereType<NamedExpression>()) {
          if (arg.name.label.name != 'dependsOn') continue;
          final list = arg.expression;
          if (list is! ListLiteral)
            throw StateError('$name: expected literal dependsOn');
          for (final element in list.elements) {
            final dep = _literal(element);
            if (dep == null || dep.isEmpty)
              throw StateError('$name: expected literal dependsOn');
            deps.add(dep);
          }
        }
        dependencies[name] = deps;
        needed.addAll(deps);
      }
    }
    if (!found) dynamicFiles.add(name);
  }

  List<String> validate(String app) {
    if (files.any(_builtin) || external.any(_builtin))
      throw StateError('Reserved permission guard');
    for (final id in dependencies.keys) {
      if (external.contains(id)) throw StateError('Duplicate guard $id');
    }
    final builtins = needed.where(_builtin).toList();
    if (builtins.contains('role_') || builtins.contains('permission_'))
      throw StateError('Empty permission grant');
    if (builtins.isNotEmpty && !builtins.contains('signed_in'))
      builtins.add('signed_in');
    final missing = needed.difference({
      ...dependencies.keys,
      ...external,
      ...builtins,
    });
    if (missing.isNotEmpty) throw StateError('$app: missing guards $missing');
    for (final id in dynamicFiles.difference(external)) {
      throw StateError(
        '$id.dart: expected literal addGuard in registerGuard or explicit externalGuards',
      );
    }
    final visiting = <String>{}, done = <String>{};
    final stack = <(String, Iterator<String>)>[];
    void enter(String id) {
      if (done.contains(id)) return;
      if (!visiting.add(id))
        throw StateError(
          '$app: cyclic guard dependencies: ${[...visiting, id].join(' -> ')}',
        );
      stack.add((id, (dependencies[id] ?? const <String>[]).iterator));
    }

    for (final root in dependencies.keys) {
      enter(root);
      while (stack.isNotEmpty) {
        final (id, deps) = stack.last;
        if (deps.moveNext()) {
          enter(deps.current);
        } else {
          stack.removeLast();
          visiting.remove(id);
          done.add(id);
        }
      }
    }
    return builtins..sort();
  }
}
