import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gx_state/gx_state.dart';

class _Count extends Notifier<int> {
  @override
  int build() => 0;
  void increment() => state++;
}

void main() {
  testWidgets('host and consumer share state and rebuild', (tester) async {
    final container = ProviderContainer.test();
    final count = NotifierProvider<_Count, int>(_Count.new);
    await tester.pumpWidget(
      GxStateScope(
        container: container,
        child: Consumer(
          builder: (_, ref, child) =>
              Text('${ref.watch(count)}', textDirection: TextDirection.ltr),
        ),
      ),
    );
    expect(find.text('0'), findsOneWidget);
    container.read(count.notifier).increment();
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
  });
}
