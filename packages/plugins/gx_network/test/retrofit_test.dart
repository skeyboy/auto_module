import 'dart:convert';
import 'dart:typed_data';

import 'package:gx_network/gx_network.dart';
import 'package:test/test.dart';

import '../example/main.dart' show ItemApi, Item;

class _LocalAdapter implements HttpClientAdapter {
  late RequestOptions request;
  String? body;
  int status = 200;
  String json = '{"name":"Blue"}';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    body = requestStream == null
        ? null
        : await utf8.decoder.bind(requestStream).join();
    return ResponseBody.fromString(
      json,
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

@GxInterceptor(order: 0)
class _ExampleInterceptor extends Interceptor {}

void main() {
  late Dio dio;
  late ItemApi api;
  late _LocalAdapter local;

  setUp(() {
    dio = createGxDio(
      baseUrl: 'https://example.invalid',
      readToken: () => 'mock',
    );
    addTearDown(dio.close);
    local = _LocalAdapter();
    dio.httpClientAdapter = local;
    api = ItemApi(dio);
  });

  test('installation preserves order, ownership and instance identity', () {
    final before = dio.interceptors.toList();
    final first = _ExampleInterceptor();
    final second = _ExampleInterceptor();
    final third = _ExampleInterceptor();
    final remove = installGxInterceptors(dio, [
      before.last,
      first,
      first,
      second,
    ]);
    final removeMore = installGxInterceptors(dio, [second, third]);
    expect(dio.interceptors, [...before, first, second, third]);
    removeMore();
    expect(dio.interceptors, [...before, first, second]);
    dio.interceptors.add(third);
    removeMore();
    remove();
    expect(dio.interceptors, [...before, third]);
  });

  test(
    'GET expands path and query and disables automatic authorization',
    () async {
      expect((await api.item(7, 'zh CN')).name, 'Blue');
      expect(local.request.method, 'GET');
      expect(local.request.uri.path, '/items/7');
      expect(local.request.uri.queryParameters, {'lang': 'zh CN'});
      expect(local.request.headers['Accept'], 'application/json');
      expect(local.request.extra['gx.auth'], isFalse);
      expect(local.request.headers['Authorization'], isNull);
    },
  );

  test('POST encodes the model and authenticates by default', () async {
    expect((await api.create(const Item('Red'))).name, 'Blue');
    expect(local.request.method, 'POST');
    expect(local.request.uri.path, '/items');
    expect(jsonDecode(local.body!), {'name': 'Red'});
    expect(local.request.headers['Authorization'], 'Bearer mock');
    expect(local.request.followRedirects, isFalse);
  });

  test('guard classifies HTTP and model decoding failures', () async {
    Future<Item> call() => guardGxApi(() => api.item(7, 'en'));
    local.status = 404;
    await expectLater(
      call(),
      throwsA(
        isA<GxNetworkFailure>()
            .having((e) => e.kind, 'kind', GxFailureKind.http)
            .having((e) => e.statusCode, 'status', 404),
      ),
    );
    local.status = 200;
    local.json = '{}';
    await expectLater(
      call(),
      throwsA(
        isA<GxNetworkFailure>().having(
          (e) => e.kind,
          'kind',
          GxFailureKind.decode,
        ),
      ),
    );
  });
}
