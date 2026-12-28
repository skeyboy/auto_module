import 'package:example_contracts/example_contracts.dart';
import 'package:get_it/get_it.dart';
import 'package:gx_routing/gx_routing.dart';
import 'package:gx_runtime/gx_runtime.dart';
import 'package:material_ui/material_ui.dart';

/// The pending request belongs to the session, not this short-lived tab.
class RefreshPanel extends StatefulWidget {
  const RefreshPanel({super.key});
  @override
  State<RefreshPanel> createState() => _RefreshPanelState();
}

class _RefreshPanelState extends State<RefreshPanel> {
  final session = GetIt.I<GxSession>();
  final registry = GetIt.I<GxRegistry>();
  String? result;
  bool busy = false;

  Future<void> run({GxPendingAction? request, bool confirmed = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      result = null;
    });
    try {
      if (request != null) {
        final value = await session.replayPendingAction(
          registry,
          request,
          confirmed: confirmed,
        );
        result = confirmed ? '$value' : '已放弃，本次未执行';
      } else {
        final value = await session.invokeWithReplay(
          registry,
          'catalog.refresh',
        );
        result = '$value';
      }
    } on GxLoginRequired {
      final pending = session.pendingAction;
      if (pending == null) {
        result = '会话已过期，请先从账户页重新登录';
      } else {
        await GetIt.I<ProfileNavigator>().openLogin();
        if (!session.signedIn && identical(pending, session.pendingAction)) {
          await session.replayPendingAction(
            registry,
            pending,
            confirmed: false,
          );
          result = '已取消登录，未保留刷新请求';
        }
      }
    } on StateError catch (error) {
      result = '无法刷新：${error.message}';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = session.pendingAction;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('只读刷新', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (pending != null && session.signedIn) ...[
              const Text('登录完成，刷新尚未执行。是否继续？'),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () => run(request: pending, confirmed: true),
                    child: const Text('确认刷新'),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => run(request: pending),
                    child: const Text('放弃刷新'),
                  ),
                ],
              ),
            ] else ...[
              const Text('访客登录后需再次确认。订单审批不会自动重试。'),
              OutlinedButton(
                onPressed: busy ? null : () => run(),
                child: const Text('刷新订单摘要'),
              ),
            ],
            if (result != null) Text(result!, key: const Key('refresh-result')),
          ],
        ),
      ),
    );
  }
}
