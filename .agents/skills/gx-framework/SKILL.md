---
name: gx-framework
description: 维护 auto_module Dart/Flutter 框架的 CLI、注解、builder、运行时与 MCP，跨包变更时使用。
---

读 README、packages/README.md、docs/05-publishing.md、docs/00-core-principles.md 与相关包测试。原理文档是方向，不是可用 API 的保证。明确变化属于声明、编译期、装配期还是运行时。先列出受影响生产者和消费者：注解 → gx_builder → .gx.dart/.gx.json → gx_cli → gx_runtime。MCP 只能包装结构化白名单操作，不添加通用进程执行工具。

对改动包执行 dart format、dart analyze 和 dart test（若有测试）。在临时 single 与 workspace 项目生成并二次生成比对，检查平台隔离；必要时运行 `python3 tool/mcp_smoke.py <应用根>`。保持用户代码与生成代码分离，不要提交 .dart_tool 或临时项目。

## 最新验证链路

以 `docs/06-framework-review.md` 为准。按影响选择测试：

- 生成与元数据：`packages/builders/gx_builder` 使用真实 runtime 联测；`packages/tooling/gx_contract_validator` 检查每端 Guard、能力图、占位符；`gx_cli` 的 generate/doctor 必须共用规则。运行各包 `dart test`，根目录执行 `./tool/parameter_check.sh`。
- 启动异常：核对 `bootstrapInScope` 的宿主隔离与同步 `installModules` 回滚，验证原绑定不丢失、失败后能重试。外部副作用不能假设可撤销。
- 会话及容器：分别在 `packages/runtime/gx_routing` 与 `packages/plugins/gx_state` 运行 `flutter test --no-pub`。交互复现参见 gx-example；协议变更参见 gx-mcp；发布清单参见 gx-release。
