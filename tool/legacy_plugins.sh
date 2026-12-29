#!/bin/sh
set -eu
base=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
gx="$base/bin/gx"
work=$(mktemp -d "${PI_SCRATCH_DIR:-${TMPDIR:-/tmp}}/gx-legacy.XXXXXX")
echo "Fixture: $work"
cd "$work"
flutter create --empty --no-pub --platforms macos old_shop >/dev/null
cd old_shop
cat >lib/main.dart <<'DART'
import 'package:material_ui/material_ui.dart';
void main()=>runApp(const Original());
class Original extends StatelessWidget {
  const Original({super.key});
  @override
  Widget build(BuildContext context)=>MaterialApp(home:const Text('Hello'),routes:{'/details':(_)=>const DetailsPage()});
}
class DetailsPage extends StatelessWidget {
  const DetailsPage({super.key});
  @override
  Widget build(BuildContext context)=>const Text('preserved');
}
DART
cp lib/main.dart ../before.dart
"$gx" migrate
"$gx" convert --dry-run
test ! -e gx_legacy_report.json
"$gx" convert
cmp ../before.dart lib/main.dart
for plugin in state l10n network; do "$gx" add "$plugin"; done
"$gx" generate
"$gx" doctor --check
mkdir -p test
cat >test/plugins_test.dart <<'DART'
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:old_shop/gx_app.dart';
import 'package:gx_l10n/gx_l10n.dart';
import 'package:gx_network/gx_network.dart';
import 'package:gx_state/gx_state.dart';
import 'package:get_it/get_it.dart';
void main(){
 testWidgets('plugins and legacy wrapper', (tester)async{
  final locator=GetIt.asNewInstance();
  final router=await bootstrapGx(container:locator);
  expect(locator<Dio>(),isA<Dio>());
  expect(router.registry.resolvePath('/details').id,'legacy.details');
  await expectLater(router.registry.openPath('/details'),throwsStateError);
  locator<GxLocale>().value=const Locale('zh');
  await tester.pumpWidget(gxApp(router,container:locator));
  await tester.pumpAndSettle();
  final context=tester.element(find.byType(Scaffold).first);
  expect(GxL10n.of(context).retry,'重试');
  expect(ProviderScope.containerOf(context,listen:false),same(locator<ProviderContainer>()));
 });
}
DART
flutter analyze --no-pub
flutter test --no-pub
cp lib/gx_routes.dart ../routes.dart
cp gx_manifest.json ../manifest.json
"$gx" add page legacy.conflict --flat --path /details
if "$gx" generate; then exit 1; fi
cmp ../routes.dart lib/gx_routes.dart
cmp ../manifest.json gx_manifest.json
test ! -e lib/gx_modules/legacy/pages/legacy_conflict.gx.dart
test -e lib/gx_modules/legacy/pages/legacy_conflict.dart
