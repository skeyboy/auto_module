# gx_builder

在业务包中配置依赖（相对路径按实际目录调整）：

```yaml
dependencies:
  gx_annotations:
    path: ../gx_annotations
  gx_runtime:
    path: ../gx_runtime
dev_dependencies:
  gx_builder:
    path: ../gx_builder
  build_runner: ^2.16.0
```

将 gx_annotations README 示例保存为 `lib/user_detail.dart`，执行 `dart pub get`、`dart run build_runner build`。无需 part。仅含入口的库会生成相邻的两个文件：

- `user_detail.gx.dart` 独立导入源文件和 `package:gx_runtime/gx_runtime.dart`，导出 `void registerGxUserDetail(GxRegistry registry, GxServices services)`。注册后可 `await openUserDetail(registry, id: 42)` 或 `await invokeUserRefresh(registry, force: true)`。helper 返回 `Future<Object?>`，名称为 open/invoke + PascalCase(module) + PascalCase(name)。
- `user_detail.gx.json` 是数组，每项含 id、kind（route/action）、guards、params（名称到类型字符串）、required（必传名称数组）；route 另有 path 和 external。

入口只接受命名参数，支持 int/String/bool、可空形式、required 及以上类型的常量默认值。页面可选 key 被忽略。路径中的 `:id` 等动态段须对应非空参数。类型不支持或未解析时构建报错。

开发验证：先在相邻 gx_annotations 目录，再在本目录依次执行 `dart pub get --offline`、`dart analyze`、`dart test`。离线需要本机已有依赖缓存。集成测试使用临时业务包和最小运行时替身，实际执行 build_runner、运行生成代码并验证错误输入。
