# gx_core

Model repository failures and paginated results without depending on Flutter. Use `AuthTokenStore` to separate the token lifecycle from its storage implementation.

通过 `AppFailure`、`PagedResult<T>` 和 `AuthTokenStore` 在模块间共享类型。令牌接口不提供安全存储实现；不要在日志中打印令牌。

## Installation

Dart SDK ^3.12.0. For the hosted release:

```sh
dart pub add gx_core
```

## Choosing the abstraction

Return `PagedResult<T>` from repository interfaces, throw `AppFailure` for classified failures and implement `AuthTokenStore` in the application. The store interface does not encrypt or persist credentials for you.

## Usage

纯 Dart 的共享基础类型。由参考工程 gxk_core 抽取 AuthTokenStore、AppFailure / FailureKind、PagedResult。业务自定义令牌存储和登录流程；框架中不包含应用的站点、加密配置或业务模型。

## Example

```dart
import 'package:gx_core/gx_core.dart';

void main() {
  const page = PagedResult<String>(
    items: ['Blue'],
    page: 1,
    pageSize: 1,
    totalCount: 2,
    totalPages: 2,
  );
  print(page.hasMore); // true
  const failure = AppFailure.unauthorized();
  print(failure.isUnauthorized); // true
}
```
