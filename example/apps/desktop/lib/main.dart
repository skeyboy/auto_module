import 'package:material_ui/material_ui.dart';
import 'gx_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final router = await bootstrapGx();
  runApp(gxApp(router));
}
