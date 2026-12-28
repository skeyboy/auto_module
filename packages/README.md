# GX 包边界

按**谁需要安装这个包**划分。目录名不是 Dart 包名，`package:gx_runtime/...` 等 import 保持不变。

| 目录 | 包 | 使用场景 |
|---|---|---|
| tooling | [gx_cli](tooling/gx_cli)、[gx_operations](tooling/gx_operations)、[gx_legacy](tooling/gx_legacy)、[gx_database_tools](tooling/gx_database_tools) | 开发机安装 CLI，后三者为 CLI 的直接依赖，不引入 Flutter 应用 |
| tooling | [gx_mcp](tooling/gx_mcp) | 可选 AI 服务，依赖 gx_cli，CLI 不反向依赖 MCP |
| tooling | [gx_contract_validator](tooling/gx_contract_validator)、[gx_mcp_protocol](tooling/gx_mcp_protocol) | 契约验证与 MCP 协议 |
| runtime | [gx_core](runtime/gx_core)、[gx_runtime](runtime/gx_runtime)、[gx_routing](runtime/gx_routing) | 创建后应用与业务模块的 dependencies，提供共享类型、模块注册与 Flutter 导航 |
| runtime | [gx_annotations](runtime/gx_annotations) | 页面与动作源码使用的轻量注解，业务模块及 single 项目使用普通 dependencies |
| builders | [gx_builder](builders/gx_builder) | 业务模块及 single 的 dev_dependencies；配合 build_runner，绝不作为运行依赖 |
| plugins | [gx_network](plugins/gx_network)、[gx_l10n](plugins/gx_l10n)、[gx_state](plugins/gx_state) | `gx add network/l10n/state` 后宿主按需引入 |

## 依赖方向

```text
gx_mcp → gx_cli → gx_operations / gx_legacy / gx_database_tools
业务模块 → gx_annotations、gx_core、gx_runtime、gx_routing、<name>_contracts
宿主 → 已选业务模块、<name>_contracts、运行时、已安装插件
gx_routing → gx_runtime → get_it
构建期 → gx_builder、build_runner、injectable_generator、auto_route_generator
```

`gx_cli` 写入依赖声明，不直接加载 Flutter 包或构建器。框架各包保持独立 pub 解析，避免 CLI 分析器和应用 builder 的 analyzer 约束冲突。`<name>_contracts`、`gx_database` 是各项目生成的本地包，不属于框架发布清单。应用使用 Drift 不需要将 `gx_database_tools` 加入自己的 dependencies。

新增应用侧包时执行 `./tool/release.sh --sync-catalog` 同步清单，运行 `./tool/bootstrap.sh`、`./tool/release.sh` 和 `./example/check.sh`。详见 [发布与迁移](../docs/05-publishing.md)。

## 包页面维护

发布时逐包读取 `README.md`、`CHANGELOG.md` 和 `example/`，不是直接使用仓库首页。新增公开 API 请同时写 `///`，变更行为时同步修改示例和当前版本记录。提交前执行 `./tool/release.sh`，并按 [发布清单](../docs/05-publishing.md) 审核最终候选包。
