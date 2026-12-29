# gx_builder

Generate standalone Dart registration functions, typed helpers and JSON metadata from GX annotations. This is a development dependency, not an app runtime.

在需要生成代码的业务包配置。框架使用 build 4 和 analyzer 14；如果出现版本冲突，先检查其他生成器，不要强制覆盖依赖。

## Installation

Dart SDK ^3.12.0. For the hosted release:

```sh
dart pub add gx_annotations gx_runtime
dart pub add dev:gx_builder dev:build_runner
```

## Usage

将带有 `@GxRoute` 或 `@GxAction` 的源码保存为 `lib/user_detail.dart`，执行 `dart pub get`、`dart run build_runner build`。无需 part。仅含入口的库会生成相邻的两个文件：

- `user_detail.gx.dart` 独立导入源文件和 `package:gx_runtime/gx_runtime.dart`，导出 `void registerGxUserDetail(GxRegistry registry, GxServices services)`。注册后可 `await openUserDetail(registry, id: 42)` 或 `await invokeUserRefresh(registry, force: true)`。helper 返回 `Future<Object?>`，名称为 open/invoke + PascalCase(module) + PascalCase(name)。
- `user_detail.gx.json` 是数组，每项含 id、kind（route/action）、guards、params（名称到类型字符串）、required（必传名称数组）；route 另有 path 和 external。

入口只接受命名参数，支持 int/String/bool、公开枚举、显式分隔的字符串列表与基础类型常量默认值。页面可选 key 被忽略。路径中的 `:id` 等动态段须对应非空参数。类型不支持或未解析时构建报错。

开发验证：先在 packages/runtime/gx_annotations 目录，再在本目录依次执行 `dart pub get --offline`、`dart analyze`、`dart test`。离线需要本机已有依赖缓存。集成测试使用临时业务包和真实 GX 运行时，实际执行 build_runner、运行生成代码并验证错误输入。

See the **Example** tab for a standalone walkthrough.

## Network and guard adapters

`@RestApi()` interfaces in a GX module's `network/` directory use `retrofit_generator` for the client and `gx_network_builder` for `.gxnet.dart` and `.gxnet.json` bindings. Add `gx_network`, `get_it`, `dio`, `retrofit` and the dev dependency `retrofit_generator`. Prefer `gx add api shop.items` in a GX project. `@GxInterceptor(order: 10)` marks a concrete Dio Interceptor. Required constructor dependencies come from GetIt. Generated adapters do not overwrite existing bindings.

A guard type in `guards: ['signed_in', OrderGuard]` must be public and concrete with `bool`, `Future<bool>` or `FutureOr<bool>` returned from `check(Map<String,dynamic> args)`. Put the class under `guards/` and use `@GxGuard` or implement `GxRouteGuard`. Its own library emits the registration once; page metadata contains IDs only. Keep legacy `registerGuard` files separate. Unlike page declarations, guard records are not navigation endpoints.
