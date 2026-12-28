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

The first tab must be public. Tabs and the login route cannot require parameters. After successful authentication, pass verified grants to `session.signIn`. Configure `role_admin` or `permission_read` for additional checks. Only navigation resumes after login; actions are never replayed automatically. The Example tab shows a local session without a backend.

## 可选：用户确认后手动重试

默认 `ActionReplayPolicy.never`。业务只能将已审计的**幂等、无参** Action ID 加入白名单，且必须由 `installSessionGuards` 在同一 registry 安装的 `signed_in` 或其依赖守卫保护。框架不能推断幂等性；不要注册付款、下单等操作。普通 `registry.invoke` 永不暂存。

```dart
session.registerReplayPolicy('audit.read', ActionReplayPolicy.onceAfterConfirmation);
try {
  await session.invokeWithReplay(registry, 'audit.read');
} on GxLoginRequired {
  // 展示登录页。验证身份后调用 session.signIn；不会自动执行 Action。
}

// 登录后单独展示确认 UI，明确说明操作和当前账号。不要在 signIn 监听器里自动确认。
final request = session.pendingAction;
if (session.signedIn && request != null) {
  final approved = await askUser(request.actionId, session.userId!);
  await session.replayPendingAction(registry, request, confirmed: approved == true);
}
```

仅匿名调用遇到该 registry 登录守卫的 `GxLoginRequired` 才暂存，并原样抛出。内存中只留首个请求的 ID 与安装标识，不保存参数、回调、令牌或 registry。取消登录或拒绝确认可传 `confirmed: false` 丢弃。退出、过期、再次登录、更新授权、撤销策略（注册 `never`）或销毁都会清除。过时的确认、错误 registry 或未登录确认抛 `StateError`。确认后先消费，再经原 `registry.invoke` 重新校验权限，守卫拒绝和业务异常均向上传递且不重试。服务端仍要独立鉴权。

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
