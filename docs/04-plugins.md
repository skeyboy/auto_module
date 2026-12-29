# GX 可选插件 0.2.0

在已经创建或接管的项目根目录执行：

```sh
gx add network
gx add l10n
gx add state
gx generate
```

CLI 将选定的包注册到宿主 GetIt。生成入口 `runApp(gxApp(router))` 绑定国际化和 Riverpod；如果使用隔离容器，调用 `gxApp(router, container: locator)`。已有自定义入口请自行合并，CLI 不覆盖业务代码。

任选其一或组合。安装会维护 gx.yaml 的 `plugins` 列表，并写入 single 根包或 workspace 每个 apps/<app> 的相对 path 依赖；重复安装安全。独立模块若直接导入插件，需在自己的 pubspec 声明依赖。

- gx_network：业务请求优先使用 [Retrofit 注解与自动注入](07-retrofit-guards.md)，`locator<Dio>()` 仍可获取底层传输实例。以 `--dart-define=GX_BASE_URL=https://example.test` 指定基址，登录模块自行向 GetIt 注册 GxTokenSource 实现，未配置时回退读取 gx_core 的 AuthTokenStore。仅为基址同源 HTTPS 请求读取当前 token，保留已有 Authorization，`Options(extra: {'gx.auth': false})` 可跳过注入。带自动授权的请求关闭自动重定向。`guardGxApi(() => locator<Dio>().get('/'))` 将 DioException、FormatException 转换为 GxNetworkFailure；按 kind/statusCode 处理，不要记录可能含敏感数据的 cause。
- gx_l10n：`GxL10n.of(context).retry` 取得文案，`locator<GxLocale>().value = const Locale('zh')` 即时切换，赋 null 跟随系统，不支持的语言回退英文。使用 material_ui 的国际化代理。
- gx_state：导出 flutter_riverpod。`final count = Provider<int>((ref) => 0);`，在 Consumer 中 `ref.watch(count)`，非 Widget 使用 `locator<ProviderContainer>().read(count)`。二者共用一个容器。插件创建的实例由 GetIt reset 释放，先卸载根 Widget；预注册的实例仍由原所有者管理。

## 验证

在 gx_network 运行 `dart pub get && dart analyze && dart test`；在 gx_l10n 和 gx_state 分别运行 `flutter pub get && dart analyze && flutter test`。缓存完整时 pub get 可加 `--offline`。
