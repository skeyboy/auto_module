# gx_legacy

Inspect Flutter route declarations using the Dart syntax tree. Generate guarded adapters for supported single-app routes without rewriting the original pages.

面向开发工具。仅单包生成适配器，workspace 仅输出报告。建议先预览所有跳过项，不要自动放开旧路由权限。

## Installation

Dart SDK ^3.12.0. For the hosted release:

```sh
dart pub add dev:gx_legacy
```

## Usage

纯 Dart 迁移库，要求 SDK ^3.12.0；应用先执行 `gx migrate`。不含 CLI，不启动 Flutter、构建器或应用代码。

```dart
import 'dart:io';
import 'package:gx_legacy/gx_legacy.dart';

Future<void> main() async {
  await convertLegacy(Directory.current, dryRun: true);
  // 检查输出后，把 dryRun 改为 false 再运行。
}
```

预览只打印 JSON 计划；写入模式另存根目录 `gx_legacy_report.json`，列出源位置、候选页面、目标路径、跳过原因及计划文件。单包在有候选时新建 `lib/gx_modules/legacy/{module.yaml,services.dart,guards/legacy_review.dart,pages/legacy_*.dart}`；workspace 只扫描 apps 和 packages 并生成报告。不会修改入口、依赖、原页面、原路由或其 Guard。已有模块、报告冲突、输出目录链接等在写入时拒绝；重新转换前请自行备份并移走原输出，不要并发执行。

**所有包装路由默认拒绝访问**（模块级 `legacy_review` 返回 false，且 `external: false`）。有显式非空 guards 的声明直接跳过；无法静态判断全局守卫、授权服务、父级上下文、生命周期或业务权限。逐页移植并测试原访问策略、Provider 和初始化逻辑后才能开放；不要简单移除总开关。检查重名与路径，执行 `gx generate`、Flutter 分析及应用测试，再验证 GX 入口。报告不是构建成功证明。

## 识别边界

- 使用 analyzer 语法树而非符号解析，按唯一名称匹配；不执行 import 解析、运行时分支或可达性分析，未使用的代码也可能入选。检查原始声明和生成的转发参数。排除常见生成文件、GX 入口及模块目录。
- `MaterialApp(routes: {...})` 或唯一顶层 final/const 映射、类限定映射；只接受直接返回公开无参页面的箭头函数或单 return。跳过动态构建、带参调用、展开及 onGenerateRoute；不推断 `ModalRoute.settings.arguments`。
- 标准 AutoRoute、MaterialRoute、AdaptiveRoute、CupertinoRoute 的 `FooRoute.page` 与 `@RoutePage()` 的 FooPage/Screen/View 或显式 name。仅绝对路径字面量或一级唯一 const 引用。保留 URL 段，`/games/:articleId` 的占位符规范化为 `:article_id`，转发 `articleId: article_id`。未标注的具名简单参数若不对应占位符则推断为 query，审核时注意这可能不同于原本仅内部传递的参数。
- 支持 `String/int/bool` 具名参数、可空 query、`@PathParam`/`@QueryParam` 字面别名。跳过复杂类型、非空默认值、位置参数、可空 path、非 lower_snake_case 查询键、泛型或私有页面、part 文件、歧义、重名包装、重复模式、宿主保留 `/`、动态/嵌套/重定向/自定义路由。未识别的路由框架和自定义构建器不能保证枚举。已有 GX 路径按最近的 gx_manifest.json 检查，不能代替装配检查。

包验证：`dart pub get && dart analyze && dart test`。测试使用语法样例，不依赖 Flutter SDK。

See the **Example** tab for a standalone walkthrough.
