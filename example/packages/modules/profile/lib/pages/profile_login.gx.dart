// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:gx_runtime/gx_runtime.dart';
import "profile_login.dart" as source;

void registerGxProfileLogin(GxRegistry registry, GxServices services) {
  registry.addRoute(
    id: "profile.login",
    path: "/profile/login", external: false,
    guards: <String>[],
    params: <String, String>{},
    handler: (Map<String, dynamic> args) => source.ProfileLoginPage(),
  );
}

Future<Object?> openProfileLogin(GxRegistry registry) =>
    registry.open("profile.login", args: <String, dynamic>{});
