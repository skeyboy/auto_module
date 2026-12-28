import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
export 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shares the host's container with widgets. The host owns its lifecycle.
class GxStateScope extends StatelessWidget {
  const GxStateScope({super.key, required this.container, required this.child});
  final ProviderContainer container;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      UncontrolledProviderScope(container: container, child: child);
}
