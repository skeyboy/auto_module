import 'package:dio/dio.dart';
export 'package:dio/dio.dart';

/// Supplies the latest access token without prescribing how it is stored.
abstract interface class GxTokenSource {
  String? get accessToken;
}

/// Failure categories exposed by the network adapter.
enum GxFailureKind { timeout, cancelled, http, transport, decode }

/// A classified request failure. Its cause may include sensitive request details.
final class GxNetworkFailure implements Exception {
  const GxNetworkFailure(this.kind, this.cause, {this.statusCode});
  final GxFailureKind kind;
  final Object cause;
  final int? statusCode;

  @override
  String toString() => 'GxNetworkFailure($kind, status: $statusCode)';
}

/// Maps Dio and decoding failures while preserving unrelated exceptions.
Future<T> guardGxApi<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on DioException catch (error, stack) {
    final kind = switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.sendTimeout => GxFailureKind.timeout,
      DioExceptionType.cancel => GxFailureKind.cancelled,
      DioExceptionType.badResponse => GxFailureKind.http,
      _ when error.error is FormatException => GxFailureKind.decode,
      _ => GxFailureKind.transport,
    };
    Error.throwWithStackTrace(
      GxNetworkFailure(kind, error, statusCode: error.response?.statusCode),
      stack,
    );
  } on FormatException catch (error, stack) {
    Error.throwWithStackTrace(
      GxNetworkFailure(GxFailureKind.decode, error),
      stack,
    );
  }
}

/// Only inject credentials for the configured HTTPS origin, never arbitrary URLs.
Dio createGxDio({String baseUrl = '', String? Function()? readToken}) {
  final base = Uri.parse(baseUrl);
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        try {
          if (base.scheme == 'https' &&
              options.uri.scheme == 'https' &&
              options.uri.origin == base.origin &&
              options.extra['gx.auth'] != false &&
              !options.headers.keys.any(
                (key) => key.toLowerCase() == 'authorization',
              )) {
            final token = readToken?.call()?.trim();
            if (token != null && token.isNotEmpty) {
              options.headers['Authorization'] = 'Bearer $token';
              options.followRedirects = false;
            }
          }
        } catch (error, stack) {
          handler.reject(
            DioException(
              requestOptions: options,
              error: error,
              stackTrace: stack,
            ),
          );
          return;
        }
        handler.next(options);
      },
    ),
  );
  return dio;
}
