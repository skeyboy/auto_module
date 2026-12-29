// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import "profile_fixture_interceptor.dart" as source;

Interceptor createProfileFixtureInterceptor(GetIt locator) {
  if (locator.isRegistered<source.ProfileFixtureInterceptor>()) return locator<source.ProfileFixtureInterceptor>();
  return source.ProfileFixtureInterceptor();
}
