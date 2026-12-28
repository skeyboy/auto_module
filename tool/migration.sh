#!/bin/sh
set -eu
base=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
gx="$base/bin/gx"
work=$(mktemp -d "${PI_SCRATCH_DIR:-${TMPDIR:-/tmp}}/gx-migrate.XXXXXX")
echo "Fixture: $work"
cd "$work"
flutter create --empty --no-pub --platforms macos existing_demo >/dev/null
cd existing_demo
cp lib/main.dart ../before.dart
cp pubspec.yaml ../before.yaml
"$gx" init --adopt --dry-run
cmp pubspec.yaml ../before.yaml
test ! -e gx.yaml
"$gx" migrate
"$gx" add module invoice
"$gx" add guard owner --module invoice
"$gx" add page invoice.detail --path '/invoice/:id' --param id:int --external
"$gx" add page invoice.private --guard owner
"$gx" generate
"$gx" migrate
cmp lib/main.dart ../before.dart
"$gx" doctor --check
mkdir -p test
cat >test/gx_test.dart <<'DART'
import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:get_it/get_it.dart';
import 'package:existing_demo/gx_app.dart';
import 'package:existing_demo/gx_routes.dart';
import 'package:existing_demo/gx_modules/invoice/services.dart';
void main() {
  testWidgets('existing project: DI, typed navigation and guard', (tester) async {
    final locator = GetIt.asNewInstance();
    final router = await bootstrapGx(container: locator);
    expect(locator<InvoiceFeature>().id, 'invoice');
    await tester.pumpWidget(MaterialApp.router(routerConfig: router.gxConfig()));
    await tester.pumpAndSettle();
    unawaited(router.push<void>(InvoiceDetailRoute(id: 12)));
    await tester.pumpAndSettle();
    expect(find.text('invoice.detail'), findsOneWidget);
    unawaited(router.push<void>(InvoicePrivateRoute()));
    await tester.pumpAndSettle();
    expect(find.text('invoice.private'), findsNothing);
    expect(find.text('invoice.detail'), findsOneWidget);
  });
}
DART
flutter analyze --no-pub
flutter test --no-pub
