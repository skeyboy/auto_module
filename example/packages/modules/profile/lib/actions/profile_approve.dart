import 'package:gx_annotations/gx_annotations.dart';

@GxAction(module: 'profile', name: 'approve', guards: ["role_admin"])
Future<String> profileApprove({required int id}) async => '订单 #$id 模拟审批通过';
