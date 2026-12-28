import 'package:gx_network/gx_network.dart';
import 'package:test/test.dart';

void main() {
  test(
    'auth reads current token, respects opt-out, origin and caller headers',
    () async {
      String? token;
      final dio = createGxDio(
        baseUrl: 'https://example.test',
        readToken: () => token,
      );
      addTearDown(dio.close);
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.resolve(
            Response(requestOptions: options, statusCode: 200),
          ),
        ),
      );
      Future<Object?> auth(String path, [Options? options]) async =>
          (await dio.get(
            path,
            options: options,
          )).requestOptions.headers['Authorization'];
      expect(await auth('/'), isNull);
      token = 'one';
      expect(await auth('/'), 'Bearer one');
      token = 'two';
      expect(await auth('/'), 'Bearer two');
      expect(await auth('https://other.test'), isNull);
      expect(await auth('/', Options(extra: {'gx.auth': false})), isNull);
      expect(
        await auth('/', Options(headers: {'Authorization': 'custom'})),
        'custom',
      );
    },
  );
  test('maps HTTP and decoding errors, not unrelated exceptions', () async {
    final request = RequestOptions(path: '/');
    await expectLater(
      guardGxApi(
        () async => throw DioException.badResponse(
          statusCode: 403,
          requestOptions: request,
          response: Response(requestOptions: request, statusCode: 403),
        ),
      ),
      throwsA(
        isA<GxNetworkFailure>().having((e) => e.statusCode, 'status', 403),
      ),
    );
    await expectLater(
      guardGxApi(() async => throw const FormatException()),
      throwsA(
        isA<GxNetworkFailure>().having(
          (e) => e.kind,
          'kind',
          GxFailureKind.decode,
        ),
      ),
    );
    await expectLater(
      guardGxApi(() async => throw StateError('x')),
      throwsStateError,
    );
  });
}
