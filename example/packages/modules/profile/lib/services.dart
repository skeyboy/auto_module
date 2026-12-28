import 'package:gx_runtime/gx_runtime.dart';
import 'package:injectable/injectable.dart';

@lazySingleton
class ProfileFeature {
  String get id => 'profile';
}

// Register implementations here, e.g. services.register<UserReader>(repo).
void installServices(GxServices services) {}
