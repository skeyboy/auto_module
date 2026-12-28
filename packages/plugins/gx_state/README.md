# gx_state

Share an existing Riverpod `ProviderContainer` between services and the Flutter widget tree without creating a second state store.

`GxStateScope` 不拥有容器；创建容器的一方应在组件卸载后调用 `dispose()`。默认情况下 GX 宿主和页面共享同一容器。

## Installation

Flutter SDK and Dart ^3.12.0. For the hosted release:

```sh
flutter pub add gx_state
```

## GX integration

Run `gx add state` and `gx generate`. Use `gxApp(router)` so descendants share the container registered in GetIt. If using an isolated locator, pass it to both `bootstrapGx` and `gxApp`. Do not dispose a container owned by another component.

## 可选：按模块隔离

每个宿主创建一个注册器，在挂载页面前配置；不改变 GetIt 的共享容器：

```dart
final modules = GxModuleContainerRegistry(shared: hostContainer);
modules.registerModuleContainer('audit', ProviderContainer(),
    ownership: GxContainerOwnership.owned);
final page = GxModuleStateScope(
    registry: modules, moduleId: 'audit', child: auditPage);
final auditContainer = modules.containerFor('audit'); // 供模块服务使用
```

未注册的模块回退到 `shared`，即使嵌套在另一个模块内也如此。隔离模块使用独立根容器，不要传共享容器的子容器；跨模块通过 `GxServices` 显式共享服务。空白 ID、首尾空格、重复 ID 或重复容器会被拒绝。

Scope 不销毁容器，也不监听注册变化。先卸载对应组件，再 `modules.unregisterModuleContainer('audit')` 或在全部卸载后 `modules.dispose()`。成功注册的 `owned` 由注册器在注销或关闭时销毁一次；默认 `borrowed` 和 `shared` 始终由外部所有者销毁。关闭后不能继续查找或注册。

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
