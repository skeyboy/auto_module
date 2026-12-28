# auto_module · GX 0.1

Flutter 模块化工程基座。`gx create` 和 `gx migrate` 都会配置 **get_it + injectable + auto_route**、各自生成器、GX builder 与运行时。支持 Flutter 单包和 Pub Workspace；框架包独立维护依赖，生成项目通过相对 path 引用框架，移动目录后请同步调整路径。当前为源码分发版本。

## 安装与新建

开发环境 Dart 3.14 / Flutter 3.50，使用官方 `material_ui`；建议使用同版本，命令脚本面向 macOS/Linux。需要网络或已缓存的 Dart/Flutter 依赖。

```sh
cd /Users/lee/Desktop/auto_module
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
- 包：[Runtime](packages/gx_runtime/README.md) · [Builder](packages/gx_builder/README.md) · [Drift](packages/gx_database_tools/README.md)

各包内执行 `dart analyze` 和 `dart test`（有 test 时）。`./tool/integration.sh` 构建双端与单包示例；`./tool/migration.sh` 迁移真实 Flutter 模板并做导航测试。两者均使用临时目录，MCP 测试需要 Python 3。可设置 `GX_OFFLINE=1`。未在本仓库安装全局 CLI 或修改 AI 客户端配置。
