#!/bin/sh
set -eu
base=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
gx="$base/bin/gx"
work=$(mktemp -d "${PI_SCRATCH_DIR:-${TMPDIR:-/tmp}}/gx-parameters.XXXXXX")
echo "Fixture: $work"
cd "$work"
"$gx" create param_demo --layout single
cd param_demo
"$gx" add module shop
"$gx" add page shop.filter --query page:int=1 --query 'tags:List<String>?' --separator 'tags=|'
"$gx" add action shop.reset --param force:bool=true
# Exercise an actual domain enum, not a generated stand-in for one.
python3 - <<'PY'
from pathlib import Path
service=Path('lib/modules/shop/services.dart');source=service.read_text();assert 'installServices(GxServices services) {}' in source
service.write_text(source.replace('installServices(GxServices services) {}',"installServices(GxServices services) { if(services.locator.isRegistered<int>()) throw StateError('installer'); }"))
p=Path('lib/modules/shop/pages/filter/shop_filter.dart');s=p.read_text();assert 'super.key' in s
s=s.replace('@RoutePage()', 'enum Status { draft, active }\n@RoutePage()').replace('super.key,',"super.key, @QueryParam('status') this.status,").replace('  @override','  final Status? status;\n  @override');p.write_text(s)
PY
"$gx" generate
"$gx" doctor --check
mkdir -p test
cat >test/parameters_test.dart <<'DART'
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:param_demo/gx_app.dart';
import 'package:param_demo/modules/shop/pages/filter/shop_filter.dart';
import 'package:param_demo_contracts/param_demo_contracts.dart';
void main(){
  test('failed module installation can retry in the host container',() async {
    final locator=GetIt.asNewInstance();
    locator.registerSingleton<int>(7);
    await expectLater(bootstrapGx(container:locator), throwsA(isA<StateError>().having((e)=>e.message, 'message', 'installer')));
    expect(locator<int>(),7);
    expect(locator.isRegistered<ShopNavigator>(),isFalse);
    await locator.unregister<int>();
    await bootstrapGx(container:locator);
    expect(locator.isRegistered<ShopNavigator>(),isTrue);
    await locator.reset();
  });
  testWidgets('URL and contract navigation decode the same types',(tester)async{
    final router=await bootstrapGx();
    await tester.pumpWidget(gxApp(router));
    await tester.pumpAndSettle();
    expect(await router.registry.invoke('shop.reset'),'shop.reset');
    unawaited(router.pushPath<void>('/shop/filter?tags=a%7Cb&status=active'));
    await tester.pumpAndSettle();
    ShopFilterPage page()=>tester.widget<ShopFilterPage>(find.byType(ShopFilterPage));
    expect(page().status,Status.active);expect(page().page,1);expect(page().tags,['a','b']);
    await router.maybePop();await tester.pumpAndSettle();
    unawaited(GetIt.I<ShopNavigator>().openFilter(status:ShopFilterStatusValue.draft,tags:['one','two'],page:3));
    await tester.pumpAndSettle();
    expect(page().status,Status.draft);expect(page().page,3);expect(page().tags,['one','two']);
  });
}
DART
flutter analyze --no-pub
flutter test --no-pub
