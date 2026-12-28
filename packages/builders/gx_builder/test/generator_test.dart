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
name: fixture
environment:
  sdk: ^3.12.0
dependencies:
  gx_runtime:
    path: ${Directory.current.parent.parent.path}/runtime/gx_runtime
  gx_annotations:
    path: ${Directory.current.parent.parent.path}/runtime/gx_annotations
dev_dependencies:
  gx_builder:
    path: ${Directory.current.path}
  build_runner: ^2.16.0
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
enum Status {active, hidden}
@GxRoute(module:'user',name:'search',path:'/search',separators:{'tags':'|'})
class SearchPage {
 SearchPage({this.status,this.tags,this.page=1});
 final Status? status;
 final List<String>? tags;
 final int page;
}
''');
      await run(['pub', 'get', '--offline']);
      const build = ['run', 'build_runner', 'build'];
      await run(build);
      final data = jsonDecode(
        file('lib/user_detail.gx.json').readAsStringSync(),
      );
      final rows = {for (final item in data as List) item['id']: item};
      expect(rows.length, 3);
      expect(rows['user.detail'], {
        'id': 'user.detail',
        'target': 'UserDetailPage',
        'path': '/users/:id',
        'pathParams': ['id'],
        'kind': 'route',
        'external': false,
        'guards': ['auth'],
        'params': {'id': 'int', 'source': 'String?'},
        'required': ['id'],
      });
      expect(rows['user.refresh']['id'], 'user.refresh');
      expect(rows['user.refresh']['target'], 'refresh');
      expect(rows['user.refresh']['defaults'], {'force': true});
      expect(rows['user.search']['adapter'], 'user_detail.gx.dart');
      expect(rows['user.search']['enums'], {
        'status': ['active', 'hidden'],
      });
      final outputSource = file('lib/user_detail.gx.dart').readAsStringSync();
      expect(outputSource, '${outputSource.trimRight()}\n');
      expect(file('lib/gx_runtime.gx.dart').existsSync(), isFalse);
      write('check.dart', '''
import 'lib/user_detail.gx.dart';
import 'lib/user_detail.dart';
import 'package:gx_runtime/gx_runtime.dart';
Future<void> main() async {
  final registry = GxRegistry();
  registry.addGuard('auth',(_)=>true);
  registerGxUserDetail(registry,GxServices());
  final search=await registry.openPath('/search?status=active&tags=red%7Cblue') as SearchPage;
  if(search.page!=1||search.status!=Status.active||search.tags!.last!='blue')throw StateError('codec error');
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
