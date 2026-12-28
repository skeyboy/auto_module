// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:gx_runtime/gx_runtime.dart';
import "catalog_home.dart" as source;

void registerGxCatalogHome(GxRegistry registry, GxServices services) {
  registry.addRoute(
    id: "catalog.home",
    path: "/catalog/home", external: false,
    guards: <String>[],
    params: <String, String>{},
    handler: (Map<String, dynamic> args) => source.CatalogHomePage(),
  );
}

Future<Object?> openCatalogHome(GxRegistry registry) =>
    registry.open("catalog.home", args: <String, dynamic>{});
