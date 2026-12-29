# gx_cli

Create single-package or workspace Flutter applications. GX connects GetIt, Injectable and AutoRoute, generates navigator contracts and checks module capabilities before building.

在开发机安装，不要加入应用 dependencies。运行代码生成前请确认项目可信，已有项目先备份。

## Installation

Flutter SDK and Dart ^3.12.0. For the hosted release:

```sh
dart pub global activate gx_cli
```

## Page layout

`gx add page catalog.detail` creates `pages/detail/catalog_detail.dart` under the module source root. `gx add page catalog.list --flat` writes `pages/catalog_list.dart` instead. Run `gx generate` to build `.gx.dart` and `.gx.json` beside the Dart source. The shared AutoRoute and DI outputs remain module-wide. Both layouts coexist, with no relocation of existing pages or change to route names. A page cannot be created again by switching layouts.

## Everyday commands

```sh
gx create shop_demo --layout single
cd shop_demo
gx add module catalog
gx add page catalog.detail --path '/items/:id' --param id:int
gx generate
gx doctor --check
```

`gx generate` resolves dependencies and runs build_runner. `gx doctor --check` compares existing outputs instead of rebuilding them. `gx watch` serializes incremental rebuilds. Do not run two writers in the same project.

For an existing application, preview with `gx init --adopt --dry-run`, then `gx migrate`. The parallel `lib/main_gx.dart` entry leaves `lib/main.dart` intact. `gx convert --dry-run` reports legacy routes before conversion. Review access policies manually; complex startup logic is not rewritten.

The generated Flutter template uses `material_ui`. Development was tested on Dart 3.14 and Flutter 3.50. For a source checkout run `./tool/bootstrap.sh` from the repository root and use `bin/gx`. Hosted templates require the matching runtime and builder packages to be published first.

See the **Example** tab for a standalone walkthrough.

## Retrofit and guard scaffolding

```sh
gx add api catalog.items --path /items
gx add interceptor catalog.trace --order 10
gx add guard owner --module catalog --object --depends-on signed_in
gx add page catalog.protected --guard-type owner
gx generate
gx doctor --check
```

Run inside a GX project with a catalog module. Implement the guard before enabling access; the scaffold denies by default. Neither adding the network plugin nor generating an interface rewrites existing Dio calls.
