import 'package:get_it/get_it.dart';
import 'package:gx_routing/gx_routing.dart';
import 'package:gx_runtime/gx_runtime.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gx_annotations/gx_annotations.dart';
import 'package:auto_route/auto_route.dart';

@RoutePage()
@GxRoute(
  module: 'profile',
  name: 'order',
  guards: ["signed_in"],
  path: '/orders/:id',
  external: true,
)
class ProfileOrderPage extends StatelessWidget {
  const ProfileOrderPage({
    super.key,
    @PathParam('id') required this.id,
    @QueryParam('source') this.source,
  });
  final int id;
  final String? source;
  @override
  Widget build(BuildContext context) {
    final admin = GetIt.I<GxSession>().roles.contains('admin');
    return Scaffold(
      appBar: AppBar(title: Text('订单 #$id')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.receipt_long_outlined, size: 48),
              const SizedBox(height: 20),
              Text(
                '来源：${source ?? '未指定'}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Text(admin ? '当前身份：管理员' : '当前身份：普通用户'),
              const Text('profile.approve · 需要 role_admin'),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.task_alt),
                label: const Text('模拟审批'),
                onPressed: () async {
                  String message;
                  try {
                    final result = await GetIt.I<GxRegistry>().invoke(
                      'profile.approve',
                      args: {'id': id},
                    );
                    message = '$result';
                  } on StateError catch (e) {
                    if (e.message != 'Guard denied: profile.approve') rethrow;
                    message = '已拒绝：需要管理员权限';
                  }
                  if (context.mounted)
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(message)));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
