# Retrofit、拦截器和对象 Guard

## 迁移边界

业务代码声明 Retrofit 接口，不再手工拼接 Dio 请求。Retrofit 4.10 的 Dart 客户端仍委托 Dio 5 传输；`createGxDio`、`GxTokenSource`、`AuthTokenStore` 和 `guardGxApi` 保持兼容。CLI 不重写用户原有 Dio 代码。迁移时逐个保留 method、path、query、body、响应 DTO、取消及鉴权语义。已安装 network 的旧项目也可直接新增 API 再生成。

```sh
# 在含 gx.yaml 的工程根，假设 shop 已经存在
gx add network
gx add api shop.items --path /items
gx add interceptor shop.trace --order 10
gx add guard owner --module shop --object --depends-on signed_in
gx add page shop.detail --path '/items/:id' --param id:int --guard signed_in --guard-type owner
gx generate
gx doctor --check
```

`gx add api`、`gx add interceptor` 会自动启用网络插件。`--path` 为静态集合路径，模板附加 `/{id}`；自定义接口请编辑源文件。未启用网络的模块不强制引入 Retrofit。workspace 将接口放在 `packages/modules/<id>/lib/network/`，single 放在 `lib/modules/<id>/network/`；接管项目使用原 GX 模块位置。不要覆盖同名用户文件。

## 请求与注入

```dart
import 'package:dio/dio.dart' hide Headers;
import 'package:retrofit/retrofit.dart';

part 'items_api.g.dart';

@RestApi()
abstract class ItemsApi {
  factory ItemsApi(Dio dio, {String? baseUrl}) = _ItemsApi;

  @GET('/items/{id}')
  Future<Item> get(@Path('id') int id, @Query('lang') String lang);

  @POST('/items')
  Future<Item> create(@Body() Item item);
}
```

`Item` 需实现 `fromJson`，作为请求体时还需 `toJson`。正式环境为应用指定 `--dart-define=GX_BASE_URL=https://api.example.com` 或在 bootstrap 前预注册 Dio。使用 `await guardGxApi(() => locator<ItemsApi>().get(42, 'zh'))`；在 Injectable 服务中可直接构造注入接口。使用命名返回模型而非依赖生成器对 `dynamic` 的推断。不要再为同一接口手写重复的注册工厂。

生成分两步：官方 `retrofit_generator` 写 `*.g.dart`，GX builder 生成 `*.gxnet.dart` 和 `*.gxnet.json`。CLI 按应用 targets 选择业务包，先注册 API 惰性工厂，再初始化 Injectable，随后安装拦截器。初始化完成前不要发起业务请求。改动声明后要执行 `gx generate`，`doctor` 不执行编译。网络声明不是页面或 Action，不能通过外部 URL 调用。

```dart
import 'package:gx_network/gx_network.dart';

@GxInterceptor(order: 10)
class TraceInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers['X-Client'] = 'demo';
    handler.next(options);
  }
}
```

顺序为 Dio 已有链 → GX 声明按 order 升序 → 同序按模块和类名稳定排序。注解作用于同一宿主共享的 Dio。宿主注入的实例不由 GX 关闭；注销时只移除本次新增实例。同源 HTTPS 授权由默认 GX Dio 工厂负责；`@Extra({'gx.auth': false})` 可关闭自动注入。自定义 Dio 需自己管理鉴权。切勿记录凭据、转发带有认证头的请求到其他域名或吞掉 handler 回调。

## 对象 Guard 与旧写法

```dart
@GxGuard(id: 'owner', dependsOn: ['signed_in'])
class OwnerGuard implements GxRouteGuard {
  OwnerGuard(this.session);
  final GxSession session;
  @override
  bool check(Map<String, dynamic> args) =>
      session.signedIn && (args['id'] as int) > 0; // 仅示范；真实归属必须由服务端校验
}
```

未显式指定 ID 时按类名去掉 `Guard` 后缀并转为 snake_case。优先使用宿主或 Injectable 注册的实例，否则生成器按需通过 GetIt 解析必要的构造参数。类须公开、非抽象、非泛型，并提供无名构造函数和 `bool` / `Future<bool>` / `FutureOr<bool> check(Map<String, dynamic> args)`。旧 `registerGuard` 与对象声明分文件放置。

放在模块 `guards/owner.dart`，页面导入该类后使用 `@GxRoute(module: 'shop', name: 'detail', path: '/items/:id', guards: ['signed_in', OwnerGuard])`。`@GxAction` 也允许类型与旧字符串混用。使用 Dart 的类型字面量 `OwnerGuard`，不是 `'OwnerGuard'` 或 `OwnerGuard()`。`--guard-type owner` 是脚手架约定，默认页面导入 `../../guards/owner.dart`，`--flat` 页面和 Action 导入 `../guards/owner.dart`，并引用 `OwnerGuard`。`--guard owner` 仍是字符串 ID；不传 `--object` 的 `gx add guard` 仍生成旧 `registerGuard`。两者共用 ID、依赖环和保留名称检查。登录、角色规则、拒绝默认值与 Action 重放规则不变。

## 离线复测

从框架根执行 `./tool/bootstrap.sh`、`./tool/network_check.sh` 和 `./example/check.sh`。缓存齐全可设置 `GX_OFFLINE=1`。示例 profile 模块演示 GET 订单和 POST 审批，两个拦截器分别检查注入和生成顺序，只有标记的 demo 请求被本地响应；没有生产接口或真实账号。
