// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:gx_runtime/gx_runtime.dart';
import "profile_account.dart" as source;

void registerGxProfileAccount(GxRegistry registry, GxServices services) {
  registry.addRoute(
    id: "profile.account",
    path: "/profile/account", external: false,
    guards: <String>["signed_in"],
    params: <String, String>{},
    handler: (Map<String, dynamic> args) => source.ProfileAccountPage(),
  );
}

Future<Object?> openProfileAccount(GxRegistry registry) =>
    registry.open("profile.account", args: <String, dynamic>{});
