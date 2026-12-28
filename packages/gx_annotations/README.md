# gx_annotations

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

路由默认 external=false；两种注解默认 guards 为空。仅公开页面类的无名构造函数及公开顶层函数可作为入口。详见相邻 gx_builder 包。
