import 'package:gx_network/gx_network.dart';

@GxInterceptor(order: 100)
class ProfileFixtureInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.extra['gx.demo'] != true) {
      handler.next(options);
      return;
    }
    final uri = options.uri;
    final match = RegExp(r'^/orders/(\d+)(/approve)?$').firstMatch(uri.path);
    final approval = match?.group(2) != null;
    final valid =
        uri.host == 'orders.example.invalid' &&
        match != null &&
        options.headers['X-GX-Feature'] == 'profile' &&
        (approval
            ? options.method == 'POST' &&
                  options.data is Map &&
                  options.data['approved'] == true
            : options.method == 'GET');
    if (!valid) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: 'Unexpected demo route or interceptor order',
        ),
      );
      return;
    }
    handler.resolve(
      Response<Map<String, dynamic>>(
        requestOptions: options,
        statusCode: 200,
        data: {
          'id': int.parse(match.group(1)!),
          'source': uri.queryParameters['source'],
          'approved': approval,
          'feature': options.headers['X-GX-Feature'],
        },
      ),
    );
  }
}
