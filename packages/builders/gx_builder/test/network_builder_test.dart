import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

void main() {
  test(
    'build_runner: Retrofit, interceptor DI, host overrides and validation',
    () async {
      final temp = Directory.systemTemp.createTempSync('gx_network_fixture_');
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
  dio: ^5.9.0
  get_it: ^9.0.0
  retrofit: ^4.10.0
  gx_network:
    path: gx_network
dev_dependencies:
  gx_builder:
    path: ${Directory.current.path}
  retrofit_generator: ^10.3.4
  build_runner: ^2.16.0
''');
      write('gx_network/pubspec.yaml', '''
name: gx_network
environment:
  sdk: ^3.12.0
''');
      write('gx_network/lib/gx_network.dart', '''
class GxInterceptor {
  const GxInterceptor({required this.order});
  final int order;
}
''');
      write('lib/session.dart', 'class Session {}');
      write('lib/network/nested/foo.dart', '''
import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';
import 'package:gx_network/gx_network.dart';
import '../../session.dart';
part 'foo.g.dart';
@RestApi()
abstract class FooApi {
  factory FooApi(Dio dio, {String? baseUrl}) = _FooApi;
  @GET('/ping')
  Future<String> ping();
}
class Config {}
@GxInterceptor(order: 1)
class Foo extends Interceptor {
  Foo(this.session, {required this.config, this.enabled = true});
  final Session session;
  final Config config;
  final bool enabled;
}
''');
      const simple = '''
import 'package:dio/dio.dart';
import 'package:gx_network/gx_network.dart';
@GxInterceptor(order: -2)
class First extends Interceptor {}
''';
      write('lib/modules/demo/network/first.dart', simple);
      write('lib/gx_modules/demo/network/first.dart', simple);
      write('lib/outside.dart', simple);
      write('lib/network/generated.gen.dart', simple);
      write('lib/network/fake.dart', '''
class GxInterceptor { const GxInterceptor(); }
class RestApi { const RestApi(); }
@GxInterceptor()
class NotInterceptor {}
@RestApi()
class NotApi {}
''');
      await run(['pub', 'get', '--offline']);
      const build = ['run', 'build_runner', 'build'];
      await run(build);
      expect(file('lib/network/nested/foo.g.dart').existsSync(), isTrue);
      expect(
        file('lib/gx_modules/demo/network/first.gxnet.dart').existsSync(),
        isTrue,
      );
      expect(
        jsonDecode(
          file('lib/network/nested/foo.gxnet.json').readAsStringSync(),
        ),
        [
          {'kind': 'api', 'name': 'FooApi'},
          {'kind': 'interceptor', 'name': 'Foo', 'order': 1},
        ],
      );
      expect(
        jsonDecode(
          file('lib/modules/demo/network/first.gxnet.json').readAsStringSync(),
        ),
        [
          {'kind': 'interceptor', 'name': 'First', 'order': -2},
        ],
      );
      for (final path in ['outside', 'network/generated.gen', 'network/fake']) {
        expect(file('lib/$path.gxnet.dart').existsSync(), isFalse);
      }
      write('check.dart', '''
import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';
import 'package:fixture/session.dart';
import 'package:fixture/network/nested/foo.dart';
import 'package:fixture/network/nested/foo.gxnet.dart';
import 'package:fixture/modules/demo/network/first.gxnet.dart';
class FakeApi implements FooApi {
  Future<String> ping() async => 'fake';
}
void main() {
  final g = GetIt.asNewInstance();
  registerFooApi(g);
  g.registerSingleton(Dio());
  if (!identical(g<FooApi>(), g<FooApi>())) throw StateError('not lazy singleton');
  g.registerSingleton(Session());
  g.registerSingleton(Config());
  final foo = createFoo(g) as Foo;
  if (foo.session != g<Session>() || foo.config != g<Config>() || !foo.enabled) throw StateError('injection');
  final host = GetIt.asNewInstance();
  final fake = FakeApi();
  host.registerSingleton<FooApi>(fake);
  host.registerSingleton<Foo>(foo);
  registerFooApi(host);
  if (host<FooApi>() != fake || createFoo(host) != foo) throw StateError('override');
  createFirst(host);
}
''');
      await run(['run', 'check.dart']);
      write('lib/network/bad.dart', '''
import 'package:dio/dio.dart';
import 'package:gx_network/gx_network.dart';
@GxInterceptor(order: 0)
class Bad extends Interceptor { Bad(String? token); }
''');
      expect(
        await run(build, failure: true),
        contains('Bad: Unsupported dependency token'),
      );
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
