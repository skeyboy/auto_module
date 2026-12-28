import 'package:get_it/get_it.dart';
import 'package:gx_state/gx_state.dart';
import 'package:material_ui/material_ui.dart';

class _Counter extends Notifier<int> {
  @override
  int build() => 0;
  void increment() => state++;
}

final _counter = NotifierProvider<_Counter, int>(_Counter.new);

class ScopePanel extends StatelessWidget {
  const ScopePanel({super.key});
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('状态隔离', style: Theme.of(context).textTheme.titleMedium),
          const Text('同一个 Provider，两份状态。点击 +1 比较两个容器。'),
          const _Row('宿主共享'),
          GxModuleStateScope(
            registry: GetIt.I<GxModuleContainerRegistry>(),
            moduleId: 'catalog',
            child: const _Row('目录独立'),
          ),
        ],
      ),
    ),
  );
}

class _Row extends ConsumerWidget {
  const _Row(this.label);
  final String label;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Row(
    children: [
      Expanded(child: Text('$label：${ref.watch(_counter)}')),
      TextButton(
        key: ValueKey(label),
        onPressed: ref.read(_counter.notifier).increment,
        child: const Text('+1'),
      ),
    ],
  );
}
