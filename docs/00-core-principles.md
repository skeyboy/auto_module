# 08 · Flutter 模块化框架与 CLI 设计提案

**状态：设计稿，未实现。** `gx`、`@Gx…`、清单及生成文件均为拟议接口。目标是让开发者只维护业务声明，框架负责装配，不另造 DI、路由引擎或 ORM。

## 1. 现状和选择

01、03 说明接口和角色差异，02、04 是早期规划，05–07 及源码更接近当前实现。不要把早期单端原型的缺口当作当前任务。当前根 pub workspace 有 7 个基础包、8 个业务包和 2 个应用。07 记录 desktop 50 条 URL、mobile 32 条，admin 仅桌面。以实际导出的清单作为迁移基线，不把数量当作正确性证明。

| 现有实现 | 问题 | 建议 |
|---|---|---|
| `apps/*/lib/bootstrap/{di,bootstrap}.dart` | 每端重复维护依赖、微包和模块列表；DI 先 auth，导航先 home | 一份模块清单，分别计算依赖顺序与展示顺序 |
| `gxk_module_game` 的 router、contributor、navigator 和 `gxk_contracts` | 页面参数、路径和调用方法分散，`categoryId` 对应 `cateId` 不能靠猜 | 以页面注解和构造函数生成契约与适配器，保留别名 |
| `gxk_routing/.../external_router.dart` 与两端 Shell | URL 入口检查权限，直接 push 和 `setActiveIndex` 不经过该入口 | 共享策略执行器，分别接入页面、Tab、外链与公开动作 |
| `gxk_database/lib/src/gxk_database.dart` | 7 表、5 DAO、schema v2，`from < 2` 手工建 4 表 | 先保存历史快照，再为增量变更生成逐版本迁移 |

**本仓库保留 monorepo**：桌面与移动端需要不同的编译依赖和 Shell。单应用、小团队可选单包模块化单体，仍沿用相同的注解、契约和命令。不要为了支持两种布局维护两套模板逻辑。

## 2. 框架边界

- `gx_cli`：纯 Dart 可执行程序，`args` 解析命令，`yaml_edit` 精确修改受管配置，调用 Flutter、build_runner 和 Drift 工具。可独立发布，保证空目录可创建项目。
- `gx_annotations`：常量注解，不依赖 Flutter 或应用。`gx_codegen`：基于 analyzer 的构建期扫描器和渲染器，作为 CLI 依赖，不打进应用。第一版不写跨包 builder。
- 运行时先复用 `gxk_contracts` 中的路由类型、`AppModule` 和 `gxk_routing`。要创建其他项目时，仅提取通用接口、注册表、调度器和 Guard 适配器为 `gx_runtime`；用户、角色、域名、登录页、业务仓库通过宿主接口注入，不复制 GXK 业务。
- 两个布局适配器把同一模型映射到文件。workspace：`packages/modules/<prefix>_module_<id>`、`packages/<prefix>_contracts`、`packages/<prefix>_database`、`apps/<target>`；single：`lib/modules/<id>`、`lib/contracts`、`lib/database`、`lib/app`。单包用 analyzer 规则禁止跨模块实现 import；无法提供独立包级隔离。单包使用一个 `@InjectableInit` 和一个应用路由生成入口，不重复创建微包。

### 声明的所有权

```yaml
# gx.yaml（现有项目示意）
layout: workspace
prefix: gxk
apps:
  mobile: {initial: home.index, tabs: [home.index, discovery.rank, discovery.topics, community.index, membership.me]} # 示意 ID
  desktop: {initial: home.index}
features: {database: drift}
```

```yaml
# 模块目录/module.yaml
id: invoice
targets: [mobile, desktop]
basePath: /invoices
requires: [session, database]
provides: [invoiceReader]
guards: [auth]
```

根配置管理布局和宿主展示；模块声明归属、目标端、能力和默认策略；页面构造函数管理参数；Guard 类管理行为；Drift 表类管理列。每种事实只维护一次。Tab 使用路由 ID 而非模块 ID，一个模块可以贡献多个 Tab。Shell 的图标、布局和文案由宿主控制。

## 3. CLI 使用流程（拟议）

```bash
gx create shop --layout workspace --apps mobile,desktop
cd shop
# 或 gx create shop --layout single --apps mobile
# 现有项目改用 gx init --adopt --dry-run，确认映射后再去掉 --dry-run
gx add module auth --provides session # 已有会话实现时跳过；接入实际登录逻辑后启用受保护页面
gx add database --engine drift
gx add module invoice --targets mobile,desktop --requires session,database
gx add page invoice.detail --path '/invoices/:id' --param id:int --query 'source:String?' --guard auth
gx add guard owner --module invoice
gx add action invoice.refresh --guard auth
gx db add table invoices --module invoice
gx db add dao invoices --module invoice
# 编辑生成的表定义后
gx db diff
gx db migrate create add_invoices
gx generate
gx db verify
gx doctor --check
```

