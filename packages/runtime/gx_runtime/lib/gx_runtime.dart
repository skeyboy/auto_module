import 'dart:async';

import 'package:get_it/get_it.dart';
part 'src/parameters.dart';
part 'src/bootstrap.dart';

/// A synchronous or asynchronous route/action authorization check.
abstract interface class GxRouteGuard {
  FutureOr<bool> check(Map<String, dynamic> args);
}

/// A typed service facade backed by the host locator or an isolated GetIt instance.
class GxServices {
  GxServices([GetIt? locator]) : locator = locator ?? GetIt.asNewInstance();
  final GetIt locator;
  List<FutureOr<void> Function()>? _undo;

  /// Registers one singleton for type [T]; duplicate bindings throw a StateError.
  void register<T extends Object>(T value) {
    if (locator.isRegistered<T>()) throw StateError('Duplicate service: $T');
    locator.registerSingleton<T>(value);
    final undo = _undo;
    if (undo == null) return;
    final binding = locator.findFirstObjectRegistration<T>();
    undo.add(() {
      // Don't remove a replacement registered directly by the host.
      if (binding != null &&
          identical(binding, locator.findFirstObjectRegistration<T>())) {
        return locator.unregister<T>();
      }
    });
  }

  /// Returns the registered service or throws a StateError if no binding exists.
  T get<T extends Object>() {
    if (!locator.isRegistered<T>()) throw StateError('Missing service: $T');
    return locator<T>();
  }
}

/// An installer and the capabilities it requires and provides.
class GxModule {
  const GxModule({
    required this.id,
    this.requires = const [],
    this.provides = const [],
    required this.install,
  });
  final String id;
  final List<String> requires, provides;
  final void Function(GxServices services, GxRegistry registry) install;
}

/// Validate the whole capability graph before invoking any installer.
/// Synchronous failures restore the registry and undo [GxServices.register]
/// on the supplied facade, not direct locator mutations or external effects.
void installModules(
  List<GxModule> modules,
  GxServices services,
  GxRegistry registry,
) {
  final pending = <String, GxModule>{};
  final providers = <String, String>{};
  for (final m in modules) {
    if (pending.containsKey(m.id))
      throw StateError('Duplicate module: ${m.id}');
    pending[m.id] = m;
    for (final cap in m.provides) {
      if (providers.containsKey(cap))
        throw StateError('Duplicate provider: $cap');
      providers[cap] = m.id;
    }
  }
  for (final m in modules) {
    for (final cap in m.requires) {
      if (!providers.containsKey(cap))
        throw StateError('Missing provider: $cap for ${m.id}');
    }
  }
  final order = <GxModule>[];
  final available = <String>{};
  while (pending.isNotEmpty) {
    final layer =
        pending.values.where((m) => available.containsAll(m.requires)).toList()
          ..sort((a, b) => a.id.compareTo(b.id));
    if (layer.isEmpty)
      throw StateError('Module dependency cycle; blocked: ${pending.keys}');
    for (final m in layer) {
      order.add(m);
      pending.remove(m.id);
      available.addAll(m.provides);
    }
  }
  final restore = registry._checkpoint();
  final parent = services._undo;
  final undo = services._undo = <FutureOr<void> Function()>[];
  try {
    for (final m in order) {
      m.install(services, registry);
    }
    parent?.addAll(undo);
  } catch (_) {
    services._undo = null;
    for (final remove in undo.reversed) {
      // GetIt unbinds before awaiting disposal. Cleanup errors must not
      // mask the original failure or prevent the remaining removals.
      Future<void>.sync(remove).ignore();
    }
    restore();
    rethrow;
  } finally {
    services._undo = parent;
  }
}

typedef _Args = Map<String, dynamic>;
typedef _Handler = FutureOr<Object?> Function(_Args);
typedef _Check = FutureOr<bool> Function(_Args);
typedef _Guard = ({List<String> dependencies, _Check check});

class _Target {
  _Target(
    this.id,
    List<String> guards,
    Map<String, String> params,
    this.handler,
    GxParameters options,
  ) : options = options._freeze(params, id),
      guards = List.unmodifiable(guards),
      params = Map.unmodifiable(params) {
    for (final MapEntry(key: key, value: type) in params.entries) {
      if (this.options.enums.containsKey(key)) continue;
      if (!const {
        'String',
        'int',
        'bool',
        'double',
        'num',
        'List<String>',
      }.contains(_base(type)))
        throw ArgumentError('Unsupported type: $type');
    }
  }
  final String id;
  final List<String> guards;
  final Map<String, String> params;
  final _Handler handler;
  final GxParameters options;

  String _base(String type) =>
      type.endsWith('?') ? type.substring(0, type.length - 1) : type;

