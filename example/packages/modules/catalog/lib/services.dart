import 'package:gx_routing/gx_routing.dart';
import 'package:gx_state/gx_state.dart';
import 'package:gx_runtime/gx_runtime.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class CatalogFeature {
  String get id => 'catalog';
}

void installServices(GxServices services) {
  services.get<GxSession>().registerReplayPolicy(
    'catalog.refresh',
    ActionReplayPolicy.onceAfterConfirmation,
  );
  services.get<GxModuleContainerRegistry>().registerModuleContainer(
    'catalog',
    ProviderContainer(),
    ownership: GxContainerOwnership.owned,
  );
}
