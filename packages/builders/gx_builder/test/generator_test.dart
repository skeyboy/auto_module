import 'dart:convert';
import 'dart:io';
import 'package:test/test.dart';

void main() {
  test(
    'real build_runner generates a standalone adapter and rejects unsupported types',
    () async {
      final temp = Directory.systemTemp.createTempSync('gx_fixture_');
      addTearDown(() => temp.deleteSync(recursive: true));
      File file(String path) => File('${temp.path}/$path');
      void write(String path, String data) => file(path)
        ..createSync(recursive: true)
        ..writeAsStringSync(data);
      Future<String> run(List<String> args, {bool failure = false}) async {
        final result = await Process.run(
          Platform.resolvedExecutable,
          args,
          workingDirectory: temp.path,
        );
        final output = '${result.stdout}\n${result.stderr}';
        expect(result.exitCode, failure ? isNot(0) : 0, reason: output);
        return output;
      }

      write('pubspec.yaml', '''
name: gx_runtime
environment:
  sdk: ^3.12.0
dependencies:
  gx_annotations:
    path: ${Directory.current.parent.parent.path}/runtime/gx_annotations
dev_dependencies:
  gx_builder:
    path: ${Directory.current.path}
  build_runner: ^2.16.0
''');
      write('lib/gx_runtime.dart', '''
class GxServices {}
typedef Handler = Object? Function(Map<String,dynamic>);
class GxRegistry {
  late Handler route, action;
  void addRoute({required String id, required String path, required bool external, required List<String> guards, required Map<String,String> params, required Handler handler}) { route = handler; }
  void addAction({required String id, required List<String> guards, required Map<String,String> params, required Handler handler}) { action = handler; }
  Future<Object?> open(String id,{Map<String,dynamic> args=const {}}) async => route(args);
  Future<Object?> invoke(String id,{Map<String,dynamic> args=const {}}) async => action(args);
}
''');
      write('lib/user_detail.dart', '''
import 'package:gx_annotations/gx_annotations.dart';
@GxRoute(module:'user',name:'detail',path:'/users/:id',guards:['auth'])
class UserDetailPage {
  UserDetailPage({Object? key, required this.id, this.source});
  final int id;
  final String? source;
}
@GxAction(module:'user',name:'refresh',guards:['auth'])
Future<bool> refresh({bool force=true}) async => force;
''');
      await run(['pub', 'get', '--offline']);
      const build = ['run', 'build_runner', 'build'];
      await run(build);
      final data = jsonDecode(
        file('lib/user_detail.gx.json').readAsStringSync(),
      );
      expect(data[0], {
        'id': 'user.detail',
        'target': 'UserDetailPage',
        'path': '/users/:id',
        'kind': 'route',
        'external': false,
        'guards': ['auth'],
        'params': {'id': 'int', 'source': 'String?'},
        'required': ['id'],
      });
      expect(data[1]['id'], 'user.refresh');
      expect(data[1]['target'], 'refresh');
      final outputSource = file('lib/user_detail.gx.dart').readAsStringSync();
      expect(outputSource, '${outputSource.trimRight()}\n');
      expect(file('lib/gx_runtime.gx.dart').existsSync(), isFalse);
      write('check.dart', '''
import 'lib/user_detail.gx.dart';
import 'lib/user_detail.dart';
import 'package:gx_runtime/gx_runtime.dart';
Future<void> main() async {
  final registry = GxRegistry();
  registerGxUserDetail(registry,GxServices());
  final page = await openUserDetail(registry,id:7) as UserDetailPage;
  if (page.id != 7 || page.source != null || await invokeUserRefresh(registry) != true || await registry.invoke('user.refresh') != true) throw StateError('adapter error');
}
''');
      await run(['check.dart']);
      write('lib/bad.dart', '''
import 'package:gx_annotations/gx_annotations.dart';
@GxAction(module:'user',name:'bad')
void bad({required double value}) {}
''');
      expect(
        await run(build, failure: true),
        contains('unsupported parameter value'),
      );
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
