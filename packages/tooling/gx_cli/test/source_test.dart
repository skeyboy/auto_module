import 'dart:io';
import 'package:gx_cli/gx_cli.dart';
import 'package:yaml/yaml.dart';
import 'package:test/test.dart';

void main() {
  test(
    'hosted templates only expose app dependencies and dev-only builder',
    () {
      const src = PackageSource.hosted();
      final yaml = loadYaml(
        'dependencies:\n${src.dependencies('/app', builder: true)}',
      );
      expect(yaml['dependencies']['gx_runtime'], '^$gxVersion');
      expect(yaml['dependencies']['gx_annotations'], '^$gxVersion');
      expect(yaml['dependencies']['gx_builder'], isNull);
      expect(yaml['dev_dependencies']['gx_builder'], '^$gxVersion');
      expect(src.spec('/app', 'gx_network'), '^$gxVersion');
      expect(() => src.spec('/app', 'gx_cli'), throwsArgumentError);
      expect(
        src.dependencies('/app', builder: false),
        isNot(contains('path:')),
      );
    },
  );
  test(
    'checkout finds groups and migrates only a matching old dependency',
    () async {
      final source = await PackageSource.resolve();
      expect(source.mode, 'local');
      final dir = Directory.systemTemp.createTempSync('gx_source_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/pubspec.yaml');
      file.writeAsStringSync(
        'dependencies:\n  gx_runtime:\n    path: ${source.root}/gx_runtime\n  gx_network:\n    path: ../custom/gx_network\n',
      );
      source.ensure(dir.path, 'gx_runtime');
      expect(
        readMap(file.path)['dependencies']['gx_runtime']['path'],
        endsWith('runtime/gx_runtime'),
      );
      expect(() => source.ensure(dir.path, 'gx_network'), throwsStateError);
      for (final name in appPackageGroups.keys) {
        expect(source.spec(dir.path, name), isA<Map>());
      }
    },
  );
}
