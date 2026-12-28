# gx_operations

Roll back failed filesystem edits and serialize debounced code generation in local Dart tools. This package uses `dart:io` and is not intended for browsers.

普通事务需要独占项目写权限。示例只修改临时目录并在退出时清理。

## Installation

Dart SDK ^3.12.0. For the hosted release:

```sh
dart pub add dev:gx_operations
```

## Usage

纯 Dart（SDK ^3.12.0），运行时只用标准库。调用方传入已存在的 GX 项目目录，不会自动寻找工作区或创建项目。

```dart
import 'dart:io';
import 'package:gx_operations/gx_operations.dart';

Future<void> applyChanges(Directory root, Future<void> Function() edit) =>
    transaction(root, edit);

Future<void> watch(Directory root, Future<void> Function() generate) async {
  await generate(); // 可选：首次生成由 CLI 决定
  await watchProject(root, generate);
}
```

## 事务

执行前在内存保存目录结构、链接目标和普通文件字节（含生成物），成功直接保留修改。回调抛错时，删除新增项、恢复删除和修改的内容，不重写内容相同的文件；成功回滚后原样抛出原异常。恢复失败会报告包含原错误与恢复问题的 StateError。请等待所有子任务完成，子进程非零退出须由调用方转成异常。

**事务期间需要独占项目写入权。** API 无写入清单，无法区分回调与外部编辑器的写入；不要在用户持续编辑时把整个监听过程包进事务。只操作项目内普通文件和目录，勿删除或替换根目录、通过链接写到项目外或操作硬链接。不是崩溃恢复或文件系统级原子提交，不保证恢复权限、时间戳等元数据。内存需求与纳入快照的文件总大小成正比。

## 监听

以当前内容为基线，每 200 ms 递归比较 Dart、YAML/YML、JSON、SQL、Drift 输入路径及字节。连续变化合并，稳定一个采样周期后执行一次；两次采样间已撤销的改动不触发。生成期间不并发扫描或执行，下次扫描仍与生成前比较。生成失败输出到 stderr，下一次变化继续；SIGINT 等待当前回调结束后返回。适合中小型项目。

忽略 GX 装配输出（如 `gx_app.dart`、`gx_manifest.json`）、`.gx.dart`、`.gx.json`、`.g.dart`、`.gr.dart`、`.config.dart` 等生成后缀，完整列表见 `lib/gx_operations.dart` 的 `_outputs`、`_suffixes`。自定义生成器避免改写被监听的输入。

两个 API 都不跟随目录内符号链接，并按路径分段排除 `.git`、`.dart_tool`、`.pub-cache`、`.pub`、`.cache`、`.gradle`、`.build`、`build`、`node_modules`、`Pods`。排除项不参与回滚；为保护它们，必要时保留外层目录。

验证：`dart pub get && dart analyze && dart test`。Windows 跳过需要 POSIX 信号或链接权限的测试。

CLI 的 `gx watch` / `gx generate --watch` 会先生成一次。每次调用 `transaction(..., outputsOnly: true)` 限定恢复范围为派生代码、清单和锁文件，不回退用户在构建期间输入的源码。常规 `gx generate`、`gx add`、`gx convert`、`gx migrate`、`gx db` 异常时按项目全量恢复。`gx create` 只允许不存在的目标目录，创建失败清理本次创建的目录。不要在同一项目并行启动多个写命令。断电、kill -9、外部文件和系统缓存不属于回滚范围。

See the **Example** tab for a standalone walkthrough.
