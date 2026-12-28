---
name: gx-release
description: 审核 GX 包分层、同步发布清单、检查 pub.dev 元数据和候选包；用于新增包、版本升级、发布前检查与 CI 故障。
---

1. 从仓库根读 `packages/README.md`、`docs/05-publishing.md` 和 `.github/workflows/check.yml`。识别 tooling、runtime、plugins、builders；工具链不能进入生成应用，builder 仅开发依赖。项目私有 contracts 与数据库不发布。
2. `./tool/bootstrap.sh` 后运行 `./tool/release.sh`。若是新增或移除应用侧包，确认目录及 pubspec 一致后执行 `./tool/release.sh --sync-catalog`，审查差异，重新执行普通预检和 `dart tool/catalog_test.dart`。不要手改生成区、不要用同步命令代替质量检查。
3. 逐包检查版本、描述、topics、README、CHANGELOG、Example 和公开 API 文档；执行分析、相关测试、`./example/check.sh`。版本变动同时检查 CLI、MCP、锁文件及 hosted 模板。
4. 只有真实 LICENSE 和 GX_REPOSITORY 已获确认才在新目录执行 `--stage`。核对候选包依赖、敏感文件、示例和授权；依依赖顺序逐包 `dart pub publish --dry-run` 或 `flutter pub publish --dry-run`。缺上游包时报阻塞，不篡改来源绕过。

预检不等于正式发布。未明确授权不得上传、推送、打标签、选择许可证或替换真实仓库地址。
