# gx_routing

Build a Flutter shell on top of AutoRoute with guarded tabs, login continuation and session invalidation. Use a generated GX router or implement `GxRouter.pages` and `GxRouter.tabs`.

`GxSession` 保存内存会话，不负责身份验证或令牌持久化。退出、过期和撤销授权会使导航状态失效；服务端仍需鉴权。

## Installation

Flutter SDK and Dart ^3.12.0. For the hosted release:

```sh
flutter pub add gx_routing
```

## Configure a generated host

Run these commands in a GX project, with `gx_cli` installed separately:

```sh
gx add module account
gx add page account.home --tab Home
gx add page account.profile --tab Profile --guard signed_in
gx add page account.login --login
gx generate
```

The first tab must be public. Tabs and the login route cannot require parameters. After successful authentication, pass verified grants to `session.signIn`. Configure `role_admin` or `permission_read` for additional checks. Only navigation resumes after login; actions are never replayed. The Example tab shows a local session without a backend.

## Example

```dart
import 'package:flutter/widgets.dart';
import 'package:gx_routing/gx_routing.dart';

void main() => runApp(const SessionDemo());

class SessionDemo extends StatefulWidget {
  const SessionDemo({super.key});
  @override
  State<SessionDemo> createState() => _SessionDemoState();
}

class _SessionDemoState extends State<SessionDemo> {
  final session = GxSession();
  @override
  void dispose() {
    session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: ListenableBuilder(
        listenable: session,
        builder: (_, child) => GestureDetector(
          onTap: () {
            // Simulation only: in production supply grants from a verified identity.
            if (session.signedIn) {
              session.signOut();
            } else {
              session.signIn('demo');
            }
          },
          child: Text(session.signedIn ? 'Sign out' : 'Sign in'),
        ),
      ),
    ),
  );
}
```
