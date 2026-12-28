part of '../gx_routing.dart';

/// Hosts lazy AutoRoute tabs behind mobile bottom navigation or a desktop rail.
class GxShell extends StatelessWidget {
  const GxShell(this.router, {super.key});
  final GxRouter router;
  @override
  Widget build(BuildContext context) {
    final tabs = router.tabs;
    return ListenableBuilder(
      listenable: router.session,
      builder: (_, child) => AutoTabsRouter(
        key: ValueKey(router.session.revision),
        routes: [for (final t in tabs) PageRouteInfo(t.page.name)],
        builder: (context, child) {
          final current = AutoTabsRouter.of(context).activeIndex;
          if (router.desktop)
            return Scaffold(
              body: Row(
                children: [
                  NavigationRail(
                    selectedIndex: current,
                    onDestinationSelected: router.selectTab,
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (final t in tabs)
                        NavigationRailDestination(
                          icon: const Icon(Icons.dashboard_outlined),
                          label: Text(t.label),
                        ),
                    ],
                  ),
                  Expanded(child: child),
                ],
              ),
            );
          return Scaffold(
            body: child,
            bottomNavigationBar: NavigationBar(
              selectedIndex: current,
              onDestinationSelected: router.selectTab,
              destinations: [
                for (final t in tabs)
                  NavigationDestination(
                    icon: const Icon(Icons.dashboard_outlined),
                    label: t.label,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
