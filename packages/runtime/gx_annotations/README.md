# gx_annotations

Describe a page constructor or a top-level action with constant Dart annotations. The annotations alone do not register a route or require Flutter.

将声明放在 `lib/` 中，构建时添加 `gx_builder`、`build_runner`，生成代码还依赖 `gx_runtime`。下方演示纯 Dart 声明；在 GX Flutter 模块中还需与 AutoRoute 注解配合。

## Installation

Dart SDK ^3.12.0. For the hosted release:

```sh
dart pub add gx_annotations
```

## Usage

纯 Dart 常量注解，无 Flutter 或运行时依赖。业务包将本包加入 dependencies，并将 gx_builder 和 build_runner 加入 dev_dependencies。

```dart
import 'package:gx_annotations/gx_annotations.dart';

@GxRoute(module: 'user', name: 'detail', path: '/users/:id', guards: ['auth'])
class UserDetailPage {
  UserDetailPage({required this.id, this.source});
  final int id;
  final String? source;
}

@GxAction(module: 'user', name: 'refresh', guards: ['auth'])
Future<bool> refresh({bool force = false}) async => force;
```

路由默认 external=false；两种注解默认 guards 为空。仅公开页面类的无名构造函数及公开顶层函数可作为入口。运行 `dart run build_runner build` 生成独立适配器。

See the **Example** tab for a standalone walkthrough.

## Typed guards

```dart
@GxGuard(id: 'positive_id', dependsOn: ['signed_in'])
class PositiveIdGuard {
  bool check(Map<String, dynamic> args) => (args['id'] as int) > 0;
}

@GxRoute(module: 'user', name: 'detail', path: '/users/:id',
    guards: ['signed_in', PositiveIdGuard])
class GuardedDetailPage {
  const GuardedDetailPage({required this.id});
  final int id;
}
```

Pass a Dart type, not a constructed instance. Strings remain IDs. Code inspecting the raw annotation should now accept `List<Object>`; the generated manifest still contains string IDs.
