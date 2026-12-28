import 'package:gx_runtime/gx_runtime.dart';
import 'package:gx_routing/gx_routing.dart';

void registerGuard(GxRegistry registry, GxServices services) {
  registry.addGuard('refresh_allowed', (args) async {
    // Only the example's simulated identity has a local catalog.
    return services.get<GxSession>().userId == 'demo';
  }, dependsOn: ["signed_in"]);
}
