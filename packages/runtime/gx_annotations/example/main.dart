import 'package:gx_annotations/gx_annotations.dart';

@GxRoute(module: 'catalog', name: 'item', path: '/items/:id')
class ItemPage {
  ItemPage({required this.id, this.source});
  final int id;
  final String? source;
}

@GxAction(module: 'catalog', name: 'label')
String itemLabel({required int id}) => 'Item #$id';

void main() {
  final item = ItemPage(id: 42);
  print(itemLabel(id: item.id)); // Item #42
}
