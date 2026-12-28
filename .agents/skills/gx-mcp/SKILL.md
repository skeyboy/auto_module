---
name: gx-mcp
description: 配置或诊断 GX 的 MCP stdio 服务、工具权限和协议适配，验证只读工具、受控写入与构建。
---

先读 `docs/02-ai.md` 和 `mcp.example.json`。相对路径以框架根为准。客户端必须指定绝对应用根（含 gx.yaml），而非 packages 或单端 apps 子目录。不要直接改用户全局 MCP 配置。

- 默认只读：`gx_modules`、`gx_routes`、`gx_doctor`，接管前用 `gx_migration_plan`，已接管后用 `gx_conversion_plan`。先核对清单是否已生成。
- 仅明确授权后才启动 `--write` 允许脚手架；执行项目代码另需 `--build` 和可信工程。不要将任意 shell、路径、发布命令或数据库迁移暴露为工具。遇到缺权限时报告所需操作，不改变默认值。
- 协议和参数解析改 `packages/tooling/gx_mcp_protocol`，真实工具编排改 `packages/tooling/gx_mcp`。stdout 只能承载协议消息，日志写 stderr。工具并发冲突应返回错误，不重复提交写入。
- 验证：在协议包内 `dart test`，两个包分别 `dart analyze`，框架根 `python3 tool/mcp_smoke.py "$PWD/example"`。报告实际工具集与未验证权限，不记录令牌或业务载荷。
