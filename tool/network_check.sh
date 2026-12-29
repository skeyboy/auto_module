#!/bin/sh
set -eu
base=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
gx="$base/bin/gx"
work=$(mktemp -d "${PI_SCRATCH_DIR:-${TMPDIR:-/tmp}}/gx-network.XXXXXX")
echo "Fixture: $work"
cd "$work"
"$gx" create net_demo --layout single
cd net_demo
if grep -Eq 'gx_network|retrofit' pubspec.yaml; then exit 1; fi
"$gx" add module shop
"$gx" add api shop.items --path /items
"$gx" add interceptor shop.trace --order 12
"$gx" add guard legacy --module shop
"$gx" add guard access --module shop --object --depends-on signed_in
"$gx" add page shop.detail --path '/items/:id' --param id:int --guard signed_in --guard-type access
"$gx" add page shop.about --flat --guard-type access
"$gx" add action shop.check --guard legacy
"$gx" generate
"$gx" doctor --check
for ext in dart gx.dart gx.json; do
  test -f "lib/modules/shop/pages/detail/shop_detail.$ext"
  test -f "lib/modules/shop/pages/shop_about.$ext"
done
mkdir -p test
cat >test/net_test.dart <<'DART'
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:gx_network/gx_network.dart';
import 'package:gx_routing/gx_routing.dart';
import 'package:net_demo/gx_app.dart';
import 'package:net_demo/modules/shop/network/shop_items_api.dart';
import 'package:net_demo/modules/shop/network/shop_trace_interceptor.dart';
void main() {
  test('single: generated Retrofit bindings and both kinds of guard',()async{
    final locator=GetIt.asNewInstance();addTearDown(locator.reset);
    final router=await bootstrapGx(container:locator);
    final dio=locator<Dio>();
    expect(dio.interceptors.whereType<ShopTraceInterceptor>(), hasLength(1));
    dio.options.baseUrl='https://shop.example.invalid';
    dio.interceptors.add(InterceptorsWrapper(onRequest:(options,handler){
      expect(options.uri.path,'/items/42');
      expect(options.uri.queryParameters['source'],'fixture');
      handler.resolve(Response<Map<String,dynamic>>(requestOptions:options,data:{'id':42},statusCode:200));
    }));
    final api=locator<ShopItemsApi>();
    expect((await api.getById(42,source:'fixture')).id,42);
    await expectLater(router.registry.openPath('/items/42'),throwsA(isA<GxLoginRequired>()));
    locator<GxSession>().signIn('u');
    await expectLater(router.registry.openPath('/items/42'),throwsStateError);
    await expectLater(router.registry.invoke('shop.check'),throwsStateError);
  });
}
DART
flutter analyze --no-pub
flutter test --no-pub
