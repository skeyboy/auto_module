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
      write('lib/guards/old.dart', '''
import 'package:gx_runtime/gx_runtime.dart';
class OldGuard { bool check(Map<String,dynamic> args)=>true; }
void registerGuard(GxRegistry registry,GxServices services) {
  registry.addGuard('old',OldGuard().check);
}
''');
      write('lib/guards/order.dart', '''
import 'package:gx_annotations/gx_annotations.dart';
class Session {}
@GxGuard(id:'orders', dependsOn:['auth'])
class OrderGuard {
  OrderGuard(this.session, {required this.code});
  final Session session;
  final int code;
  int calls=0;
  Future<bool> check(Map<String,dynamic> args) async {
    calls++;
    return code == 7;
  }
}
''');
      write('lib/user_detail.dart', '''
import 'guards/order.dart';
import 'package:gx_runtime/gx_runtime.dart';
import 'package:gx_annotations/gx_annotations.dart';
class UserVIPGuard implements GxRouteGuard {
  int calls=0;
  @override
  bool check(Map<String,dynamic> args) { calls++; return true; }
}
@GxRoute(module:'user',name:'detail',path:'/users/:id',guards:['auth',OrderGuard,UserVIPGuard])
class UserDetailPage {
  UserDetailPage({Object? key, required this.id, this.source});
  final int id;
  final String? source;
}
@GxAction(module:'user',name:'refresh',guards:['auth',OrderGuard])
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
      expect(rows.length, 4);
      expect(file('lib/guards/old.gx.json').existsSync(), isFalse);
      expect(rows['user_vip'], {
        'kind': 'guard',
        'id': 'user_vip',
        'target': 'UserVIPGuard',
        'dependsOn': [],
      });
      expect(rows['user.refresh']['guards'], ['auth', 'orders']);
      expect(jsonDecode(file('lib/guards/order.gx.json').readAsStringSync()), [
        {
          'kind': 'guard',
          'id': 'orders',
          'target': 'OrderGuard',
          'dependsOn': ['auth'],
        },
      ]);
      expect(rows['user.detail'], {
        'id': 'user.detail',
        'target': 'UserDetailPage',
        'path': '/users/:id',
        'pathParams': ['id'],
        'kind': 'route',
        'external': false,
        'guards': ['auth', 'orders', 'user_vip'],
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
import 'lib/guards/order.dart';
import 'lib/guards/order.gx.dart';
import 'lib/user_detail.gx.dart';
import 'lib/user_detail.dart';
import 'package:gx_runtime/gx_runtime.dart';
Future<void> main() async {
  final registry = GxRegistry();
  registry.addGuard('auth',(_)=>true);
  final services=GxServices();
  final existing=UserVIPGuard();
  services.register(existing);
  registerOrderGuard(registry,services);
  registerUserVIPGuard(registry,services);
  registerGxUserDetail(registry,services);
  if (services.locator.isRegistered<OrderGuard>()) throw StateError('not lazy');
  services.register(Session());
  services.register(7);
  final search=await registry.openPath('/search?status=active&tags=red%7Cblue') as SearchPage;
  if(search.page!=1||search.status!=Status.active||search.tags!.last!='blue')throw StateError('codec error');
  final page = await openUserDetail(registry,id:7) as UserDetailPage;
  if (page.id != 7 || page.source != null || await invokeUserRefresh(registry) != true || await registry.invoke('user.refresh') != true) throw StateError('adapter error');
  if (existing.calls!=1 || services.get<OrderGuard>().calls!=3) throw StateError('guard lifecycle');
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
      write('lib/bad.dart', '''
import 'package:gx_annotations/gx_annotations.dart';
class InvalidGuard { int check(Map<String,dynamic> args) => 1; }
@GxAction(module:'user',name:'bad',guards:['auth',InvalidGuard])
void bad() {}
''');
      expect(await run(build, failure: true), contains('invalid guard'));
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
