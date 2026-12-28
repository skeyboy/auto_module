/// Expose a page class via its unnamed constructor.
final class GxRoute {
  const GxRoute({
    required this.module,
    required this.name,
    required this.path,
    this.external = false,
    this.guards = const [],
    this.separators = const {},
  });
  final String module;
  final String name;
  final String path;
  final bool external;
  final List<String> guards;

  /// One explicit delimiter per List<String> parameter, keyed by parameter name.
  final Map<String, String> separators;
}

/// Expose a top-level function for invocation by id.
final class GxAction {
  const GxAction({
    required this.module,
    required this.name,
    this.guards = const [],
    this.separators = const {},
  });
  final String module;
  final String name;
  final List<String> guards;

  /// One explicit delimiter per List<String> parameter, keyed by parameter name.
  final Map<String, String> separators;
}
