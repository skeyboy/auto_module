import 'package:flutter/widgets.dart';
import 'package:gx_state/gx_state.dart';

final greeting = Provider<String>((ref) => 'One shared container');
void main() => runApp(const StateDemo());

class StateDemo extends StatefulWidget {
  const StateDemo({super.key});
  @override
  State<StateDemo> createState() => _StateDemoState();
}

class _StateDemoState extends State<StateDemo> {
  final container = ProviderContainer();
  @override
  void dispose() {
    container.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GxStateScope(
    container: container,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: Consumer(builder: (_, ref, child) => Text(ref.watch(greeting))),
      ),
    ),
  );
}
