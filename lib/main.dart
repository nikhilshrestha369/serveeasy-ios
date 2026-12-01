import 'package:flutter/widgets.dart';

import 'app/dependencies.dart';
import 'app/serve_easy_app.dart';
import 'core/config/app_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = await AppDependencies.create(
    AppConfig.fromEnvironment(),
  );
  runApp(ServeEasyApp(dependencies: dependencies));
}
