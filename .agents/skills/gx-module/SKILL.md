---
name: gx-module
description: 在 auto_module 生成的 Flutter 项目中添加模块、页面、Action、Guard，检查目标端与生成结果。
---

1. 找到含 gx.yaml 的应用根目录和框架 bin/gx。先读 `gx list` 或 MCP `gx_modules`、目标 module.yaml、宿主 gx_manifest.json。没有 gx.yaml 时使用 gx-migrate 技能，先预览迁移。新页面保持 @RoutePage、@PathParam、@QueryParam 与 @GxRoute 一致；不要手改 .gr.dart、.config.dart 与 .module.dart。
2. 明确应用端、capability 提供者、路由 ID 和参数。用 `gx add module invoice --base /invoices`，再运行 `gx add page invoice.detail --path '/invoices/:id' --param id:int --query 'source:String?'`。内部路由默认禁止外链；先确认用户确实需要公开再添加 --external。
3. `gx add guard owner --module invoice` 默认拒绝，按业务实现服务层权限，注解 guards 指定 ID；不要将客户端判断代替服务端授权。`gx add action invoice.refresh` 创建内部动作。不要直接修改 .gx.dart、.gx.json、gx_app.dart 或 gx_manifest.json。
4. 在信任的项目执行 `gx generate`、`gx doctor --check`、`flutter analyze`。对目标端补 Flutter 测试，覆盖类型、缺参、授权与拒绝，核对另一端没有多余模块。若不能构建必须报告具体原因。禁止为通过测试放宽 Guard。

## 0.2.0

跨模块使用生成的 `<name>_contracts` 接口和 GetIt，不导入其他业务模块实现。使用 `--tab 标签` 时确保同端至少两个 Tab 且首个公开；用 `--login` 指定唯一登录页，按业务选择 signed_in、role_x 或 permission_x。确认登录成功再更新 GxSession；测试登录取消、注销、撤权和仅一次回跳。不要自动重放写操作。

## 页面目录

默认 `gx add page shop.detail` 创建 `pages/detail/shop_detail.dart`，显式 `--flat` 才用 `pages/shop_detail.dart`。MCP `gx_add_page` 的 `flat` 使用字符串 `"true"`。旧页面不搬迁；先查找已有页面，避免跨布局重复创建。`.gx.dart`、`.gx.json` 与源文件同目录，Guard 导入由 CLI 按深度生成。

## 参数、Guard 与状态

- `gx add page shop.filter --query page:int=1 --query 'tags:List<String>?' --separator 'tags=|'`。枚举在页面源码定义，参数名和 @QueryParam 一致。对比缺省、错误类型、非法枚举、重复键及两种导航方式。路径必须必填且非空，列表只放 query；不把任意对象塞入 URL。
- `guards/<id>.dart` 中直接调用 `registry.addGuard('实际ID', ..., dependsOn: ['signed_in'])`，文件名、字面 ID 要一致。externalGuards 仅用于宿主真实安装的策略。验证器按端检查提供者、名称、路径和依赖环；doctor 不重编译源码。
- Action 默认不重放。仅白名单幂等无参读取可用 `invokeWithReplay`，登录后检查 pendingAction 并显式确认，拒绝或登出时清理。严禁自动重试审批、退款或订单提交。
- `gx add state` 后用 GxModuleContainerRegistry 注册独立 ProviderContainer，GxModuleStateScope 包裹子树；区分 borrowed 与 owned，先卸载再释放。模块直接 import 的插件还需在模块 pubspec 声明。

## Retrofit 与类型守卫

先读 `docs/07-retrofit-guards.md`。网络声明放在模块 `network/`；`gx add api shop.items --path /items` 与 `gx add interceptor shop.trace --order 10` 自动启用插件，生成前核对 DTO 和 API 工厂；不要手改 `.g.dart` 或 `.gxnet.*`。对象 Guard 用 `gx add guard owner --module shop --object`，在页面 `guards: ['signed_in', OwnerGuard]` 中直接引用类。验证拒绝分支、前置依赖、旧 `registerGuard` 与同一实例不重复安装。禁止在测试发送真实凭据；从框架根运行 `./tool/network_check.sh`、`./example/check.sh`。
