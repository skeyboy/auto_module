// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:gx_runtime/gx_runtime.dart';
import "order_access.dart" as source;

void registerOrderAccessGuard(GxRegistry registry, GxServices services) {
  final locator = services.locator;
  registry.addGuard("order_access", (args) {
    if (!locator.isRegistered<source.OrderAccessGuard>()) {
      services.register<source.OrderAccessGuard>(source.OrderAccessGuard(locator.get()));
    }
    return locator.get<source.OrderAccessGuard>().check(args);
  }, dependsOn: const <String>["signed_in"]);
}
