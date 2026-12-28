import 'package:example_contracts/example_contracts.dart';
import 'package:get_it/get_it.dart';
import 'package:gx_l10n/gx_l10n.dart';
import '../widgets/refresh_panel.dart';
import '../widgets/scope_panel.dart';
import 'package:material_ui/material_ui.dart';
import 'package:gx_annotations/gx_annotations.dart';
import 'package:auto_route/auto_route.dart';

@RoutePage()
@GxRoute(
  module: 'catalog',
  name: 'lab',
  guards: [],
  path: '/catalog/lab',
  external: false,
)
class CatalogLabPage extends StatelessWidget {
  const CatalogLabPage({super.key});

  @override
  Widget build(BuildContext context) {
    final locale = GetIt.I<GxLocale>();
    return Scaffold(
      appBar: AppBar(title: const Text('框架实验')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '路由参数',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        '两种入口应显示相同的 pending 状态和两个标签。URL 省略页码，默认第 1 页。',
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: () =>
                                GetIt.I<ProfileNavigator>().openFilter(
                                  status: ProfileFilterStatusValue.pending,
                                  tags: ['A', 'B'],
                                  page: 2,
                                ),
                            child: const Text('契约筛选 · 第 2 页'),
                          ),
                          OutlinedButton(
                            onPressed: () =>
                                GetIt.I<RootStackRouter>().pushPath(
                                  '/orders/filter?status=pending&tags=A%7CB',
                                ),
                            child: const Text('URL 筛选 · 默认页'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const RefreshPanel(),
              const ScopePanel(),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '语言示例',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text('插件文案：${GxL10n.of(context).retry}'),
                      Wrap(
                        children: [
                          for (final choice in const {
                            '中文': 'zh',
                            'English': 'en',
                            '跟随系统': null,
                          }.entries)
                            TextButton(
                              onPressed: () =>
                                  locale.value = choice.value == null
                                  ? null
                                  : Locale(choice.value!),
                              child: Text(choice.key),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
