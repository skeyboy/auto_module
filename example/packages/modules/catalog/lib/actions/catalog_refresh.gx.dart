// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:gx_runtime/gx_runtime.dart';
import "catalog_refresh.dart" as source;

void registerGxCatalogRefresh(GxRegistry registry, GxServices services) {
  registry.addAction(
    id: "catalog.refresh",
    guards: <String>["refresh_allowed"],
    params: <String, String>{},
    handler: (Map<String, dynamic> args) => source.catalogRefresh(),
  );
}

Future<Object?> invokeCatalogRefresh(GxRegistry registry) =>
    registry.invoke("catalog.refresh", args: <String, dynamic>{});
