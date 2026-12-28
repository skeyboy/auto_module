import 'package:get_it/get_it.dart';
import 'package:gx_routing/gx_routing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gx_annotations/gx_annotations.dart';
import 'package:auto_route/auto_route.dart';

@RoutePage()
@GxRoute(
  module: 'profile',
  name: 'account',
  guards: ["signed_in"],
  path: '/profile/account',
  external: false,
)
class ProfileAccountPage extends StatelessWidget {
  const ProfileAccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final session = GetIt.I<GxSession>();
    final admin = session.roles.contains('admin');
    return Scaffold(
      appBar: AppBar(title: const Text('本地账户')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                admin ? '管理员' : '普通用户',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              const Text('变更权限后将清理受保护页面并返回首页。'),
              const SizedBox(height: 24),
              FilledButton(
                key: const Key('switch'),
                onPressed: () => session.updateGrants(
                  roles: admin ? <String>{} : {'admin'},
                  permissions: {},
                ),
                child: Text(admin ? '撤销管理员权限' : '授予管理员权限'),
              ),
              OutlinedButton(
                onPressed: session.expire,
                child: const Text('模拟会话过期'),
              ),
              TextButton(onPressed: session.signOut, child: const Text('退出登录')),
            ],
          ),
        ),
      ),
    );
  }
}
