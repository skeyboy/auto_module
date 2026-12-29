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

SDK 与框架一致，`check.sh` 还需 Python 3。缓存完整时可以 `./tool/bootstrap.sh --offline` 和 `GX_OFFLINE=1 ./check.sh`。`example/` 本身是 Workspace 根目录，不直接执行 flutter run。开发时可在此目录运行 `../bin/gx watch`；手动执行 check.sh 或其他写命令前先退出监听。

## 验证路径

| 操作 | 预期结果 | 主要文件 |
|---|---|---|
| 访客打开 #42，选普通用户 | 回到订单 #42，显示 navigator，模拟审批被拒绝 | `packages/modules/catalog/lib/pages/catalog_home.dart`、`packages/gx_contracts/lib/example_contracts.dart` |
| 返回 → 账户 → 授予管理员权限 | 回到首页，身份更新 | `packages/modules/profile/lib/pages/profile_account.dart` |
| 打开 #73，模拟审批 | 来源为 url，审批通过；无实际写操作 | `packages/modules/profile/lib/actions/profile_approve.dart` |
| 访客点账户，取消登录，再点 #73 登录 | 只恢复 #73，不应跳到上次取消的账户页 | `apps/desktop/test/session_test.dart` |
| 退出登录或模拟过期 | 返回公开首页，重新打开订单需要登录 | `apps/mobile/test/orders_test.dart`、`../packages/runtime/gx_routing/lib/src/router.dart` |

登录页由 `--login` 声明，订单由 `--guard signed_in` 保护，审批使用 `--guard role_admin`。手机使用底部导航、桌面用侧栏。URL 按钮调用内部 pushPath，不等于测试原生系统的 App Links。network、l10n、state 插件已安装，示例不请求网络；中文业务文案直接写在页面中。

## 实验 Tab：新增场景

首页、实验、账户三个 Tab 在手机底栏或桌面侧栏显示。开始登录场景前请先退出账户；过期状态可从账户页重新登录。所有操作仅针对本地样例。

| 实验 | 操作 | 应看到什么 |
|---|---|---|
| 跨模块筛选 | 实验 → 契约筛选 | 第 2 页、`pending`、A 和 B，只有 #42；点击该订单进入登录拦截或详情 |
| 静态路径优先 | 实验 → URL 筛选 | `/orders/filter` 不被 `/orders/:id` 吞掉；省略页码得到第 1 页。`A%7CB` 按显式 `|` 解码 |
| 待确认操作 | 访客 → 刷新订单摘要 → 模拟登录 | 首页提示尚未执行。选确认后只刷新一次；选放弃则不执行。重新登录不会自动执行审批 |
| 取消与权限 | 访客 → 刷新订单摘要 → 取消登录 | 清除待确认请求；已经登录时点击刷新，直接执行。`refresh_allowed` 依赖 `signed_in`，仅允许 demo 身份 |
| Riverpod 模块隔离 | 分别点击两个 +1，切换 Tab 再返回 | 同一 Provider 的宿主计数与 catalog 独立计数互不影响；未注册模块回退到共享容器 |
| 语言 | 选择中文、English、跟随系统 | 插件文案在“重试”和 Retry 间切换；不会翻译手写业务文案 |

## 失败与恢复测试

在 `example/` 目录运行：

```sh
python3 check_contracts.py
(cd apps/mobile && flutter test --no-pub test/lab_test.dart)
(cd apps/desktop && flutter test --no-pub test/lab_test.dart)
```

- `check_contracts.py` 复制声明和生成元数据到临时目录，断言 Guard 名称不匹配、循环依赖、重复路径参数和路由冲突均被 `doctor --check` 拒绝。控制台的 `Rejected:` 是预期结果。不会修改真实模块。
- 移动端还检查非法枚举、错误页码、重复 query、未开放外链和过期确认对象。桌面端在隔离容器中制造重复注册，确认启动失败后宿主容器仍可用，再次启动成功。
- 从框架根运行 `./tool/parameter_check.sh` 在全新单包项目中复测参数与安装事务。`dart tool/catalog_test.dart` 和 `python3 tool/mcp_smoke.py "$PWD/example"` 分别验证包清单和实际 MCP 入口。

## Retrofit 与对象 Guard

`profile/lib/network` 中的 Retrofit 订单接口由 build_runner 生成；订单详情页显示 `Retrofit · GET /orders/42 · 离线响应`，管理员点击审批触发 POST。`ProfileTraceInterceptor` 从 GetIt 注入 ProfileFeature，先写特征头；`ProfileFixtureInterceptor` 在本地验证请求并返回数据，无需真实后端。`OrderAccessGuard` 与字符串 `signed_in` / `role_admin` 混用，拒绝非正数订单 ID。`catalog.refresh` 继续走旧 `registerGuard`。移动端 `test/network_test.dart` 验证注入、异常和卸载。不要手改 `.g.dart`、`.gxnet.dart`、`.gxnet.json`。

## 维护约定

- 编辑模块的 `module.yaml`、页面、Action 和应用测试。生成入口、清单、`*.gx.*`、`*.gr.dart`、`*.config.dart`、`*.module.dart` 与 Navigator 契约不手改。
- 查参数：先对比两端 `gx_manifest.json` 与页面注解，再查运行时。查权限：先看 `GxSession` 和 Guard；不要移除 Guard 来让测试通过。
- 修框架时先在两端对应的 test 下添加失败用例，再修改仓库根 `packages/` 的实现并执行 `./check.sh`。仅改运行时代码时可从应用目录运行 `flutter test --no-pub`。
