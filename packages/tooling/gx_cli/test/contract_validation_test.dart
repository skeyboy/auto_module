import 'dart:io';
import 'package:gx_cli/gx_cli.dart';
import 'package:test/test.dart';

void main() {
  test('doctor checks the second target before comparing host outputs', () async {
    final root = Directory.systemTemp.createTempSync('gx_validate_');
    addTearDown(() => root.deleteSync(recursive: true));
    void write(String path, String text) => File('${root.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
    write(
      'gx.yaml',
      'name: demo\nlayout: workspace\napps: [mobile, desktop]\n',
    );
    for (final app in ['mobile', 'desktop']) {
      final module = 'packages/modules/$app';
      write(
        '$module/module.yaml',
        'id: $app\ntargets: [$app]\nrequires: []\nprovides: []\nguards: []\n',
      );
      write('$module/lib/pages/item.dart', '');
      write('$module/lib/pages/item.gx.dart', '');
      write(
        '$module/lib/pages/item.gx.json',
        '[{"id":"$app.item","kind":"route","path":"/same","guards":["gate"],"params":{}}]',
      );
    }
    write(
      'packages/modules/mobile/lib/guards/gate.dart',
      "void registerGuard(r,s) => r.addGuard('gate', allow);",
    );
    await expectLater(
      runGx(['doctor', '--check'], root),
      throwsA(
        predicate(
          (e) => e.toString().contains('desktop: missing guards {gate}'),
        ),
      ),
    );
    expect(
      Directory('${root.path}/packages/gx_contracts').existsSync(),
      isFalse,
    );
  });
}