  _Args validate(_Args input, bool url) {
    for (final key in input.keys) {
      if (!params.containsKey(key))
        throw ArgumentError('Unknown parameter $id.$key');
    }
    final result = <String, dynamic>{};
    for (final MapEntry(key: name, value: type) in params.entries) {
      if (!input.containsKey(name) && options.requiredKeys.contains(name))
        throw ArgumentError('Missing required parameter $id.$name');
      final value = input.containsKey(name)
          ? input[name]
          : options.defaults[name];
      if (value == null && type.endsWith('?')) {
        result[name] = null;
        continue;
      }
      if (options.enums.containsKey(name) ||
          options.separators.containsKey(name)) {
        result[name] = options._decode(name, value, url);
        continue;
      }
      final parsed = switch (_base(type)) {
        'String' when value is String => value,
        'int' when value is int => value,
        'bool' when value is bool => value,
        'double' when value is double => value,
        'num' when value is num => value,
        'int' when url && value is String => int.tryParse(value, radix: 10),
        'bool' when url && value is String => bool.tryParse(value),
        'double' when url && value is String => double.tryParse(value),
        'num' when url && value is String => num.tryParse(value),
        _ => null,
      };
      if (parsed == null)
        throw ArgumentError(
          'Missing or invalid parameter $id.$name: expected $type',
        );
      result[name] = parsed;
    }
    return Map.unmodifiable(result);
  }
}

class _Route {
  _Route(this.target, this.external, String path)
    : segments = _uri(path).pathSegments {
    if (path.contains('?'))
      throw ArgumentError('Unexpected query in route: $path');
    final bound = <String>{};
    for (final segment in segments.where((s) => s.startsWith(':'))) {
      final name = segment.substring(1);
      final type = target.params[name];
      if (name.isEmpty ||
          type == null ||
          type.endsWith('?') ||
          type == 'List<String>' ||
          target.options.defaults.containsKey(name) ||
          !bound.add(name))
        throw ArgumentError('Invalid path binding: $segment');
    }
  }
  final _Target target;
  final bool external;
  final List<String> segments;

  // Order by the first differing segment. Equal shapes are ambiguous.
  int compare(_Route other) {
    final length = segments.length.compareTo(other.segments.length);
    if (length != 0) return length;
    for (var i = 0; i < segments.length; i++) {
      final a = segments[i], b = other.segments[i];
      if (a.startsWith(':') && b.startsWith(':')) continue;
      if (a.startsWith(':')) return 1;
      if (b.startsWith(':')) return -1;
      if (a != b) return a.compareTo(b);
    }
    return 0;
  }

  _Args? match(List<String> parts) {
    if (parts.length != segments.length) return null;
    final values = <String, dynamic>{};
    for (var i = 0; i < parts.length; i++) {
      final s = segments[i];
      if (s.startsWith(':')) {
        if (parts[i].isEmpty) return null;
        values[s.substring(1)] = parts[i];
      } else if (s != parts[i]) {
        return null;
      }
    }
    return values;
  }
}

Uri _uri(String path) {
  final uri = Uri.parse(path);
  if (!path.startsWith('/') || uri.hasAuthority || uri.hasFragment)
    throw ArgumentError('Expected an absolute local path');
  return uri;
}

/// Validates and dispatches typed routes, local paths and in-process actions.
class GxRegistry {
  /// Returns a revision used to invalidate an in-flight authorization check.
  int Function()? sessionRevision;
  final _routes = <String, _Target>{};
  final _paths = <_Route>[];
  final _actions = <String, _Target>{};
  final _guards = <String, _Guard>{};
  final _defaults = <String, List<String>>{};

  void Function() _checkpoint() {
    final revision = sessionRevision;
    final routes = Map.of(_routes);
    final paths = List.of(_paths);
    final actions = Map.of(_actions);
    final guards = Map.of(_guards);
    final defaults = _defaults.map((k, v) => MapEntry(k, List.of(v)));
    return () {
      sessionRevision = revision;
      _routes
        ..clear()
        ..addAll(routes);
      _paths
        ..clear()
        ..addAll(paths);
      _actions
        ..clear()
        ..addAll(actions);
      _guards
        ..clear()
        ..addAll(guards);
      _defaults
        ..clear()
        ..addAll(defaults);
    };
  }

  /// Registers a unique route ID and a non-ambiguous URL pattern.
  void addRoute({
    required String id,
    required String path,
    required bool external,
    required List<String> guards,
    required Map<String, String> params,
    required _Handler handler,
    GxParameters options = const GxParameters(),
  }) {
    if (_routes.containsKey(id)) throw StateError('Duplicate route: $id');
    final target = _Target(id, guards, params, handler, options);
    final route = _Route(target, external, path);
    if (_paths.any((p) => p.compare(route) == 0))
      throw StateError('Ambiguous route: $path');
    _paths.add(route);
    _paths.sort((a, b) => a.compare(b));
    _routes[id] = target;
  }

