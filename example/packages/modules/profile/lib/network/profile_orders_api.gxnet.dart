// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import "profile_orders_api.dart" as source;

void registerProfileOrdersApi(GetIt locator) {
  if (locator.isRegistered<source.ProfileOrdersApi>()) return;
  locator.registerLazySingleton<source.ProfileOrdersApi>(() => source.ProfileOrdersApi(locator<Dio>()));
}
