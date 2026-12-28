# gx_runtime

Register routes and actions, decode URL parameters and run asynchronous guards before a handler. `GxServices` can wrap the same GetIt instance as the host app.

本包不直接操作 Flutter 导航栈。`open` 返回处理器结果，真正的页面入栈由宿主路由器负责。

## Installation

Dart SDK ^3.12.0. For the hosted release:

```sh
dart pub add gx_runtime
```

## Usage

纯 Dart 包，`GxServices(locator)` 代理同一个 GetIt 容器，默认构造创建隔离容器。`authorize` 可在 AutoRoute 构造页面前只做参数与 Guard 检查。宿主创建 `GxServices`、`GxRegistry`，调用 `installModules(modules, services, registry)`。`GxModule` 用 `requires` / `provides` 声明能力名，先检查重复模块、重复提供者、缺失和环，再按拓扑层、同层 ID 顺序同步调用 `install`。能力名不等于服务类型；用 `services.register<Contract>(instance)` 和 `services.get<Contract>()` 按精确类型存取。

若安装器同步抛错，`installModules` 恢复安装前的路由、路径、Action、Guard、模块默认 Guard 和 `sessionRevision`，逆序注销本次通过传入的 `services.register` 新增的绑定，原样重抛异常。GetIt 在异步释放前移除绑定；同步接口不等待释放，清理错误不会覆盖安装错误。请使用同步安装器：直接操作 GetIt（含作用域变更）、其他服务容器、异步任务、已有对象内部状态和外部副作用不在回滚范围内，需由宿主自行补偿。

```dart
import 'package:gx_runtime/gx_runtime.dart';

Future<void> main() async {
  final r = GxRegistry();
  r.addGuard('positive', (args) => (args['id'] as int) > 0);
  r.addModuleGuards('shop', ['positive']);
  r.addRoute(id: 'shop.item', path: '/shop/:id', external: true,
    guards: [], params: {'id': 'int', 'preview': 'bool?'},
    handler: (args) => args['id']);
  r.addAction(id: 'shop.refresh', guards: [], params: {'id': 'int'},
    handler: (args) async => args['id']);
  await r.openPath('/shop/7?preview=true', external: true);
  await r.open('shop.item', args: {'id': 7});
  await r.invoke('shop.refresh', args: {'id': 7});
}
```

- `open` 和 `invoke` 只接受对应类型。仅 `openPath` 解码本地绝对路径和 query；宿主负责校验来源及域名并为外链传 `external: true`。静态段优先，拒绝同形路径；路径参数必须非空类型。Action 没有 URL 入口。
- 支持 `String`、`int`、`bool`（URL 为 `true` / `false`）、`double`、`num` 及 `?`（缺省填 null）。未知、重复、缺失必填或类型错误的参数抛 `ArgumentError`。可选 `GxParameters` 支持基础类型默认值、枚举与字符串列表。
- `addModuleGuards('shop', ...)` 覆盖 `shop.` 开头的路由和 Action，不匹配 `shopping.`。调度时先校验参数，再按模块默认、目标声明顺序用显式栈展开 `addGuard` 的 `dependsOn`，依赖先执行，每次调用独立去重。Guard 和 handler 共享只读参数。缺失、循环、拒绝或外链未授权抛 `StateError`；回调异常原样上抛，后续步骤不执行。仅布尔决策，超时、跳转和登录重放由宿主处理。

包目录运行 `dart pub get --offline`（需缓存 test）、`dart analyze`、`dart test`。

See the **Example** tab for a standalone walkthrough.
