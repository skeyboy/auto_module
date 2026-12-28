import 'package:get_it/get_it.dart';
import 'package:gx_routing/gx_routing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gx_annotations/gx_annotations.dart';
import 'package:auto_route/auto_route.dart';

@RoutePage()
@GxRoute(
  module: 'profile',
  name: 'login',
  guards: [],
  path: '/profile/login',
  external: false,
)
class ProfileLoginPage extends StatelessWidget {
  const ProfileLoginPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('模拟登录')),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.badge_outlined, size: 52),
            const SizedBox(height: 16),
            const Text('仅使用本地会话，不会发送网络请求。'),
            const SizedBox(height: 24),
            FilledButton(
              key: const Key('member'),
              onPressed: () => GetIt.I<GxSession>().signIn('demo'),
              child: const Text('以普通用户登录'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('admin'),
              onPressed: () =>
                  GetIt.I<GxSession>().signIn('demo', roles: {'admin'}),
              child: const Text('以管理员登录'),
            ),
            TextButton(
              onPressed: () => context.router.maybePop(),
              child: const Text('取消登录'),
            ),
          ],
        ),
      ),
    ),
  );
}
