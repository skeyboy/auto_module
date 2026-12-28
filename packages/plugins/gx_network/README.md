# gx_network

Create a Dio client with scoped bearer-token injection and map transport, HTTP and decoding errors into `GxNetworkFailure`.

自动授权仅用于配置的同源 HTTPS 请求。优先保留已有 Authorization；`Options(extra: {'gx.auth': false})` 可关闭自动注入。示例使用本地响应，不会发起真实请求。

## Installation

Dart SDK ^3.12.0. For the hosted release:

```sh
dart pub add gx_network
```

## GX integration

Run `gx add network` and `gx generate` in an existing GX project. Set the service origin with `flutter run --dart-define=GX_BASE_URL=https://api.example.com`. Register a trusted `GxTokenSource` or `AuthTokenStore` in the host. Never log raw response bodies, tokens or exception causes.

## Example

```dart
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
```
