import 'package:gx_annotations/gx_annotations.dart';
import 'package:gx_runtime/gx_runtime.dart';

import 'package:gx_routing/gx_routing.dart';

@GxGuard(id: 'order_access', dependsOn: ["signed_in"])
class OrderAccessGuard implements GxRouteGuard {
  OrderAccessGuard(this.session);
  final GxSession session;
  @override
  bool check(Map<String, dynamic> args) =>
      session.signedIn && args['id'] is int && (args['id'] as int) > 0;
}
