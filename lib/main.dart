import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'pages/app_shell.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'theme/app_colors.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: AppColors.pageBackground,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const RailgunApp());
}

class RailgunApp extends StatefulWidget {
  const RailgunApp({super.key});

  @override
  State<RailgunApp> createState() => _RailgunAppState();
}

class _RailgunAppState extends State<RailgunApp> {
  final AppState _state = AppState();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Railgun',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      themeMode: ThemeMode.light,
      home: AppShell(app: _state),
    );
  }
}
