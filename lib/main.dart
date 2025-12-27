/// GestureLabel - Application de collecte et annotation de données gestuelles
/// pour la langue des signes avec gants connectés ESP32
library;

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'providers/providers.dart';
import 'screens/home_screen.dart';
import 'theme/app_theme.dart';



void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialiser sqflite pour les plateformes desktop
  if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  // Orientation préférée
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // Style de la barre de statut
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  runApp(const GestureLabelApp());
}

/// Application principale
class GestureLabelApp extends StatelessWidget {
  const GestureLabelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Provider du thème
        ChangeNotifierProvider(create: (_) => ThemeProvider()),

        // Provider de connexion WebSocket
        ChangeNotifierProvider(
          create: (_) {
            final provider = ConnectionProvider();
            provider.initialize();
            return provider;
          },
        ),

        // Provider de la base de données
        ChangeNotifierProvider(
          create: (_) {
            final provider = DatabaseProvider();
            provider.initialize();
            return provider;
          },
        ),

        // Provider de collecte (dépend du WebSocket)
        ChangeNotifierProxyProvider<ConnectionProvider, CollectionProvider>(
          create: (context) => CollectionProvider(
            context.read<ConnectionProvider>().wsService,
          ),
          update: (context, connection, previous) =>
          previous ?? CollectionProvider(connection.wsService),
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, themeProvider, child) {
          return MaterialApp(
            title: 'GestureLabel',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeProvider.themeMode,
            home: const HomeScreen(),
          );
        },
      ),
    );
  }
}
