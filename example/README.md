# GX 订单实验室

由 `gx create example --layout workspace --apps mobile,desktop` 创建的真实 Flutter 样例。业务仅使用内存模拟身份与审批，不依赖服务器、数据库、真实账号或密钥，重启后恢复访客。两个宿主共享 catalog、profile 与 example_contracts；使用当前仓库的框架源码，适合复现问题和回归验证。

## 从仓库根启动

```sh
./tool/bootstrap.sh
cd example
./check.sh                            # 生成、doctor、静态分析及两端 Widget 测试
(cd apps/desktop && flutter run -d macos)
# 或先 flutter devices，再选择手机或模拟器
(cd apps/mobile && flutter run)
```

SDK 与框架一致。缓存完整时可以 `./tool/bootstrap.sh --offline` 和 `GX_OFFLINE=1 ./check.sh`。`example/` 本身是 Workspace 根目录，不直接执行 flutter run。开发时可在此目录运行 `../bin/gx watch`；手动执行 check.sh 或其他写命令前先退出监听。

## 验证路径

| 操作 | 预期结果 | 主要文件 |
|---|---|---|
| 访客打开 #42，选普通用户 | 回到订单 #42，显示 navigator，模拟审批被拒绝 | `packages/modules/catalog/lib/pages/catalog_home.dart`、`packages/gx_contracts/lib/example_contracts.dart` |
| 返回 → 账户 → 授予管理员权限 | 回到首页，身份更新 | `packages/modules/profile/lib/pages/profile_account.dart` |
| 打开 #73，模拟审批 | 来源为 url，审批通过；无实际写操作 | `packages/modules/profile/lib/actions/profile_approve.dart` |
| 访客点账户，取消登录，再点 #73 登录 | 只恢复 #73，不应跳到上次取消的账户页 | `apps/desktop/test/session_test.dart` |
| 退出登录或模拟过期 | 返回公开首页，重新打开订单需要登录 | `apps/mobile/test/orders_test.dart`、`../packages/runtime/gx_routing/lib/src/router.dart` |

登录页由 `--login` 声明，订单由 `--guard signed_in` 保护，审批使用 `--guard role_admin`。手机使用底部导航、桌面用侧栏。URL 按钮调用内部 pushPath，不等于测试原生系统的 App Links。network、l10n、state 插件已安装，示例不请求网络；中文业务文案直接写在页面中。

## 维护约定

- 编辑模块的 `module.yaml`、页面、Action 和应用测试。生成入口、清单、`*.gx.*`、`*.gr.dart`、`*.config.dart`、`*.module.dart` 与 Navigator 契约不手改。
- 查参数：先对比两端 `gx_manifest.json` 与页面注解，再查运行时。查权限：先看 `GxSession` 和 Guard；不要移除 Guard 来让测试通过。
- 修框架时先在两端对应的 test 下添加失败用例，再修改仓库根 `packages/` 的实现并执行 `./check.sh`。仅改运行时代码时可从应用目录运行 `flutter test --no-pub`。