  /// Registers an in-process handler without exposing a URL.
  void addAction({
    required String id,
    required List<String> guards,
    required Map<String, String> params,
    required _Handler handler,
    GxParameters options = const GxParameters(),
  }) {
    if (_actions.containsKey(id)) throw StateError('Duplicate action: $id');
    _actions[id] = _Target(id, guards, params, handler, options);
  }

  /// Registers a named check and its ordered prerequisites.
  void addGuard(String id, _Check check, {List<String> dependsOn = const []}) {
    if (_guards.containsKey(id)) throw StateError('Duplicate guard: $id');
    _guards[id] = (check: check, dependencies: List.unmodifiable(dependsOn));
  }

  /// Applies additional checks to routes and actions under a module prefix.
  void addModuleGuards(String module, List<String> guards) {
    if (module.isEmpty || module.endsWith('.'))
      throw ArgumentError.value(module, 'module');
    (_defaults[module] ??= []).addAll(guards);
  }

  List<_Check> _plan(_Target target) {
    final visiting = <String>{}, done = <String>{};
    final checks = <_Check>[];
    final stack = <(String, Iterator<String>)>[];
    void enter(String id) {
      if (done.contains(id)) return;
      if (!visiting.add(id)) {
        throw StateError('Guard dependency cycle: $visiting -> $id');
      }
      final guard = _guards[id] ?? (throw StateError('Missing guard: $id'));
      stack.add((id, guard.dependencies.iterator));
    }

    void visit(String root) {
      enter(root);
      while (stack.isNotEmpty) {
        final (id, dependencies) = stack.last;
        if (dependencies.moveNext()) {
          enter(dependencies.current);
        } else {
          stack.removeLast();
          visiting.remove(id);
          done.add(id);
          checks.add(_guards[id]!.check);
        }
      }
    }

    for (final entry in _defaults.entries) {
      if (target.id.startsWith('${entry.key}.')) entry.value.forEach(visit);
    }
    target.guards.forEach(visit);
    return checks;
  }

  /// Runs the named route handler after validation. This does not push a Flutter page.
  Future<Object?> open(String id, {_Args args = const {}}) async =>
      _dispatch(_routes[id] ?? (throw StateError('Unknown route: $id')), args);

  /// Executes an action with typed arguments after its guards allow access.
  Future<Object?> invoke(String id, {_Args args = const {}}) async => _dispatch(
    _actions[id] ?? (throw StateError('Unknown action: $id')),
    args,
  );

  /// Decodes a local path; set external to true for untrusted deep links.
  Future<Object?> openPath(String path, {bool external = false}) async {
    final resolved = resolvePath(path, external: external);
    return open(resolved.id, args: resolved.args);
  }

  /// Matches a normalized path without running a guard or constructing the page.
  ({String id, Map<String, dynamic> args}) resolvePath(
    String path, {
    bool external = false,
  }) {
    final uri = _uri(path);
    for (final route in _paths) {
      final args = route.match(uri.pathSegments);
      if (args == null) continue;
      if (external && !route.external)
        throw StateError('External access denied: ${route.target.id}');
      for (final entry in uri.queryParametersAll.entries) {
        if (args.containsKey(entry.key) || entry.value.length != 1)
          throw ArgumentError('Repeated parameter: ${entry.key}');
        args[entry.key] = entry.value.single;
      }
      return (id: route.target.id, args: route.target.validate(args, true));
    }
    throw StateError('Unknown route path: ${uri.path}');
  }

  /// Decodes AutoRoute fields without running handlers. The host must first authorize navigation.
  Map<String, dynamic> decodeRoute(String id, Map<String, dynamic> input) =>
      (_routes[id] ?? (throw StateError('Unknown route: $id'))).validate(
        input,
        true,
      );

  /// Validates arguments and guards without invoking the page constructor.
  Future<void> authorize(String id, Map<String, dynamic> input) async {
    final target = _routes[id] ?? (throw StateError('Unknown route: $id'));
    await _check(target, target.validate(input, true));
  }

  Future<void> _check(_Target target, _Args args) async {
    final revision = sessionRevision?.call();
    for (final check in _plan(target)) {
      if (!await check(args)) throw StateError('Guard denied: ${target.id}');
      if (revision != sessionRevision?.call())
        throw StateError('Session changed during authorization');
    }
  }

  Future<Object?> _dispatch(
    _Target target,
    _Args input, {
    bool url = false,
  }) async {
    final args = target.validate(input, url);
    await _check(target, args);
    return target.handler(args);
  }
}
