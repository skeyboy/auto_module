---
name: gx-database
description: 为 GX 项目规划和验证 Drift 表、DAO 及增量迁移。用于数据库变更、版本升级或迁移检查。
---

先读框架 packages/tooling/gx_database_tools/README.md 和项目 database/gx.json。只对受支持的增量操作使用生成器。没有数据库才执行 `gx add database`。新表示例：`gx db add table invoices --module invoice`，`gx db add dao invoices --module invoice`，`gx db diff`。

向用户解释差异并确认历史数据影响后，执行 `gx db migrate create add_invoices`、`gx db verify`，核对历史升级与新建库测试。不要改写已发布的迁移、删除用户库或在生产环境运行测试。复杂类型变更、回填、重命名和删除需单独设计并提供旧库样本，不假设自动安全。汇报版本线、测试与未覆盖的风险。

0.2.0：新增可空列可用 `gx db add column users name:text`，显式映射用 `gx db map column users name --to title:text`。先对真实副本确认 int/text 可无损往返，保留 `001`、NULL 与越界样本，任何失败都不得用删库或重建历史绕过。

## 验证边界

在生成项目根执行命令，不在 `database/` 内运行 `gx db`。工具包测试在框架根的 `packages/tooling/gx_database_tools` 内执行 `dart test -r expanded`，用临时 SQLite 校验跨版本升级和有损转换回滚。验收包括 `user_version`、原值、NULL、自增水位与重复打开。不要将 CLI 的文件快照回滚当成设备数据库备份。`example` 默认不含生产数据库，新增迁移演示优先使用临时副本。
