import 'package:gx_network/gx_network.dart';

Future<void> main() async {
  final dio = createGxDio(baseUrl: 'https://example.invalid');
  // Provide a local response; this demonstration never contacts a server.
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        handler.resolve(
          Response<Map<String, String>>(
            requestOptions: options,
            statusCode: 200,
            data: {'name': 'Blue'},
          ),
        );
      },
    ),
  );
  try {
    final response = await guardGxApi(
      () => dio.get<Map<String, String>>('/item'),
    );
    print(response.data?['name']); // Blue
  } on GxNetworkFailure catch (error) {
    print(error.kind);
  } finally {
    dio.close();
  }
}
