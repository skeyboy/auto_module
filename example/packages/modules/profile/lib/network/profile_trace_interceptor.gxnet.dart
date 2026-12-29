// GENERATED CODE - DO NOT MODIFY BY HAND.
import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import "profile_trace_interceptor.dart" as source;
import "package:example_module_profile/services.dart" as dep0;

Interceptor createProfileTraceInterceptor(GetIt locator) {
  if (locator.isRegistered<source.ProfileTraceInterceptor>()) return locator<source.ProfileTraceInterceptor>();
  return source.ProfileTraceInterceptor(locator<dep0.ProfileFeature>());
}