`create` 调用 `flutter create` 生成平台工程并初始化模板；`add module` 创建分层骨架、入口、DI、测试和清单，更新根 workspace、目标 app 的路径依赖；`add page` 写一次页面源文件，之后以源文件为准。`add database` 在已有库时接管而非重建，保留 SQLite 编译 hooks 和平台目录。默认 add 后同步受影响包，可 `--no-generate` 批处理。

所有变更先算计划，校验名称、路径、冲突和版本；支持 `--dry-run`、幂等重跑。区分一次性脚手架、受管 YAML 节点、全量生成文件，禁止覆盖用户业务和历史迁移。生成前暂存受管文件，失败恢复本次写入并报告外部工具遗留输出。`doctor --check` 只读对比，不自动修复。

## 4. 自动装配和生成顺序

1. CLI 发现模块清单，按 target 过滤，解析 `requires → provides`。能力只是装配约束，不生成模块间 import。每端校验缺失/重复提供者、循环依赖和不存在的 Tab。基础设施与业务 DI 按依赖拓扑排序，同层按稳定 ID；首页与 Tab 顺序独立配置。
2. 同步 pubspec，根执行 `flutter pub get`。扫描手写声明，不扫描生成文件。首次生成允许未生成的路由类暂时未解析，但参数、注解和公开类型必须可解析；脚手架提供最小可解析入口。
3. CLI 在内存构建 `ModuleSpec / RouteSpec / ActionSpec / GuardSpec`。**不要让 contracts 的 builder 读取依赖它的业务包**。由 CLI 先写契约包的独立 Dart 源文件和导出表，只引用契约或基础类型；模块私有 DTO、Widget、上下文不得泄漏。按依赖顺序生成基础包，再写模块 router、contributor、Navigator 实现和 DI 入口，逐包运行现有 build_runner。保持 `.gr.dart`、`.config.dart` 等由原生成器独占。
4. 最后写每端完整的 injectable 注解入口和 `registeredModules()`，再跑 app 生成。沿用先注册 `RootStackRouter` → 初始化 DI → 恢复会话 → 安装路由与策略 → 启动深链的顺序，路由表延迟求值。生成器不自动推断业务实现；已有 `@Singleton(as: …)` 等注册仍由 injectable 处理。
5. 输出每端 `routes.json`（ID、URL、参数、默认值、访问范围、Guard、返回类型）与 `actions.json`，可用于文档和兼容性 diff；不是远程执行入口。增量生成按输入摘要及下游依赖失效。连续生成两次应零差异。

## 5. 一次声明，生成三种调用方式

```dart
@RoutePage()
@GxRoute(name: 'detail', path: ':id', external: false)
@UseGuards([OwnerGuard])
class InvoiceDetailPage extends StatelessWidget {
  const InvoiceDetailPage({
    super.key,
    @PathParam('id') required this.id,
    @QueryParam('source') this.source,
  });
  final int id;
  final String? source;
  // build 略
}
```

- 从所在模块取 `invoice`，合成稳定 ID `invoice.detail` 和 `/invoices/:id`。省略 name 时将 `InvoiceDetailPage` 去模块前缀与 Page 后缀转为 `detail`；省略 path 时使用 `basePath/detail`，动态段必须明确。绝对路径原样保留，支持现有 `/search`。重命名不应静默破坏已发布 ID，兼容检查要求显式别名或版本变更。
- 复用 auto_route 的参数注解，构造函数决定类型、必填和常量默认值。路径变量必须一一绑定且不可空；query 可用别名。沿用 String/int/bool/enum/list codec，列表仅用于 query；其他类型须显式 codec。`key` 忽略，服务走 DI，不允许 URL 决定注入类型。未标注的必填参数若无法由 URL 构造则拒绝发布该 URL。静态段优先，`/games/hot` 先于 `/games/:articleId`；同形动态路径、同名 ID、冲突的 auto_route 类名均报错。
- 生成 `InvoiceDetailArgs`、URL 构造器、`InvoiceNavigator` 接口、模块内实现、`AutoRoute` 配置、`RouteUrlSpec`、参数解码与 invoker。auto_route 继续生成 `InvoiceDetailRoute`。老 `GameNavigator.openGameDetail(String articleId)` 等通过显式方法映射保持原签名，不强行改为命名参数。

```dart
await getIt<InvoiceNavigator>().openDetail(id: 42, source: 'list');
await routes.openByName(module: 'invoice', name: 'detail', args: {'id': 42});
await routes.openPath('/invoices/42?source=list'); // 应用内部
```

三者都转成同一类型化请求；动态参数缺失、类型不符或包含未知字段时返回结构化失败。对其他模块可见不等于允许 OS 深链，示例外链被拒绝。**分开公开 Navigator 和内部执行器**：公开方法 → 调度器 → Guard → 私有 executor → push/切 Tab，不能让 invoker 再调公开 Navigator 形成递归。区分已受理与页面 pop 返回值，保留现有 `Future<void>` 兼容层，需结果的新增方法提供 `Future<T?>` 或独立结果句柄。

