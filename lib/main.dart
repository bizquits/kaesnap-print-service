import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/di.dart';
import 'core/logger.dart';
import 'app.dart';
import 'dart:io';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Lock to landscape for kiosk mode
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // Immersive mode for kiosk
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive);

  // Init DI
  await initDependencies();

  AppLogger.init();
  AppLogger.info('KaesnapPrintService starting...');

  runApp(
    const ProviderScope(
      child: ThermalPrintApp(),
    ),
  );
}