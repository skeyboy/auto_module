# auto_module · GX 0.2.0

Flutter 模块化工程基座。`gx create` 和 `gx migrate` 都会配置 **get_it + injectable + auto_route**、各自生成器、GX builder 与运行时。支持 Flutter 单包和 Pub Workspace；框架包独立维护依赖，生成项目通过相对 path 引用框架，移动目录后请同步调整路径。当前为源码分发版本。

## 包结构与发布

[框架审核](docs/06-framework-review.md) · [15 个包的分组与依赖方向](packages/README.md) · [GitHub / pub.dev 发布及旧项目升级](docs/05-publishing.md)

`tooling/` 仅供开发工具使用；`runtime/` 为项目默认依赖；`builders/` 为开发依赖；`plugins/` 按需安装。执行 `./tool/release.sh` 查看发布预检和依赖顺序。

## 网络与对象守卫

[Retrofit 接口、拦截器与 Guard 迁移](docs/07-retrofit-guards.md)：使用 `gx add api`、`gx add interceptor`、`gx add guard --object` 和 `gx generate`。保留旧 Dio 工厂与字符串 Guard。

## 页面文件布局

`gx add page shop.detail` 默认创建 `pages/detail/shop_detail.dart`。若希望直接放在 `pages/` 下，使用 `gx add page shop.list --flat`。执行 `gx generate` 后，每个页面的 `.gx.dart` 和 `.gx.json` 均与源码同目录；模块级路由、DI 和宿主清单保持原位置。新旧布局可混用，已有页面不搬迁，页面类名、路由 ID 与 URL 不变。

## 可运行示例

[订单实验室](example/README.md) 使用 CLI 创建的双端 Workspace，包含跨模块筛选、登录回跳、角色审批、只读操作确认、模块状态隔离和语言切换，并提供契约错误与启动回滚测试。首次运行 `./tool/bootstrap.sh`，随后 `./example/check.sh` 可重新生成并验证两端。

## 0.2.0 新增

[模块契约、导航、权限与回跳](docs/03-v02.md) · [按需插件](docs/04-plugins.md) · [历史路由转换](packages/tooling/gx_legacy/README.md) · [监听与回滚](packages/tooling/gx_operations/README.md)

- `gx generate` 生成独立 `<name>_contracts` 包，应用按端实现并注册 `<Module>Navigator`，无需业务模块互相依赖。`gx watch` 或 `gx generate --watch` 持续更新。
- `gx add page <module.name> --tab 标签` 声明 Tab；`--login` 声明登录页。`--guard signed_in`、`role_admin`、`permission_buy` 绑定会话权限。具体登录和服务端鉴权由业务实现。
- `gx add network`、`gx add l10n`、`gx add state` 按需安装 Dio、中英文本地化和 Riverpod。执行 `gx generate` 后由 `gxApp(router)` 挂载。0.1 入口如手工调用 MaterialApp.router，请替换为 `runApp(gxApp(router));`；CLI 不强改手写入口。
- `gx migrate` 后可先执行 `gx convert --dry-run`，再 `gx convert` 和 `gx generate`。单包静态路由生成适配器且默认拒绝访问，workspace 仅输出扫描报告。旧路由权限必须人工复核。
- `gx db add column users title:text` 新增字段，`gx db map column users title --to name:text` 显式映射。支持可空字段、改名与无损整数/文本转换。详见 [数据库包说明](packages/tooling/gx_database_tools/README.md)。
- 建议在独立分支升级，首次构建前备份。普通写命令采用内存快照回滚，不要并发编辑；watch 仅回滚派生文件，详见操作包 README。

## 安装与新建

开发环境 Dart 3.14 / Flutter 3.50，使用官方 `material_ui`；建议使用同版本，命令脚本面向 macOS/Linux。需要网络或已缓存的 Dart/Flutter 依赖。

```sh
cd auto_module
./tool/bootstrap.sh                  # 离线追加 --offline
export PATH="$PWD/bin:$PATH"
cd ..
gx create invoice_demo --layout workspace --apps mobile,desktop
cd invoice_demo
gx add module invoice --base /invoices
gx add page invoice.detail --path '/invoices/:id' --param id:int --query 'source:String?' --external
gx add action invoice.refresh --param id:int
gx generate
gx doctor --check
flutter analyze --no-pub
cd apps/desktop && flutter run -d macos
```

单包：`gx create demo --layout single`，之后用相同的 add / generate 命令。`gx --help` 查看命令；`GX_OFFLINE=1` 使用缓存。新建项目已有最小首页；不会自动把所有路由公开到菜单。`gx add` 创建一次性业务代码，批量编辑完后执行 `gx generate`。

## 已有 Flutter 项目

在项目根执行，建议先保存工作区快照。只对可信项目运行构建器。

```sh
gx init --adopt --dry-run     # 只读预览
gx migrate                    # 等同 gx init --adopt
gx doctor --check
flutter analyze
flutter run -t lib/main_gx.dart   # workspace 先 cd apps/mobile 或 apps/desktop
```

接管会增补依赖，生成并构建独立 GX 入口，**不替换原 main.dart**。识别到简单的 `runApp(const MyApp())` 时会将原根组件嵌入 GX 首页。自定义异步启动、已有路由树、旧业务模块、既有 DI 初始化与第三方深链需要人工对接，详见 [工程架构](docs/01-architecture.md)。不要将原理提案里的命令全部当作已实现 API。

## 文档与检查

- [核心原理：原始设计](docs/00-core-principles.md) · [当前实现与迁移](docs/01-architecture.md) · [Skills 与 MCP](docs/02-ai.md)
- 参考：[路由优化](docs/reference/05-routing-optimization.md) · [架构原理](docs/reference/06-architecture-principles.md) · [路由体系](docs/reference/07-routing-architecture.md)
- 包：[Runtime](packages/runtime/gx_runtime/README.md) · [Builder](packages/builders/gx_builder/README.md) · [Drift](packages/tooling/gx_database_tools/README.md)

各包内执行 `dart analyze` 和 `dart test`（Flutter 包使用 `flutter test`）。`./tool/v02.sh` 验证两端 Shell、Navigator 与会话，`./tool/legacy_plugins.sh` 验证旧路由、插件与失败回滚。`./tool/integration.sh` 构建双端与单包示例；`./tool/migration.sh` 迁移真实 Flutter 模板并做导航测试。两者均使用临时目录，MCP 测试需要 Python 3。可设置 `GX_OFFLINE=1`。未在本仓库安装全局 CLI 或修改 AI 客户端配置。