业务函数不伪装成路由。普通跨模块查询优先注入 `InvoiceReader`；只有显式 `@GxAction(name: 'refresh')` 的公开方法才生成类型化客户端和 `invoice.refresh` 白名单调用器，支持 `Future<T>`、参数校验和同一 Guard 链。默认仅进程内调用，不导出任意对象方法，不把 URL 映射到写操作。

## 6. Guard / middleware 规则

将现有 `RouteMetadata` 布尔值适配为有序策略，而不是每增加一个权限就改 `ExternalRouter.open`。区分入口来源与身份：外部入口固定标记 external，绝不从 query 接收来源、用户或角色。

| 规则来源 | 编译结果 |
|---|---|
| 全局 | 目标端可用性、外链白名单、参数验证先于业务逻辑 |
| 模块 `guards: [auth]` | 整个模块继承，页面只追加，不允许隐式取消 |
| `admin` 模块策略 | 仅 desktop，禁止外链，`admin` 自动补齐前置 `auth` |
| `@UseGuards([OwnerGuard])` | 解析注册 ID，注入依赖，传入已校验的 `id`；缺少所需字段时报错 |
| `gx add guard owner` | 生成 Guard 骨架、注册、测试；未实现默认拒绝，不猜归属业务逻辑 |

规则用显式模块 ID、路由 ID 或有边界的路径段匹配，不靠类名含 `Admin` 推断。按阶段和 `dependsOn` 排序，同阶段稳定去重（含配置）；缺失、冲突、依赖环直接构建失败。新路由默认不开放外链；旧 `RouteMetadata.externalDeepLink` 默认 true，迁移要逐条固化原值。登录页须允许匿名且禁止重定向回自身。

`Guard.check(context)` 返回 `allow / deny(reason) / redirect(target)`，异步异常或超时拒绝。按顺序短路，鉴权与跳转副作用分离。仅保存已验证的内部目标和原始来源，登录后一次性重放并重新鉴权，限制重定向次数。服务端仍须独立做权限校验。

**入口覆盖**：外链经 normalizer 和 registry；内部 URL、具名路由和 Navigator 经同一调度器；auto_route 的页面 Guard 兜底直接 push/replace；Shell 点击、快捷键、Tab 根 push 和恢复选中态统一走 `selectGuardedTab`，通过后才 `setActiveIndex`。受保护 Tab 不预加载敏感内容，退出登录或角色变更时退回允许页。用单次导航上下文复用本次决策，绑定目标、参数和会话版本，不设置全局跳过开关。禁止业务代码直接切 Tab。过渡期旧 invoker 与新 executor 按路由 ID 二选一。

## 7. Drift：模块拥有业务，数据库包拥有 schema

维持一个物理数据库，表和 DAO 按 `gxk_database/lib/src/features/<module>/` 分区；模块依赖 database，database 不反向 import 模块。CLI 汇总生成 `@DriftDatabase` 入口、DAO 注册和导出。共享 schema 在两端保持一致；若要求某端彻底不包含某域数据，需独立数据库和版本线，不能同版本不同表。

1. 接管时冻结当前 v2 schema，通过历史代码或可信旧库获取 v1，保留原 `1→2`。无可信 v1 样本则标明未验证，不伪造快照。
2. 配置 Drift schema 导出和逐版本工具。`db diff` 比较最后发布快照和当前表，`migrate create` 一批变更只升一次版本，例如 v2→v3，生成版本快照、迁移步骤和测试。历史步骤引用对应版本 schema，不使用未来版本的表定义。
3. 新表、可空列等无歧义变更生成步骤；重命名、删列、类型变化、非空回填、唯一约束冲突必须显式映射并人工确认，未完成阻止发布。新库直接创建最新 schema；旧库按版本逐步执行，失败回滚，禁止删库重建或静默降级。
4. `db verify` 用临时 SQLite 测全新建库、v2→v3、可获得的 v1→v3、数据保留、索引/外键和重复打开。CLI 不直接操作用户设备库；应用打开数据库时才执行已打包迁移。

## 8. 实施与验收

1. **只读接管**：`init --adopt` 和 `doctor` 导出两端基线，对照 07 和 bootstrap 测试，记录公开签名、别名、Tab 与访问策略。无法推断的自定义 invoker 保留手写适配。
2. **先自动装配**：实现 create、add module、generate 和两种布局的最小样例；验证 desktop 有 admin、mobile 无 admin 依赖，根路由仍为 home，DI 可解析，二次生成无变更。
3. **路由试点**：game 覆盖静态优先、字符串 ID、query 别名；admin 覆盖内部专用、角色和 `days=7`。逐路由比较新旧 URL 双向解析、导航行为及权限。测试匿名、普通用户、管理员从外链、直接 push、类型化调用和 Tab 进入，拒绝时不得执行目标，允许时只执行一次。
4. **数据库与动作**：独立验证迁移链和动作白名单，再推广剩余模块。CI 执行生成一致性、`flutter analyze`、相关包 `flutter test`、两端 bootstrap/Shell 及迁移测试。不要用生成结果自身作为唯一测试期望。

首个可交付闭环：新增一个带 `:id`、登录限制和缓存表的模块，两端可用，调用方只依赖契约，不手改应用 DI、路由表或数据库注册列表。
