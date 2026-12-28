// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:gx_runtime/gx_runtime.dart';
import "catalog_lab.dart" as source;

void registerGxCatalogLab(GxRegistry registry, GxServices services) {
  registry.addRoute(
    id: "catalog.lab",
    path: "/catalog/lab", external: false,
    guards: <String>[],
    params: <String, String>{},
    handler: (Map<String, dynamic> args) => source.CatalogLabPage(),
  );
}

Future<Object?> openCatalogLab(GxRegistry registry) =>
    registry.open("catalog.lab", args: <String, dynamic>{});
