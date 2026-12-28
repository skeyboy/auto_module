# gx_database_tools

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
- `diff` 对照 `gx.json` 发布历史、Drift 导出的各版本 SQLite 建表语句与受管源文件，报告待发布表。`migrate create` 批量升一个版本，生成事务内逐版本 CREATE TABLE、迁移测试和 `drift_schemas/drift_schema_vN.json`。应用打开时执行，不触碰设备库。
- `verify` 拒绝未迁移的表，重新导出最新 Drift schema 比对，并在真实内存 SQLite 上测试新建、从每个历史版本升级、保留 ID、重复打开、表结构和完整性检查。历史夹具由固定 DDL 生成，并非真实用户旧库。
- 仅支持新增带 `id INTEGER PRIMARY KEY AUTOINCREMENT` 的固定表和只读 `all()` DAO。不支持自定义列、索引、外键、重命名、删除、降级或回填。请提交受管源文件、快照和清单，不要手改或重新格式化受管文件；检测到不一致即拒绝。命令失败时会尝试恢复受管源码，但依赖缓存、锁文件及生成产物可能需重新构建。只在可信目录运行 Dart 构建与测试。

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
