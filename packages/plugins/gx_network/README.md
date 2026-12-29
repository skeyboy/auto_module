# gx_network

基于 Dio 5 与 Retrofit 4.10，要求 Dart ^3.12.0。可继续直接使用 `createGxDio` 和 `guardGxApi`，无需生成代码。GX 项目可执行 `gx add network`、`gx generate`，通过 `--dart-define=GX_BASE_URL=https://api.example.com` 配置服务地址。

## Retrofit 接入

在应用中添加 `gx_network` 依赖（本地包用 `path`），并添加开发依赖 `build_runner: ^2.4.0` 和 `retrofit_generator: ^10.0.0`。在 `lib/item_api.dart` 中声明接口：

```dart
import 'package:gx_network/gx_network.dart';
import 'package:gx_network/retrofit.dart' as rest;

part 'item_api.g.dart';

@RestApi()
abstract class ItemApi {
  factory ItemApi(Dio dio) = _ItemApi;

  @GET('/items/{id}')
  @Extra({'gx.auth': false})
  @rest.Headers({'Accept': 'text/plain'})
  Future<String> item(@Path('id') int id, @Query('lang') String lang);
}
```

主入口完整导出 Dio 和除 `Headers` 外的 Retrofit API，`Headers` 仍指 Dio 类。需要同名注解时使用上面的 `@rest.Headers`。运行 `dart run build_runner build`，再用 `final api = ItemApi(dio);` 和 `await guardGxApi(() => api.item(42, 'en'));` 调用。修改接口后重新生成，不手改 `.g.dart`。

## 授权、错误与拦截器

`createGxDio(baseUrl: baseUrl, readToken: () => source.accessToken)` 可接收可信 `GxTokenSource` 的最新令牌。仅为与配置地址同源的 HTTPS 请求自动注入 Bearer，注入后禁用自动重定向。已有 Authorization 不会被覆盖或删除。`@Extra({'gx.auth': false})` 或 Dio 的 `Options(extra: {'gx.auth': false})` 可关闭自动注入。不要让后续拦截器将已授权请求改发到其他源。

`guardGxApi` 把 Dio 异常和 `FormatException` 转成 `GxNetworkFailure`，可检查 `kind` 和 `statusCode`；其他异常继续抛出。不要记录令牌、原始响应或异常 `cause`。

```dart
@GxInterceptor(order: 0)
class MyInterceptor extends Interceptor {}

Future<void> withClient(Dio dio, Future<void> Function() call) async {
  final uninstall = installGxInterceptors(dio, [MyInterceptor()]);
  try {
    await call();
  } finally {
    uninstall();
  }
}
```

`order` 默认 0，仅供生成器读取。调用方预先排序，安装函数按传入顺序追加，不重排原有链。按实例身份去重，同类不同实例可共存。卸载可重复调用，只删除该次新增的实例，不采用引用计数。不要在卸载前手动移除并重新加入同一实例。Dio 由创建者关闭。

## 本地验证

[完整示例](example/main.dart) 演示模型序列化、GET、POST 和本地响应。测试使用内存适配器，不需要服务器或真实凭据。依赖已缓存时，在本包目录运行：

```sh
dart pub get --offline
dart run build_runner build
dart run example/main.dart  # Blue
dart analyze
dart test
```
