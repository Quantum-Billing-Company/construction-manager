import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'app_state.dart';
import 'db.dart';
import 'strings.dart';
import 'screens/home.dart';
import 'screens/onboarding.dart';
import 'update_check.dart';
import 'windows_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Windows and Linux keep the database through sqflite's FFI build.
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    // Lets a desktop install use a chosen database file, e.g. on a shared drive.
    final path = Platform.environment['QUANTUM_CONSTRUCTION_DB'];
    if (path != null && path.isNotEmpty) {
      Db.overridePath = path;
    } else if (Platform.isWindows) {
      // %APPDATA%\QuantumConstruction, which installs and updates never touch.
      Db.overridePath = WindowsData.prepare(WindowsData.dir(Platform.environment), WindowsData.oldDirs());
    }
  }
  await app.load();
  runApp(const ConstructionApp());
  // Windows looks for a newer release on GitHub; phones update from their stores.
  startupUpdateCheck();
}

const brand = Color(0xFFE65100);
const accent = Color(0xFFFFB300);

class ConstructionApp extends StatelessWidget {
  const ConstructionApp({super.key});

  ThemeData _theme(Brightness b) {
    final scheme = ColorScheme.fromSeed(seedColor: brand, brightness: b, secondary: accent);
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Cairo',
      inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder(), isDense: true),
      appBarTheme: const AppBarTheme(backgroundColor: Colors.transparent, foregroundColor: Colors.white),
      cardTheme: CardThemeData(
        elevation: 0,
        color: b == Brightness.light ? Colors.white : scheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      scaffoldBackgroundColor: b == Brightness.light ? const Color(0xFFFAF6F2) : null,
    );
    if (app.lang != 'ar') return base;
    // Arabic: Lalezar for titles and headings, Cairo for body text.
    TextStyle? display(TextStyle? s) => s?.copyWith(fontFamily: 'Lalezar', fontWeight: FontWeight.normal);
    final t = base.textTheme;
    return base.copyWith(
      textTheme: t.copyWith(
        displayLarge: display(t.displayLarge),
        displayMedium: display(t.displayMedium),
        displaySmall: display(t.displaySmall),
        headlineLarge: display(t.headlineLarge),
        headlineMedium: display(t.headlineMedium),
        headlineSmall: display(t.headlineSmall),
        titleLarge: display(t.titleLarge),
        titleMedium: display(t.titleMedium),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) => MaterialApp(
        title: tr('app'),
        navigatorKey: navKey,
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        locale: app.locale,
        supportedLocales: [for (final l in S.langs) Locale(l)],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: app.onboarded ? const HomeScreen() : const OnboardingScreen(),
      ),
    );
  }
}
