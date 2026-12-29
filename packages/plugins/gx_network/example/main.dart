import 'package:gx_network/gx_network.dart';
import 'package:gx_network/retrofit.dart' as rest;

part 'main.g.dart';

class Item {
  const Item(this.name);
  final String name;

  factory Item.fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    if (name is! String) throw const FormatException('Missing item name');
    return Item(name);
  }

  Map<String, dynamic> toJson() => {'name': name};
}

@RestApi()
abstract class ItemApi {
  factory ItemApi(Dio dio) = _ItemApi;

  @GET('/items/{id}')
  @Extra({'gx.auth': false})
  @rest.Headers({'Accept': 'application/json'})
  Future<Item> item(@Path('id') int id, @Query('lang') String lang);

  @POST('/items')
  Future<Item> create(@Body() Item item);
}

Future<void> main() async {
  final dio = createGxDio(baseUrl: 'https://example.invalid');
  final uninstall = installGxInterceptors(dio, [
    InterceptorsWrapper(
      onRequest: (options, handler) {
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: options,
            statusCode: 200,
            data: options.data ?? {'name': 'Blue'},
          ),
        );
      },
    ),
  ]);
  try {
    final api = ItemApi(dio);
    final item = await guardGxApi(() => api.item(42, 'en'));
    final created = await guardGxApi(() => api.create(item));
    print(created.name); // Blue
  } on GxNetworkFailure catch (error) {
    print(error.kind);
  } finally {
    uninstall();
    dio.close();
  }
}
