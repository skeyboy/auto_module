import 'dart:async';
import 'dart:convert';

import 'package:gx_mcp_protocol/gx_mcp_protocol.dart';
import 'package:test/test.dart';

void main() {
  late StreamController<List<int>> input;
  late StreamIterator<String> replies;
  late List<String> calls;
  late Completer<String> pending;
  var id = 0;

  Future<Map<String, dynamic>> request(
    String method,
    Map<String, Object> params,
  ) async {
    final message = jsonEncode({
      'jsonrpc': '2.0',
      'id': ++id,
      'method': method,
      'params': params,
    });
    input.add(utf8.encode('$message\n'));
    expect(await replies.moveNext(), isTrue);
    final response = jsonDecode(replies.current);
    expect(response['jsonrpc'], '2.0');
    expect(response['id'], id);
    return response['result'];
  }

  Future<Map<String, dynamic>> call(
    Map<String, Object> args, {
    String name = 'echo',
  }) => request('tools/call', {'name': name, 'arguments': args});

  setUp(() async {
    calls = [];
    pending = Completer<String>();
    input = StreamController<List<int>>();
    final output = StreamController<List<int>>();
    replies = StreamIterator(
      output.stream.transform(utf8.decoder).transform(const LineSplitter()),
    );
    serveMcp(
      input: input.stream,
      output: output.sink,
      name: 'fake',
      version: '1.0.0',
      tools: [
        McpTool(
          name: 'echo',
          description: 'Echo text',
          requiredKeys: ['text'],
          optionalKeys: ['suffix'],
          invoke: (args) {
            final text = args['text']!;
            calls.add(text);
            if (text == 'fail') throw StateError('backend failed');
            if (text == 'wait') return pending.future;
            return text + (args['suffix'] ?? '');
          },
        ),
      ],
    );
    final init = await request('initialize', {
      'protocolVersion': '2025-03-26',
      'clientInfo': {'name': 'test', 'version': '1'},
      'capabilities': <String, Object>{},
    });
    expect(init['serverInfo'], {'name': 'fake', 'version': '1.0.0'});
    expect(init['capabilities']['tools'], isNotNull);
    input.add(
      utf8.encode('{"jsonrpc":"2.0","method":"notifications/initialized"}\n'),
    );
  });
  tearDown(() async {
    await input.close();
    await replies.cancel();
  });

  test('lists only injected tools and their input schema', () async {
    final result = await request('tools/list', {});
    final tool = result['tools'].single;
    expect(tool['name'], 'echo');
    expect(tool['inputSchema']['required'], ['text']);
    expect(tool['inputSchema']['properties']['suffix']['type'], 'string');
  });
  test('returns one text block, including embedded newlines', () async {
    final result = await call({'text': 'hello\n世界', 'suffix': '!'});
    expect(result['isError'], false);
    expect(result['content'], [
      {'type': 'text', 'text': 'hello\n世界!'},
    ]);
    expect(calls, ['hello\n世界']);
  });
  test('unknown tools and invalid inputs never invoke the backend', () async {
    expect((await call({}, name: 'missing'))['isError'], true);
    expect((await call({}))['isError'], true);
    expect((await call({'text': 42}))['isError'], true);
    expect((await call({'text': 'ok', 'extra': 'no'}))['isError'], true);
    expect(calls, isEmpty);
  });
  test('reports backend failures and releases busy state', () async {
    final failure = await call({'text': 'fail'});
    expect(failure['isError'], true);
    expect(failure['content'].single['text'], contains('backend failed'));
    expect((await call({'text': 'ok'}))['isError'], false);
  });
  test('rejects overlapping calls', () async {
    input.add(
      utf8.encode(
        '{"jsonrpc":"2.0","id":-1,"method":"tools/call","params":{"name":"echo","arguments":{"text":"wait"}}}\n',
      ),
    );
    final busy = await call({'text': 'ignored'});
    expect(busy['isError'], true);
    expect(busy['content'].single['text'], 'Server busy');
    expect(calls, ['wait']);
    pending.complete('done');
    expect(await replies.moveNext(), isTrue);
    expect(jsonDecode(replies.current)['id'], -1);
  });
}
