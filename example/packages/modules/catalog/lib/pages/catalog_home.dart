import 'package:get_it/get_it.dart';
import '../widgets/refresh_panel.dart';
import 'package:gx_routing/gx_routing.dart';
import 'package:example_contracts/example_contracts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gx_annotations/gx_annotations.dart';
import 'package:auto_route/auto_route.dart';

@RoutePage()
@GxRoute(
  module: 'catalog',
  name: 'home',
  guards: [],
  path: '/catalog/home',
  external: false,
)
class CatalogHomePage extends StatelessWidget {
  const CatalogHomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final session = GetIt.I<GxSession>();
    final role = !session.signedIn
        ? '访客'
        : session.roles.contains('admin')
        ? '管理员'
        : '普通用户';
    return Scaffold(
      appBar: AppBar(title: const Text('GX · 订单实验室')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '当前身份 · $role',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        session.signedIn
                            ? '打开任一订单，测试管理员审批。可在账户页切换角色。'
                            : '打开订单并选择身份。登录后应回到同一笔订单，且保留来源参数。',
                      ),
                    ],
                  ),
                ),
              ),
              if (session.signedIn && session.pendingAction != null) const RefreshPanel(),
              const SizedBox(height: 24),
              Text('选择导航方式', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  key: const Key('typed'),
                  leading: const Icon(Icons.route_outlined),
                  title: const Text('订单 #42 · 跨模块导航'),
                  subtitle: const Text('ProfileNavigator.openOrder'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => GetIt.I<ProfileNavigator>().openOrder(
                    id: 42,
                    source: 'navigator',
                  ),
                ),
              ),
              Card(
                child: ListTile(
                  key: const Key('path'),
                  leading: const Icon(Icons.link),
                  title: const Text('订单 #73 · 路径导航'),
                  subtitle: const Text('/orders/73?source=url'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => GetIt.I<RootStackRouter>().pushPath(
                    '/orders/73?source=url',
                  ),
                ),
              ),
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: () => GetIt.I<ProfileNavigator>().openAccount(),
                icon: const Icon(Icons.person_outline),
                label: const Text('打开受保护的账户页'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
