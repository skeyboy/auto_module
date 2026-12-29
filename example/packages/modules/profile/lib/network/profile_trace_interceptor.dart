import 'package:gx_network/gx_network.dart';

import '../services.dart';

@GxInterceptor(order: 10)
class ProfileTraceInterceptor extends Interceptor {
  ProfileTraceInterceptor(this.feature);
  final ProfileFeature feature;
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.extra['gx.demo'] == true) {
      options.headers['X-GX-Feature'] = feature.id;
    }
    handler.next(options);
  }
}
