import 'package:material_ui/material_ui.dart';
import 'package:gx_annotations/gx_annotations.dart';
import 'package:auto_route/auto_route.dart';

enum OrderStatus { pending, approved }

@RoutePage()
@GxRoute(
  module: 'profile',
  name: 'filter',
  guards: [],
  separators: {"tags": "|"},
  path: '/orders/filter',
  external: true,
)
class ProfileFilterPage extends StatelessWidget {
  const ProfileFilterPage({
    super.key,
    @QueryParam('status') this.status,
    @QueryParam('page') this.page = 1,
    @QueryParam('tags') this.tags,
  });
  final OrderStatus? status;
  final int page;
  final List<String>? tags;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('筛选结果')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              '第 $page 页',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 12),
            Text('状态：${status?.name ?? '全部'}'),
            Wrap(
              spacing: 8,
              children: [
                for (final tag in tags ?? const <String>[])
                  Chip(label: Text(tag)),
              ],
            ),
            const Divider(height: 32),
            for (final entry in const {
              42: OrderStatus.pending,
              73: OrderStatus.approved,
            }.entries)
              if (status == null || status == entry.value)
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined),
                  title: Text('订单 #${entry.key}'),
                  subtitle: Text(entry.value.name),
                  onTap: () => context.router.pushPath(
                    '/orders/${entry.key}?source=filter',
                  ),
                ),
            const Text('本地样例按状态筛选；标签和页码用于核对参数解码。'),
          ],
        ),
      ),
    ),
  );
}
