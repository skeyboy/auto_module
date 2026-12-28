---
name: gx-database
description: 为 GX 项目规划和验证 Drift 表、DAO 及增量迁移。用于数据库变更、版本升级或迁移检查。
---

先读框架 packages/gx_database_tools/README.md 和项目 database/gx.json。只对受支持的增量操作使用生成器。没有数据库才执行 `gx add database`。新表示例：`gx db add table invoices --module invoice`，`gx db add dao invoices --module invoice`，`gx db diff`。

向用户解释差异并确认历史数据影响后，执行 `gx db migrate create add_invoices`、`gx db verify`，核对历史升级与新建库测试。不要改写已发布的迁移、删除用户库或在生产环境运行测试。复杂类型变更、回填、重命名和删除需单独设计并提供旧库样本，不假设自动安全。汇报版本线、测试与未覆盖的风险。
