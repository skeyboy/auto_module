# 01 · 工程架构与迁移策略

## 核心由 CLI 提供，不要求业务项目重新实现

| 包 | 职责 | 对应产物 |
|---|---|---|
| gx_annotations | 常量注解 | `@GxRoute`、`@GxAction` |
| gx_builder | analyzer + build_runner，提取构造函数与顶层函数签名 | `*.gx.dart`、`*.gx.json` |
| gx_runtime | GetIt 桥接、模块能力拓扑、参数校验与 Guard | `GxServices`、`GxRegistry` |
| gx_cli | 项目布局、依赖注入、模板、跨包装配 | `gx_di.dart`、`gx_app.dart`、`gx_router.dart`、`gx_manifest.json` |
| gx_database_tools | Drift 独立数据库、DAO、版本快照、验证 | `database/` |
| gx_mcp | 结构化 stdio 工具与权限分层 | `bin/gx-mcp` |

框架工具自身独立 pub get；业务 workspace 用根 pubspec 汇总应用与模块。约束 `build 4.x`，使 `auto_route_generator 10.7`、`injectable_generator 3.1.4` 与 GX builder 共用 analyzer 14。避免依赖覆盖强行安装不兼容的 builder。

## 装配顺序

1. 单包业务目录 `lib/modules/<id>`；workspace 为 `packages/modules/<id>` 和 `apps/<target>`。接管项目改用 `lib/gx_modules` 或 `packages/gx_modules`，不扫描旧模块作为 GX 模块。`module.yaml` 的 targets 决定依赖和注册范围，requires/provides 仅表示能力关系；按端过滤，检查重复、缺失和循环依赖。更改 targets 后需同步应用 pubspec。
2. `gx generate` 输出路由生成入口，执行 `flutter pub get` 和各业务包 build_runner。`@RoutePage`、`@PathParam`、`@QueryParam` 交给 auto_route_generator；`@GxRoute`、`@GxAction` 交给 GX。页面保持 `<Name>Page` 约定，`pages` / `actions` 下只放入口文件。其他工具类放旁边的独立目录。使用 lower_snake_case 参数，路径参数非空，CLI 支持 String/int/bool 与可空 query。外部开放必须显式 `--external`。
3. 工作区每个模块有 `@InjectableInit.microPackage()`。生成器创建 `gx_injection.module.dart`。CLI 按能力依赖排序，将所选模块的 `ExternalModule` 写入宿主的 `@InjectableInit`。单包直接扫描本包，不重复生成微包。应用执行 build_runner 生成 `gx_di.config.dart`。只在各业务源码编写 @injectable、@lazySingleton 或 @Singleton，不手动维护汇总列表。
4. `bootstrapGx` 先注册 `RootStackRouter` 和 `GxRegistry`，再执行 `configureGx`，最后安装服务、Guard 和路由。默认使用 GetIt.I，测试或共存使用 `bootstrapGx(container: GetIt.asNewInstance())`。同一容器不要重复启动。`GxServices` 代理相同 GetIt，业务不应重复注册 Injectable 已提供的类型。
5. `gx_router.dart` 使用真实 `AutoRoute`、生成的 PageInfo 和 `AutoRouteGuard`。宿主 `MaterialApp.router(routerConfig: router.gxConfig())`。平台链接由 deepLinkBuilder 检查外部白名单，应用内 `pushPath` 和生成 Route 的 `push` 由页面 Guard 检查，静态路径优先。根路径保留给启动首页。域名校验、原生关联文件与 Tab 宿主策略不由模板代办。

## 导航与调用

```dart
final router = GetIt.I<RootStackRouter>();
await router.pushPath('/invoices/42?source=list');
// 在拥有该页面的模块内也可 import gx_routes.dart 使用：
await router.push(InvoiceDetailRoute(id: 42, source: 'list'));
final registry = GetIt.I<GxRegistry>();
final page = await registry.open('invoice.detail', args: {'id': 42});
final result = await registry.invoke('invoice.refresh', args: {'id': 42});
```

前两者真正导航；Registry.open / openPath 与 `*.gx.dart` 中 open helper 返回经过校验的页面对象，不会自行 push。业务函数只暴露显式声明的顶层 Action，不映射为外部 URL。`gx_manifest.json` 是目标端清单。`gx doctor --check` 对比已有产物与装配声明，不重新编译；CI 先执行 generate 再检查差异和分析结果。

## Guard 示例

```sh
gx add module auth --provides session
gx add guard auth --module auth
gx add guard owner --module auth --depends-on auth
gx add module order --requires session --guard auth
gx add page order.detail --path '/order/:id' --param id:int --guard owner
gx generate
```

`--provides` 不生成登录业务。用 Injectable 提供实际会话服务，Guard 中 `services.get<Session>()` 读取。模块默认与页面/动作 Guard 合并，运行时按前置依赖去重。骨架默认拒绝。缺失、依赖环、异常均不放行。登录回跳、权限变化后清理页面以及 Tab 切换必须由宿主实现。客户端 Guard 不替代服务端鉴权。

## 接管已有应用

支持标准 Flutter 单包和根 pub workspace 的 `apps/mobile`、`apps/desktop`。命令保留已有版本声明；若依赖不兼容，应先处理冲突。`gx migrate --dry-run` 检查入口与受管文件冲突，不执行 pub get。执行迁移后请比较 pubspec 与生成物。失败时尝试恢复受管入口、pubspec 和锁文件；第三方构建器及 `.dart_tool` 不在事务边界内。已有 gx.yaml 时再次迁移仅刷新产物。原应用与 GX 平行入口默认互不替代。复杂工程请逐个迁移页面及策略，不要把旧路由和 DI 初始化自动当作新模块重放。

## 版本边界

不包含提案中的全自动旧业务反向转换、独立 contracts 包生成、Tab 外壳、登录回跳、网络及本地化插件。Drift 仅支持固定 ID 表的增量建表、只读 DAO 和迁移验证，详见数据库包说明。
