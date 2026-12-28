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
