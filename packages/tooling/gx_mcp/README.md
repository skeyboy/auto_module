# gx_mcp

Expose GX project metadata to a Model Context Protocol client over stdio. Each server instance works with one project and defaults to read-only tools.

这是开发机命令，不是 Flutter 运行时依赖。每个进程只绑定一个项目目录，目录约束不是操作系统沙箱。

## Installation

Dart SDK ^3.12.0. For the hosted release:

```sh
dart pub global activate gx_mcp
```

## Client permissions

```sh
gx-mcp /absolute/path/to/project
```

Configure this command in your MCP client; stdout is reserved for protocol messages. `gx_modules`, `gx_routes`, `gx_doctor`, `gx_migration_plan` and `gx_conversion_plan` are read-only. Run `gx generate` first for current route metadata.

- `--write` adds module, page, login, legacy and object guard, action, Retrofit interface and interceptor scaffolding.
- `--build` separately enables `gx_generate`, which **executes project build code**. Grant it only to trusted checkouts.

No tool performs a database migration or publishes packages. Use separate server instances for different projects.

See the **Example** tab for a standalone walkthrough.
