import 'dart:convert';
import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';
import 'screens/operator_screen.dart';
import 'screens/tv_display_screen.dart';
import 'services/theme_service.dart';

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Multi-window dispatch via desktop_multi_window FIRST
  WindowController? windowController;
  try {
    windowController = await WindowController.fromCurrentEngine();
  } catch (_) {}

  Map<String, dynamic> windowArguments = {};
  if (windowController != null && windowController.arguments.isNotEmpty) {
    try {
      windowArguments = json.decode(windowController.arguments) as Map<String, dynamic>;
    } catch (_) {}
  }

  // Support CLI / legacy multi_window args
  if (windowArguments.isEmpty && args.isNotEmpty && args[0] == 'multi_window') {
    if (args.length > 2 && args[2].isNotEmpty) {
      try {
        windowArguments = json.decode(args[2]) as Map<String, dynamic>;
      } catch (_) {}
    }
  }

  // If sub-window, run TV display immediately without main window manager setup
  final isSubWindow = windowController != null || (args.isNotEmpty && args[0] == 'multi_window');
  if (isSubWindow || windowArguments['isTv'] == true || windowArguments['route'] == '/tv') {
    runApp(RhemaTvApp(
      windowController: windowController,
      arguments: windowArguments,
    ));
    return;
  }

  // 2. Primary Operator Window Setup (Main window engine only)
  try {
    await windowManager.ensureInitialized();
    const windowOptions = WindowOptions(
      size: Size(1380, 860),
      minimumSize: Size(1040, 680),
      center: true,
      backgroundColor: Colors.transparent,
      skipTaskbar: false,
      title: 'Rhema Live Sanctuary Studio',
    );

    windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  } catch (e) {
    debugPrint('windowManager init skipped: $e');
  }

  runApp(const RhemaApp());
}

class RhemaApp extends StatelessWidget {
  const RhemaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AppThemeService.instance,
      builder: (context, _) {
        return MaterialApp(
          title: 'Rhema Live Sanctuary Studio',
          debugShowCheckedModeBanner: false,
          themeMode: AppThemeService.instance.themeMode,
          theme: AppThemeService.lightTheme,
          darkTheme: AppThemeService.darkTheme,
          home: const OperatorScreen(),
        );
      },
    );
  }
}

class RhemaTvApp extends StatelessWidget {
  final WindowController? windowController;
  final Map<String, dynamic> arguments;

  const RhemaTvApp({super.key, this.windowController, required this.arguments});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rhema TV Display',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
      ),
      home: TvDisplayScreen(windowId: windowController?.windowId),
    );
  }
}
