# gx_contract_validator

Check module capabilities, endpoint metadata and guard registrations before writing GX contracts and host registries. Pure Dart; no Flutter application code runs.

## Installation

Dart SDK ^3.12.0. For the hosted release:

```sh
dart pub add dev:gx_contract_validator
```

## Usage

Call `validateGraph` to check prerequisites before building. For each target, pass only the selected `module.yaml` declarations to `ContractValidator().validate`, together with decoded `.gx.json` rows and guard sources keyed by module ID. The result contains ordered modules, a manifest with merged policies, and built-in guards. See [example/main.dart](example/main.dart).

`pathParams` must match the path placeholders when present. With older metadata, placeholders are inferred from the path and checked against non-nullable `params`. Extra query parameters are allowed. Types include String, int, bool, double, num, List&lt;String&gt; and enum names with `enums` values, including nullable forms.

## Guard conventions

Use one file per guard. In the top-level `registerGuard` function call `registry.addGuard('filename', callback, dependsOn: const ['signed_in'])` directly on the first parameter. Only literal IDs and literal dependency lists are checked; helper calls, branches and computed registrations do not prove a guard exists. `signed_in`, `role_*` and `permission_*` are reserved.

动态或宿主提供的守卫可在 `module.yaml` 中声明 `externalGuards: [custom]`，仅对选中该模块的目标生效；`gx.yaml` 同名列表对所有目标生效。外部声明不是注册代码，使用者负责运行时安装；验证器不推断外部守卫的依赖。字面注册的 ID 必须与文件名一致，依赖必须是字符串字面量列表。

## Class guards

Pass generated IDs and prerequisites in `objectGuards`, keyed by module ID. IDs must be unique across class guards and legacy `registerGuard` functions. The existing built-in, dependency and cycle rules apply to both formats.
