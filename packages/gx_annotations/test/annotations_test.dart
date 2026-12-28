import 'package:gx_annotations/gx_annotations.dart';
import 'package:test/test.dart';

void main() {
  test('routes default to internal, guards are opt-in', () {
    const route = GxRoute(module: 'user', name: 'detail', path: '/users/:id');
    const action = GxAction(module: 'user', name: 'refresh');
    expect(route.external, isFalse);
    expect(route.guards, isEmpty);
    expect(action.guards, isEmpty);
  });
}
