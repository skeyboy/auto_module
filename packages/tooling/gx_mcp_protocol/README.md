# gx_mcp_protocol

Build a stdio Model Context Protocol server in pure Dart. The adapter uses
`dart_mcp` for JSON-RPC and has no dependency on `gx_cli` or Flutter.

## Installation

Use Dart SDK ^3.12.0. In a sibling package, add this local dependency:

```yaml
dependencies:
  gx_mcp_protocol:
    path: ../gx_mcp_protocol
```

## Usage

Run `dart run example/main.dart` as the command in a stdio MCP client.
After initialization, list the tools and call `echo` with `{"text":"Hello"}`.

```dart
import 'dart:io';

import 'package:gx_mcp_protocol/gx_mcp_protocol.dart';

void main() {
  serveMcp(
    input: stdin,
    output: stdout,
    name: 'echo-server',
    version: '1.0.0',
    tools: [
      McpTool(
        name: 'echo',
        description: 'Return the supplied text.',
        requiredKeys: ['text'],
        invoke: (args) => args['text']!,
      ),
    ],
  );
}
```

`serveMcp` listens for newline-delimited JSON on the supplied byte stream.
Register only the tools the caller may use. Required and optional keys accept
string values; unknown keys are rejected. A callback returns text or a future
of text. Overlapping calls receive `Server busy`. Exceptions are returned as
tool errors, so avoid sensitive details in exception messages.

The backend owns all authorization, path checks and value restrictions. Keep
stdout exclusively for protocol frames; send diagnostics to stderr.

## Development

Run `dart pub get`, `dart analyze` and `dart test` from this directory.
The tests use an in-memory transport and fake callbacks, not a GX project.
