# gx_state

Share an existing Riverpod `ProviderContainer` between services and the Flutter widget tree without creating a second state store.

`GxStateScope` 不拥有容器；创建容器的一方应在组件卸载后调用 `dispose()`。GX 宿主和页面必须使用同一容器。

## Installation

Flutter SDK and Dart ^3.12.0. For the hosted release:

```sh
flutter pub add gx_state
```

## GX integration

Run `gx add state` and `gx generate`. Use `gxApp(router)` so descendants share the container registered in GetIt. If using an isolated locator, pass it to both `bootstrapGx` and `gxApp`. Do not dispose a container owned by another component.

## Example

```dart
import 'package:flutter/widgets.dart';
import 'package:gx_state/gx_state.dart';

final greeting = Provider<String>((ref) => 'One shared container');
void main() => runApp(const StateDemo());

class StateDemo extends StatefulWidget {
  const StateDemo({super.key});
  @override
  State<StateDemo> createState() => _StateDemoState();
}

class _StateDemoState extends State<StateDemo> {
  final container = ProviderContainer();
  @override
  void dispose() {
    container.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GxStateScope(
    container: container,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: Consumer(builder: (_, ref, child) => Text(ref.watch(greeting))),
      ),
    ),
  );
}
```
