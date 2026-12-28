/// Expose a page class via its unnamed constructor.
final class GxRoute {
  const GxRoute({
    required this.module,
    required this.name,
    required this.path,
    this.external = false,
    this.guards = const [],
  });
  final String module;
  final String name;
  final String path;
  final bool external;
  final List<String> guards;
}

/// Expose a top-level function for invocation by id.
final class GxAction {
  const GxAction({
    required this.module,
    required this.name,
    this.guards = const [],
  });
  final String module;
  final String name;
  final List<String> guards;
}
