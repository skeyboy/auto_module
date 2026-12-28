// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:gx_runtime/gx_runtime.dart';
import "profile_filter.dart" as source;

void registerGxProfileFilter(GxRegistry registry, GxServices services) {
  registry.addRoute(
    id: "profile.filter",
    path: "/orders/filter", external: true,
    guards: <String>[],
    params: <String, String>{"status":"OrderStatus?","page":"int","tags":"List<String>?"},
    options: const GxParameters(defaults: {"page":1}, separators: {"tags":"|"}, enums: {"status": source.OrderStatus.values}),
    handler: (Map<String, dynamic> args) => source.ProfileFilterPage(status: args["status"] as source.OrderStatus?, page: args.containsKey("page") ? args["page"] as int : 1, tags: args["tags"] as List<String>?),
  );
}

source.ProfileFilterPage createProfileFilterPage(Map<String,dynamic> args) => source.ProfileFilterPage(status: args["status"] as source.OrderStatus?, page: args.containsKey("page") ? args["page"] as int : 1, tags: args["tags"] as List<String>?);
source.OrderStatus decodeProfileFilterPageStatus(String value) => source.OrderStatus.values.byName(value);
Future<Object?> openProfileFilter(GxRegistry registry, {source.OrderStatus? status, int page = 1, List<String>? tags}) =>
    registry.open("profile.filter", args: <String, dynamic>{"status": status, "page": page, "tags": tags});
