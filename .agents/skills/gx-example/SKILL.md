---
name: gx-example
description: 在 GX 订单实验室复现框架问题，扩充双端页面和 Widget 回归，验证权限、参数或容器隔离。用于 example、运行异常、最小复现与回归任务。
---

## 定位

从框架根读取 `example/README.md` 和 `example/gx.yaml`，先检查 `git status --short`。`example/` 是 Workspace，不是可启动的 Flutter 应用；入口在 `example/apps/mobile` 和 `example/apps/desktop`。使用仓库 `bin/gx`，不要用可能指向另一版本的全局工具。

## 复现与修改

1. 记录设备、应用端、身份、URL 或 Navigator 参数和预期结果。单独运行受影响端的 `flutter test --no-pub test/<文件>.dart`；需要真实 UI 时从宿主目录执行 `flutter run -d <设备>`。区分原生构建失败、IDE 工作目录错误和业务异常。
2. 优先在对应宿主 test 下写一个能证明问题的断言。页面位于 `example/packages/modules/<id>/lib/pages`；跨模块调用经 `example_contracts`，禁止直接引用其他模块实现。比较 `gx_manifest.json` 与手写声明；不要手改生成物。
3. 增加场景时保留原订单路径。筛选要比较 URL 与强类型导航的值；重试要检查登录后尚未执行、拒绝和确认各一次；容器要检查共享与独立计数互不影响。每个测试单独启动并清理 GetIt，避免测试顺序依赖。
4. 修复生成器问题要改框架源文件，不只改示例。先停 watch，在框架根执行 `./tool/bootstrap.sh` 和 `./example/check.sh`。缓存齐全可加 `--offline` 和 `GX_OFFLINE=1`。契约/事务问题另跑 `./tool/parameter_check.sh`；不要在真实示例中留下故意损坏的模块。

交付时列出复现步骤、回归命令、两端实际结果；Widget 测试不等于真机、系统深链或发行构建。
