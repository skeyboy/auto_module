# 框架建议复核与修复记录

复核基线：`dbd6b7a`，框架包各自解析依赖，CLI 创建的业务项目才可选 Pub Workspace。`watch` 是构建工具，不在已运行的 Flutter 进程中热安装模块。以下区分旧有能力、修复与明确边界。

| 建议 | 执行判断与落点 |
|---|---|
| P0 全局引用 | 原 `assembly.dart` 已按目标端校验能力图、同形路径和部分 Guard；但把文件名当作实际注册，遗漏间接依赖。新增 `gx_contract_validator`，按端先收集再验证，全部通过后写契约与宿主。`doctor --check` 与生成共用验证器，前者不重新编译，不会发现尚未反映在元数据中的任意源码改动。 |
| P1 安装原子性 | 保留同步 `installModules`，恢复路由、Action、Guard、模块策略及 revision 回调，逆序撤销同一 `GxServices.register` 的新增绑定。生成宿主另用名为 `gx.bootstrap` 的 GetIt 作用域包住插件、路由、Injectable 与模块初始化，失败等待移除作用域。避免重置宿主已有绑定。 |
| Guard 递归 | 运行时和验证器使用显式栈，依赖优先、稳定去重、检测环；不设任意业务数量阈值。 |
| P2 参数 | 旧 builder 虽然生成了默认表达式，但校验先于 handler，真实运行时可能在缺参时拒绝。改为在 Guard 前解码。枚举和字符串列表使用可选元数据，不引入第三方依赖；保留现有基础类型 API。 |
| P3 分发清单 | 原发布脚本已比对白名单；缺的是自动更新。改成维护期发现、显式同步、发布前只读检查。已安装的 CLI 不扫描用户的文件系统。 |
| Action 重放 | 不接受登录即自动执行写请求。仅为白名单中的幂等无参动作提供显式暂存及人工确认的一次性重试，原 `registry.invoke` 仍然不重放。 |
| Riverpod | 原共享容器保持默认；可为指定模块注册独立容器。独立 Riverpod 状态不等于为各模块自动隔离 GetIt，跨模块服务仍经显式契约共享。 |
| MCP | `gx_mcp_protocol` 只依赖 Dart MCP SDK，注入工具回调；`gx_mcp` 保留 CLI 桥接、目录与授权规则。 |

## 构建时检查

1. `gx generate` 准备构建所需的空契约入口和路由输入，构建各模块后解析 `.gx.json` 与 `guards/*.dart`。能力提供者冲突、缺失、环只在同一个端内判断。静态段与参数段可并存，同形动态路径不能重复。
2. `registerGuard` 中直接在第一个注册器参数调用 `addGuard('文件名', callback, dependsOn: ['signed_in'])`。条件分支或动态表达式不能作为已注册的证据。`addModuleGuards` 是引用，不是 Guard 定义。动态宿主可声明 `externalGuards: [tenant]`（项目级或模块级）；声明不会创建或绕过 Guard，应用仍须在第一次调用前真实注册，否则运行时拒绝。
3. 动态拼接的 `registry.open(id)`、自定义服务和任意函数中的引用无法由声明表完全推断。跨模块优先使用生成的 Navigator。`doctor` 不推断另一个进程是否存在“脏模块”；直接 GetIt 操作、已存在对象的内部变更、文件和 HTTP 副作用需要宿主补偿。同步安装器不可启动未等待的异步安装；异步资源释放请使用宿主作用域。不要让安装器修改 GetIt 作用域层级。

## 默认值、列表与枚举

```sh
gx add page shop.filter --query page:int=1 --query 'tags:List<String>?' --separator 'tags=|'
gx add action shop.reset --param force:bool=true
gx generate
```

列表路由参数只能在 query 中，分隔符由 `@GxRoute(separators: {'tags': '|'})` 声明。URL 示例 `/shop/filter?tags=red%7Cblue`；一个键只出现一次，元素本身不要包含选定分隔符。传类型化参数时直接传字符串列表。基础常量默认值只填补缺失键，不用来吞掉非法值。AutoRoute query 需要可空或有默认值。

枚举来自真实 Dart 声明，例如在 `ShopFilterPage` 同一文件声明 `enum Status { draft, active }`，构造函数加 `@QueryParam('status') this.status`，配套 `final Status? status;`。构建器提取成员，按名称解码；Navigator 生成独立的 `ShopFilterStatusValue`，不让契约依赖页面。仅支持公开非泛型枚举和原始类型常量默认值。日期范围、嵌套对象、列表或枚举非空默认值不在本次范围。AutoRoute 参数名与字段名保持一致。请一起升级 runtime、annotations、builder、CLI，并对旧项目重新运行 `gx generate`。

## 会话和容器

`session.registerReplayPolicy('catalog.refresh', ActionReplayPolicy.onceAfterConfirmation)` 后，显式调用 `session.invokeWithReplay(registry, 'catalog.refresh')` 时只有会话 Guard 的登录挑战能留下请求。登录后展示 `session.pendingAction`，由用户决定是否调用 `session.replayPendingAction(registry, request, confirmed: ...)`。不缓存任意参数或令牌；先消费后执行，再次经过 Guard。不要为支付、下单或其他非幂等操作开启。

启用 state 插件后，宿主可通过 `GetIt.I<GxModuleContainerRegistry>()` 注册独立容器，在对应子树使用 `GxModuleStateScope`。未注册模块回退至共享容器；默认 borrowed，显式 owned 时由注册器释放，先卸载组件再移除容器。

## 维护与复测

- 包目录变化后运行 `./tool/release.sh --sync-catalog`，检查 Git 差异；普通 `./tool/release.sh` 和 `dart tool/catalog_test.dart` 不改写仓库清单。
- 在仓库根运行 `./tool/bootstrap.sh`、`./tool/parameter_check.sh`、`./example/check.sh`。新增测试还分布于各工具和运行时包的 `test/`。`gx_mcp_protocol` 的假后端测试独立于 CLI，`python3 tool/mcp_smoke.py "$PWD/example"` 验证真实 stdio 桥接。
- Token 生命周期：原 `AuthTokenStore.restore()` 已是异步；本轮不把同步 save/clear 强制改成异步，以免破坏已有实现。宿主应等待恢复完成，失败按未登录处理，持久化失败另行上报，不在 CLI 或日志里保存令牌。
