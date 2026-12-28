import 'dart:async';

import 'package:dart_mcp/server.dart';
import 'package:dart_mcp/stdio.dart';

/// A tool with named string arguments and a text-producing backend.
final class McpTool {
  final String name;
  final String description;
  final List<String> requiredKeys;
  final List<String> optionalKeys;
  final FutureOr<String> Function(Map<String, String>) invoke;

  const McpTool({
    required this.name,
    required this.description,
    required this.invoke,
    this.requiredKeys = const [],
    this.optionalKeys = const [],
  });
}

/// Starts a newline-delimited MCP session. Reserve [output] for protocol messages.
void serveMcp({
  required Stream<List<int>> input,
  required StreamSink<List<int>> output,
  required String name,
  required String version,
  required Iterable<McpTool> tools,
}) {
  _Server(
    stdioChannel(input: input, output: output),
    Implementation(name: name, version: version),
    tools,
  );
}

final class _Server extends MCPServer with ToolsSupport {
  bool _busy = false;

  _Server(super.channel, Implementation implementation, Iterable<McpTool> tools)
    : super.fromStreamChannel(implementation: implementation) {
    for (final tool in tools) {
      final requiredKeys = List.of(tool.requiredKeys);
      final keys = {...requiredKeys, ...tool.optionalKeys};
      registerTool(
        Tool(
          name: tool.name,
          description: tool.description,
          inputSchema: Schema.object(
            properties: {for (final key in keys) key: Schema.string()},
            required: requiredKeys,
          ),
        ),
        (request) async {
          if (_busy) return _result('Server busy', error: true);
          _busy = true;
          try {
            final args = Map<String, String>.from(request.arguments ?? {});
            if (!keys.containsAll(args.keys) ||
                !requiredKeys.every(args.containsKey)) {
              throw FormatException('Invalid arguments');
            }
            return _result(await tool.invoke(args));
          } catch (e) {
            return _result(e.toString(), error: true);
          } finally {
            _busy = false;
          }
        },
      );
    }
  }

  CallToolResult _result(String text, {bool error = false}) => CallToolResult(
    isError: error,
    content: [TextContent(text: text)],
  );
}
