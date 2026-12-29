#!/bin/sh
set -eu
base=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
gx="$base/bin/gx"
work=$(mktemp -d "${PI_SCRATCH_DIR:-${TMPDIR:-/tmp}}/gx-release.XXXXXX")
echo "Fixture: $work"
cd "$work"
"$gx" create example_store --apps mobile,desktop
cd example_store
"$gx" add module catalog
"$gx" add module profile
"$gx" add page catalog.home --tab Home
"$gx" add page profile.account --tab Account --guard signed_in
"$gx" add page profile.login --login
"$gx" add page profile.order --path '/order/:id' --param id:int --guard permission_buy
"$gx" add action profile.refund --guard role_admin
"$gx" generate
"$gx" doctor --check
for target in mobile desktop; do
 mkdir -p apps/$target/test
 cat >apps/$target/test/gx_test.dart <<DART
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:example_store_contracts/example_store_contracts.dart';
import 'package:gx_routing/gx_routing.dart';
import 'package:example_store_module_profile/pages/order/profile_order.dart';
import 'package:example_store_${target}/gx_app.dart';
void main() {
  testWidgets('guarded tabs and cross-module continuation', (tester) async {
    final locator=GetIt.asNewInstance();
    final router=await bootstrapGx(container:locator);
    final session=locator<GxSession>();
    final nav=locator<ProfileNavigator>();
    await tester.pumpWidget(MaterialApp.router(routerConfig:router.gxConfig()));
    await tester.pumpAndSettle();
    expect(find.byType(router.desktop?NavigationRail:NavigationBar),findsOneWidget);
    expect(find.text('catalog.home'),findsOneWidget);
    await tester.tap(find.text('Account').first);
    await tester.pumpAndSettle();
    expect(find.text('profile.login'),findsOneWidget);
    session.signIn('u');
    await tester.pumpAndSettle();
    expect(find.text('profile.account'),findsOneWidget);
    expect(router.stack.length,1);
    session.signOut();
    await tester.pumpAndSettle();
    expect(find.text('catalog.home'),findsOneWidget);
    unawaited(nav.openOrder(id:42));
    await tester.pumpAndSettle();
    expect(find.text('profile.login'),findsOneWidget);
    session.signIn('u',permissions:{'buy'});
    await tester.pumpAndSettle();
    expect(tester.widget<ProfileOrderPage>(find.byType(ProfileOrderPage)).id,42);
    await expectLater(router.registry.invoke('profile.refund'),throwsStateError);
    session.updateGrants(roles:{'admin'},permissions:{});
    await tester.pumpAndSettle();
    expect(find.byType(ProfileOrderPage),findsNothing);
    expect(await router.registry.invoke('profile.refund'),'profile.refund');
  });
}
DART
 (cd apps/$target && flutter test --no-pub)
done
flutter analyze --no-pub
