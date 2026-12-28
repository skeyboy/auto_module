import 'package:gx_runtime/gx_runtime.dart';

Future<void> main() async {
  final registry = GxRegistry();
  registry.addGuard('positive', (args) => (args['id'] as int) > 0);
  registry.addRoute(
    id: 'shop.item',
    path: '/shop/:id',
    external: true,
    guards: ['positive'],
    params: {'id': 'int'},
    handler: (args) => args['id'],
  );
  print(await registry.openPath('/shop/42', external: true)); // 42
  try {
    await registry.open('shop.item', args: {'id': 0});
  } on StateError catch (error) {
    print(error.message); // Guard denied: shop.item
  }
}
