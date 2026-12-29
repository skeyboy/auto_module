// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:gx_runtime/gx_runtime.dart';
import "profile_approve.dart" as source;

void registerGxProfileApprove(GxRegistry registry, GxServices services) {
  registry.addAction(
    id: "profile.approve",
    guards: <String>["role_admin","order_access"],
    params: <String, String>{"id":"int"},
    handler: (Map<String, dynamic> args) => source.profileApprove(id: args["id"] as int),
  );
}

Future<Object?> invokeProfileApprove(GxRegistry registry, {required int id}) =>
    registry.invoke("profile.approve", args: <String, dynamic>{"id": id});
