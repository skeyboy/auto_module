// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:gx_runtime/gx_runtime.dart';
import "profile_order.dart" as source;

void registerGxProfileOrder(GxRegistry registry, GxServices services) {
  registry.addRoute(
    id: "profile.order",
    path: "/orders/:id", external: true,
    guards: <String>["signed_in","order_access"],
    params: <String, String>{"id":"int","source":"String?"},
    handler: (Map<String, dynamic> args) => source.ProfileOrderPage(id: args["id"] as int, source: args["source"] as String?),
  );
}

Future<Object?> openProfileOrder(GxRegistry registry, {required int id, String? source}) =>
    registry.open("profile.order", args: <String, dynamic>{"id": id, "source": source});
