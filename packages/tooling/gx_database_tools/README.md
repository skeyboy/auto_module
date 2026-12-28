# gx_database_tools

Scaffold a Drift database package and verify incremental SQLite migrations. Developers normally use `gx db`; use `runDatabase` to integrate the same commands into another Dart CLI.

仅适用于本地开发工具，不是应用数据库驱动。示例演示 CLI；作为库使用时请先阅读下方历史兼容性与数据保护约束。

## Installation

Dart SDK ^3.12.0. For the hosted release:

```sh
dart pub add dev:gx_database_tools
```

## Usage

独立 Dart CLI 库，要求 Dart ^3.12.0、可用的系统 SQLite 和可信的项目根目录。调用方负责解析命令、接入依赖和处理异常；请串行执行。默认需要网络，缓存齐全时设 `GX_OFFLINE=1` 令首次依赖解析使用 `dart pub get --offline`。

```dart
import 'dart:io';
import 'package:gx_database_tools/gx_database_tools.dart';

Future<void> main(List<String> args) => runDatabase(Directory.current, args);
```

依次传入空格分隔后的参数（不含 `gx db`）：

```
init
add table users --module user
add dao users --module user
diff
migrate create add_users
verify
```

- `init` 只在不存在或空的 `database/` 创建独立 `gx_database` 包，v1 为空。不会接管已有数据库，也不修改外层 workspace。宿主自行添加指向该目录的 path 依赖和 `drift` 依赖；宿主自行配置 SQLite 和平台路径。
- 表和 DAO 位于 `database/lib/src/features/<module>/`；名称用小写 snake_case。DAO 必须与已有表同模块。写入命令运行 build_runner 和 analyze。未迁移的表会进入注册列表，不要在 `verify` 通过前运行或发布应用。
- `diff` 比对 `gx.json`、各版本 Drift 快照的建表 SQL 和受管源文件，列出待发布表及字段操作。`migrate create` 冻结操作、升一版并生成迁移测试及 `drift_schemas/drift_schema_vN.json`。CLI 不接触设备库；应用打开时执行迁移。
- `verify` 拒绝未发布变更，重新导出最新 Drift schema 比对，在内存 SQLite 上测试新建、各历史版本升级、重开、结构及完整性。自定义字段版另检查非空值、NULL、ID 和自增水位。历史夹具不是实际用户库，上线前请备份并用生产数据副本演练。

### 0.2.0 字段与映射

原 GX 0.1 项目直接继续使用，不要重新 init。以下可接在上述 users 示例之后：

```
add table notes --module user --column body:text --column rating:real --column attachment:blob
add column users display_name:text
add column users points:int
migrate create fields
map column users display_name --to title:text
map column users points --to points:text
diff
migrate create rename_and_convert
verify
```

- `--column 名称:类型` 可重复。仅支持可空 `text/int/real/blob`，历史行新增字段为 NULL。SQL 名用小写 snake_case，Drift getter 用 lowerCamelCase。固定 `id INTEGER PRIMARY KEY AUTOINCREMENT` 不可映射。DAO 仍只读 `all()`。
- 必须显式指定旧列及目标名和类型，可同时改名和改类型。仅允许同类型改名（SQLite ≥3.25）和 `int ↔ text`。类型变更先检查已知 DDL、存储类型和逐值转换往返一致性，再复制到新表并保留自增水位；如 `001`、越界整数、非数字文本转 int 将使打开失败，跨版本升级整体回滚，不会自动清库。修正来源数据或重新设计迁移后重试。重建需要额外磁盘空间。
- 不支持删除、表改名、非空列、默认值、索引、外键、降级、任意 SQL 或回填。请提交受管源文件、快照和清单，不要手改或重新格式化；检测到不一致即拒绝。命令失败会尝试恢复受管源码，依赖缓存、锁文件和生成产物可能需重新构建。只在可信目录中执行。

宿主示例：

```dart
import 'package:drift/drift.dart';
import 'package:gx_database/gx_database.dart';

Future<List<UsersRow>> readUsers(QueryExecutor executor) async {
  final db = GxDatabase(executor);
  try {
    return await db.usersDao.all();
  } finally {
    await db.close();
  }
}
```

工具包测试：`dart pub get --offline`、`dart analyze`、`GX_OFFLINE=1 dart test`（临时项目中实际执行构建和迁移，约一分钟）。

See the **Example** tab for a standalone walkthrough.
