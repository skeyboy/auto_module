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
