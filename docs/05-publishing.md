# GitHub 与 pub.dev 发布准备

## 官方规范与本仓库约定

pub.dev 展示的是**每个发布包根目录**的资料，不是仓库首页。15 个包分别维护文档；`example/` 下的双端应用用于联调，不会随每个库重复发布。公开页面使用英文摘要与安装方式，中文补充工程使用和限制。`pubspec.yaml` 的 SDK 区间是约束，不等于已测试所有 SDK 组合。

| 项目 | 官方要求或建议 | GX 检查方式 |
|---|---|---|
| 名称、版本、SDK、描述 | 发布包有合法名称、版本和英文描述；官方建议 60–180 字符 | 对齐包名与目录，当前版本与 CLI 同步，检查描述长度 |
| 授权与依赖 | 必须包含有效 `LICENSE`，有权再分发全部内容；使用默认 hosted 或 SDK 依赖 | 未提供许可证不导出；内部 path 仅用于开发，候选包替换为版本约束 |
| README | 用途、前置条件、安装和最短使用路径；示例不放真实凭据 | 包根保留 `README.md`；注意在正式上线前不要将 hosted 安装命令当作本地快速启动命令 |
| CHANGELOG | 每版本独立同级标题，标题为版本号，可带 `v` | 统一使用 `## 0.2.0` 格式，最新版本在前，列出用户可见变化；不要虚构历史发布 |
| Example | 展示文件命名参考官方 package layout | 库使用 `example/main.dart`，CLI、生成器与迁移流程使用 `example/README.md`；脚本检查并导出 |
| Dartdoc | 公开成员用 `///` 解释行为、错误、资源释放；官方评分说明包含 20% 公开成员文档覆盖项 | 运行 `dart doc` 或 `flutter pub` 解析后 `dart doc`，检查链接与警告。评分由平台或 pana 计算，不以本地脚本替代 |
| topics | 可选，最多 5 项，每项 2–32 字符，小写字母开头、字母数字结尾、中间可有数字与非连续短横线 | GX 额外要求 1–5 个不重复的主题 |
| 链接与体积 | 使用真实可访问的仓库、问题跟踪地址，避免提交私有数据；官方建议压缩后小于 100 MB、解压后小于 256 MB | 导出时用 `GX_REPOSITORY` 设置 repository 与 `/issues`，如果未启用 GitHub Issues 请调整候选清单。逐包审核 dry-run 文件表 |

`./tool/release.sh` 通过只意味着仓库规则满足，不代表 pub.dev 已接受包，也不代表已获得特定 pub points。CLI 工具和 Flutter 包按实际平台支持声明，勿为了评分虚报兼容性。

### 本地验证示例

在仓库根运行 `./tool/bootstrap.sh` 和 `./tool/release.sh`。逐包执行 `dart analyze`；有公开 `lib/` 的包再执行 `dart doc`，生成的 `doc/api/` 无需提交。`gx_mcp` 只提供 `bin/server.dart` 和 `gx-mcp` 命令，没有公开 Dart 库，Dartdoc 会提示 `no documentable libraries`；用户文档由该包的 README 和 Example 提供。运行 `python3 tool/mcp_smoke.py /absolute/path/to/generated_project` 可验证协议握手。

### 官方参考

- [发布要求与预检](https://dart.dev/tools/pub/publishing)
- [pubspec 字段与 topics](https://dart.dev/tools/pub/pubspec)
- [包结构、CHANGELOG 和 Example 标签](https://dart.dev/tools/pub/package-layout)
- [编写包页面](https://dart.dev/tools/pub/writing-package-pages)
- [评分规则](https://pub.dev/help/scoring) 与 [pana](https://pub.dev/packages/pana)

## 本地开发与旧路径升级

框架各包保持 `publish_to: none`，依赖使用相对 path。先在仓库根运行 `./tool/bootstrap.sh`。`bin/gx` 和 `bin/gx-mcp` 的用户入口不变；原先直接调用 `packages/gx_cli/bin/gx.dart` 的脚本应改用 `bin/gx`。`example` 是独立 Workspace，执行 `./example/check.sh`。从框架源码调用 CLI 默认生成 `packageSource: local`；发布安装后的 CLI 默认 `hosted`，不查找缓存目录下的相邻包。`GX_PACKAGE_SOURCE=hosted` 可在首次创建、接管时显式选择。项目已有的 `gx.yaml` 设置优先。

旧版从同一 checkout 生成的应用：保留工作区快照，在应用根用新版 `gx generate`。CLI 仅改写指向同一仓库旧 `packages/gx_*` 路径的依赖，包括插件和开发依赖，不覆盖第三方 path/git。如果仓库位置也变了，先手工修正路径。使用 `gx doctor --check` 验证。`local` 与 `hosted` 不是自动互换开关：切换时同步调整 pubspec 中 GX 包来源，保留项目私有契约和数据库的 path。所有包发布前不要在真实项目启用 hosted。

## GitHub

确认仓库所有者、可分发权、许可证及各包名称。GitHub Actions 的 `check.yml` 只做检查，不持有发布令牌、不推送。授权后由维护者配置真实 Git remote 并推送。示例与框架在同一仓库，避免提交 `.dart_tool/`、`build/`、IDE 配置和私有凭据。

## pub.dev

1. 在根目录放置权利人确认的 `LICENSE`。当前导出脚本适用于所有包共享同一授权的情形；如各包需不同授权或 NOTICE，先调整导出清单。核实包名、publisher、版本和依赖 API。pub.dev 已上传版本不可覆盖，目录重排不改变包名。
2. 在仓库根执行 `./tool/release.sh`。检查包名、元数据、依赖方向与顺序，在内存中转换发布 manifest。未指定许可证或仓库时仅提示，`--stage` 则拒绝导出。
3. `export GX_REPOSITORY=https://github.com/OWNER/REPO`（替换为真实地址）。执行 `./tool/release.sh --stage /absolute/new/gx-release`。目标必须不存在。每个包只保留 lib、bin、build.yaml、example、README、CHANGELOG 和 LICENSE，去掉 publish_to，将内部 path 依赖替换为 caret 版本约束。源码与锁文件不变。发布前审核各候选包，不要把 stage 提交回仓库。
4. 按脚本打印的顺序在每个候选包目录运行 `dart pub publish --dry-run`，Flutter 包使用 `flutter pub publish --dry-run`。第一批为零内部依赖的包，随后是 gx_builder 和 gx_routing，最后是 gx_cli、gx_mcp。未发布的上游依赖将阻止下游正常解析，不能用 dependency_overrides 掩盖。确认全部校验和授权后由维护者逐包发布，不要跳过校验。
5. 所有依赖上线后在干净目录验证 `dart pub global activate gx_cli`、`gx create demo --layout single` 与 `gx generate`；可选 `dart pub global activate gx_mcp`。用 packageSource: hosted 确认无框架本机路径。命令 `gx-mcp` 来自 gx_mcp 而非 gx_cli。
