import 'package:dio/dio.dart' hide Headers;
import 'package:retrofit/retrofit.dart';

part 'profile_orders_api.g.dart';

class OrderResponse {
  const OrderResponse(this.id, this.source, this.feature, this.approved);
  final int id;
  final String? source;
  final String feature;
  final bool approved;

  factory OrderResponse.fromJson(Map<String, dynamic> json) {
    if (json case {
      'id': final int id,
      'source': final String? source,
      'feature': final String feature,
      'approved': final bool approved,
    }) {
      return OrderResponse(id, source, feature, approved);
    }
    throw const FormatException('Invalid order payload');
  }
}

@RestApi(baseUrl: 'https://orders.example.invalid')
abstract class ProfileOrdersApi {
  factory ProfileOrdersApi(Dio dio, {String? baseUrl}) = _ProfileOrdersApi;

  @Extra({'gx.demo': true, 'gx.auth': false})
  @GET('/orders/{id}')
  Future<OrderResponse> getById(
    @Path('id') int id, {
    @Query('source') String? source,
  });

  @Extra({'gx.demo': true, 'gx.auth': false})
  @POST('/orders/{id}/approve')
  Future<OrderResponse> approve(
    @Path('id') int id,
    @Body() Map<String, dynamic> body,
  );
}
