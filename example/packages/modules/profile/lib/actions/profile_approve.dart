import 'package:gx_annotations/gx_annotations.dart';

import 'package:get_it/get_it.dart';
import 'package:gx_network/gx_network.dart';
import '../network/profile_orders_api.dart';
import '../guards/order_access.dart';

@GxAction(
  module: 'profile',
  name: 'approve',
  guards: ['role_admin', OrderAccessGuard],
)
Future<String> profileApprove({required int id}) async {
  final api = GetIt.I<ProfileOrdersApi>();
  final result = await guardGxApi(() => api.approve(id, {'approved': true}));
  if (result.id != id || result.approved != true)
    throw StateError('Unexpected approval response');
  return '订单 #$id 模拟审批通过';
}
