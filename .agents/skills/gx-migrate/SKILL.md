---
name: gx-migrate
description: 将已有 Flutter 单包或 apps/mobile、apps/desktop workspace 接入 GX、GetIt、Injectable、AutoRoute。迁移或升级前使用。
---

1. 确认应用根目录和原有启动流程、DI 容器、路由与依赖锁。保留用户未提交内容。先调用 MCP gx_migration_plan 或 `gx init --adopt --dry-run`；不可直接覆盖 main.dart。
2. 明确本次会写哪些 pubspec、派生入口和生成物。获得授权且工程可信后运行 `gx migrate`。不要强行覆盖旧版生成器依赖或重置 GetIt。若原项目有复杂启动逻辑，保留原 bootstrap 并显式协调原初始化与 GX 路由；需要隔离时使用 `bootstrapGx(container: GetIt.asNewInstance())`。
3. 检查 `lib/main_gx.dart`、`lib/gx_di.config.dart` 和 `gx_manifest.json`；给旧模块逐个迁移，不将旧目录当作 GX 源文件。验证旧入口没有被更改，新增 @injectable 实例能解析，AutoRoute 强类型 push 和 path 都通过相同 Guard。运行 `gx doctor --check`、`flutter analyze`、原应用测试及 `flutter run -t lib/main_gx.dart`（有设备时）。
4. 回报实际运行的检查；不要把“生成平行入口”描述成所有历史业务已自动转换。切换生产入口前需要单独审核原有初始化、鉴权、原生深链和 Tab 行为。

0.2.0：接管后先执行 `gx convert --dry-run`，核对路由冲突和权限，再按授权运行 `gx convert` 并 `gx generate`。只生成安全子集，workspace 仅扫描报告；禁止为通过测试移除 legacy_review。

## 迁移后验收

检查 `gx.yaml` 的 packageSource、各端依赖与 `externalGuards`。使用同一 checkout 的旧路径可由 `gx generate` 纠正；自定义 path/git 来源先征求确认。检查参数别名、默认值和列表分隔符，尤其注意旧路径与新 ID 的对应；不要把无法推断的权限视为公开。用临时工程跑 `./tool/migration.sh` 和 `./tool/legacy_plugins.sh`，核对旧入口内容、失败回滚和生成报告。启动事务不会回滚外部数据库、HTTP 或已有服务内部修改。
