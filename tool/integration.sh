#!/bin/sh
# End-to-end verification against newly scaffolded projects.
set -eu
base=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
gx="$base/bin/gx"
work=$(mktemp -d "${PI_SCRATCH_DIR:-${TMPDIR:-/tmp}}/gx-integration.XXXXXX")
echo "Fixtures: $work"
cd "$work"
"$gx" create demo_shop --apps mobile,desktop
cd demo_shop
"$gx" add module auth --provides session
"$gx" add guard auth --module auth
"$gx" add module user --requires session --base /users
"$gx" add page user.detail --path '/users/:id' --param id:int --query 'source:String?' --external
"$gx" add action user.refresh --guard auth
"$gx" add module admin --targets desktop --guard auth
"$gx" add page admin.dashboard --flat
"$gx" generate
"$gx" doctor --check
for ext in dart gx.dart gx.json; do
  test -f "packages/modules/user/lib/pages/detail/user_detail.$ext"
  test -f "packages/modules/admin/lib/pages/admin_dashboard.$ext"
done
! grep -q 'admin' apps/mobile/pubspec.yaml || exit 1
grep -q 'admin.dashboard' apps/desktop/gx_manifest.json
cp apps/mobile/gx_manifest.json "$work/baseline.json"
"$gx" generate
cmp "$work/baseline.json" apps/mobile/gx_manifest.json
mkdir -p apps/mobile/test
cat >apps/mobile/test/navigation_test.dart <<'DART'
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:auto_route/auto_route.dart';
import 'package:demo_shop_module_user/services.dart';
import 'package:demo_shop_mobile/gx_app.dart';
import 'package:demo_shop_module_user/pages/detail/user_detail.dart';
void main() {
  test('URL, arguments, auth and target isolation', () async {
    final router = await bootstrapGx();
    final routes = router.registry;
    expect(GetIt.I<UserFeature>().id, 'user');
    expect(GetIt.I<RootStackRouter>(), same(router));
    expect(router.routes.any((r) => r.path == '/users/:id'), isTrue);
    final page = await routes.openPath('/users/42?source=home', external: true) as UserDetailPage;
    expect(page.id, 42);
    expect(page.source, 'home');
    await expectLater(routes.invoke('user.refresh'), throwsA(anything));
    await expectLater(routes.open('admin.dashboard'), throwsA(anything));
  });
}
DART
(cd apps/mobile && flutter test --no-pub)
flutter analyze --no-pub
python3 "$base/tool/mcp_smoke.py" "$PWD"
cd "$work"
"$gx" create demo_single --layout single
cd demo_single
"$gx" add module news
"$gx" add page news.list
"$gx" add action news.refresh
"$gx" generate
"$gx" doctor --check
flutter analyze --no-pub
