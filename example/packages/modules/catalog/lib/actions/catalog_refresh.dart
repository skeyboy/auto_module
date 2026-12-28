import 'package:gx_annotations/gx_annotations.dart';

@GxAction(module: 'catalog', name: 'refresh', guards: ["refresh_allowed"])
Future<String> catalogRefresh() async => '已刷新：2 笔示例订单';
