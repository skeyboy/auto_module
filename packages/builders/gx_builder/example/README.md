# Generate and invoke an action

In a Dart package with `gx_annotations` and `gx_runtime` dependencies and `gx_builder` and `build_runner` dev dependencies, create `lib/items.dart`:

```dart
import 'package:gx_annotations/gx_annotations.dart';

@GxAction(module: 'shop', name: 'label')
String label({required int id}) => 'Item #$id';
```

Run `dart run build_runner build`. Use the generated adapter from `lib/main.dart`:

```dart
import 'package:gx_runtime/gx_runtime.dart';
import 'items.gx.dart';

Future<void> main() async {
  final registry = GxRegistry();
  registerGxItems(registry, GxServices());
  print(await invokeShopLabel(registry, id: 42)); // Item #42
}
```

Run `dart run lib/main.dart`. Do not add a `part` directive or edit `items.gx.dart`.
