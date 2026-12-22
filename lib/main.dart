import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'core/db/local_database.dart';
import 'domain/services/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final database = await LocalDatabase.open();
  final controller = await AppController.initialize(database);
  runApp(KioskKhataApp(controller: controller));
}
