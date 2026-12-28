part of '../gx_routing.dart';

/// A parameterless tab destination contributed by a generated host.
class GxTab {
  const GxTab(this.id, this.label, this.path, this.page);
  final String id, label, path;
  final PageInfo page;
}

/// Routes typed pushes and URL navigation through the same session policy.
abstract class GxRouter extends RootStackRouter {
  GxRouter(
    this.registry,
    this.session, {
    this.home,
    this.loginPath,
    this.desktop = false,
  }) {
    session.addListener(_onSession);
  }
  final GxRegistry registry;
  final GxSession session;
  final Widget? home;
  final String? loginPath;
  final bool desktop;
  /// Ordered tabs for the current target; an empty list uses a standalone landing page.
  List<GxTab> get tabs;
  /// Standalone routes shown above the tab shell.
  List<AutoRoute> get pages;
  static const shellName = 'GxLanding';
  VoidCallback? _pending;
  int _ticket = 0;
  bool _disposed = false;
  void _onSession() {
    final resume = _pending;
    _pending = null;
    _ticket++;
    if (!hasEntries) return;
    // Invalidate cached protected pages and tabs when a grant or identity changes.
    popUntilRoot();
    innerRouterOf<TabsRouter>(shellName)?.setActiveIndex(0);
    if (resume != null && session.signedIn) {
      final version = session.revision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && version == session.revision && session.signedIn)
          resume();
      });
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  void _requestLogin(VoidCallback resume) {
    if (loginPath == null || _pending != null || session.signedIn) return;
    _pending = resume;
    final current = ++_ticket;
    scheduleMicrotask(() async {
      if (current != _ticket || _disposed) return;
      try {
        await super.pushPath<void>(loginPath!);
      } finally {
        if (current == _ticket) _pending = null;
      }
    });
  }

  Future<bool> _allowed(
    String id,
    Map<String, dynamic> args,
    VoidCallback resume,
  ) async {
    final version = session.revision;
    try {
      await registry.authorize(id, args);
      return version == session.revision && !_disposed;
    } on GxLoginRequired {
      if (version == session.revision) _requestLogin(resume);
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Adapts registry authorization to AutoRoute before page construction.
  AutoRouteGuard policy(String id) =>
      AutoRouteGuard.simple((resolver, router) async {
        final match = resolver.route;
        final path = match.params.rawMap, query = match.queryParams.rawMap;
        if (query.keys.any(path.containsKey)) {
          resolver.next(false);
          return;
        }
        final ok = await _allowed(id, {...path, ...query}, () {
          unawaited(push<void>(PageRouteInfo.fromMatch(match)));
        });
        resolver.next(ok);
      });
  /// Builds the application router configuration with external-link checks.
  RouterConfig<UrlState> gxConfig() => config(
    deepLinkBuilder: (link) {
      if (link.uri.path == '/') return link;
      try {
        final resolved = registry.resolvePath(
          link.uri.toString(),
          external: true,
        );
        final index = tabs.indexWhere((t) => t.id == resolved.id);
        if (index >= 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!_disposed) selectTab(index);
          });
          return link.initial ? DeepLink.defaultPath : DeepLink.none;
        }
        return link;
      } catch (_) {
        return link.initial ? DeepLink.defaultPath : DeepLink.none;
      }
    },
  );
  @override
  List<AutoRoute> get routes => [
    if (tabs.isEmpty)
      NamedRouteDef(
        name: shellName,
        path: '/',
        initial: true,
        builder: (_, data) =>
            home ?? const Scaffold(body: Center(child: Text('GX · Ready'))),
      )
    else
      AutoRoute(
        page: PageInfo.builder(shellName, builder: (_, data) => GxShell(this)),
        path: '/',
        initial: true,
        children: [
          for (final t in tabs)
            AutoRoute(
              page: t.page,
              path: t.path.substring(1),
              initial: t.id == tabs.first.id,
              guards: [policy(t.id)],
            ),
        ],
      ),
    ...pages,
  ];
  /// Authorizes the destination before changing the active tab.
  Future<void> selectTab(int index) async {
    final tab = tabs[index];
    if (!await _allowed(tab.id, {}, () {
      unawaited(selectTab(index));
    }))
      return;
    final controller = innerRouterOf<TabsRouter>(shellName);
    if (controller == null) return;
    if (canPop()) popUntilRoot();
    controller.setActiveIndex(index);
  }

  @override
  Future<T?> push<T extends Object?>(
    PageRouteInfo route, {
    OnNavigationFailure? onFailure,
  }) async {
    final index = tabs.indexWhere((t) => t.page.name == route.routeName);
    if (index < 0) return super.push<T>(route, onFailure: onFailure);
    await selectTab(index);
    return null;
  }

  @override
  Future<T?> pushPath<T extends Object?>(
    String path, {
    bool includePrefixMatches = false,
    OnNavigationFailure? onFailure,
  }) async {
    final index = tabs.indexWhere((t) => t.path == Uri.parse(path).path);
    if (index < 0)
      return super.pushPath<T>(
        path,
        includePrefixMatches: includePrefixMatches,
        onFailure: onFailure,
      );
    registry.resolvePath(path);
    await selectTab(index);
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _pending = null;
    _ticket++;
    session.removeListener(_onSession);
    super.dispose();
  }
}
