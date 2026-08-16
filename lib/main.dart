import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:window_manager/window_manager.dart';
import 'screens/operator_screen.dart';
import 'screens/tv_display_screen.dart';

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Multi-window dispatch
  if (args.firstOrNull == 'multi_window') {
    final windowId = int.parse(args[1]);
    final argument = args[2].isEmpty ? const <String, dynamic>{} : json.decode(args[2]) as Map<String, dynamic>;

    runApp(RhemaTvApp(windowId: windowId, arguments: argument));
    return;
  }

  // Primary Operator Window Setup
  await windowManager.ensureInitialized();
  const windowOptions = WindowOptions(
    size: Size(1380, 840),
    minimumSize: Size(1024, 680),
    center: true,
    backgroundColor: Colors.transparent,
    skipTaskbar: false,
    title: 'Rhema Live Sanctuary Desktop',
  );

  windowManager.waitUntilReadyToShow(windowOptions, () async {
    await windowManager.show();
    await windowManager.focus();
  });

  runApp(const RhemaApp());
}

class RhemaApp extends StatelessWidget {
  const RhemaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rhema Live Sanctuary',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF020617),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFF59E0B), // Amber-500
          surface: Color(0xFF0F172A),
        ),
        textTheme: GoogleFonts.outfitTextTheme(ThemeData.dark().textTheme),
      ),
      home: const OperatorScreen(),
    );
  }
}

class RhemaTvApp extends StatelessWidget {
  final int windowId;
  final Map<String, dynamic> arguments;

  const RhemaTvApp({super.key, required this.windowId, required this.arguments});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rhema TV Display',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: Colors.black,
      ),
      home: TvDisplayScreen(windowId: windowId),
    );
  }
}
