import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/theme.dart';
import 'presentation/screens/home_screen.dart';
import 'presentation/screens/settings_screen.dart';
import 'presentation/screens/monitor_screen.dart';
import 'presentation/providers/service_provider.dart';

class ThermalPrintApp extends ConsumerStatefulWidget {
  const ThermalPrintApp({super.key});

  @override
  ConsumerState<ThermalPrintApp> createState() => _ThermalPrintAppState();
}

class _ThermalPrintAppState extends ConsumerState<ThermalPrintApp> {
  @override
  void initState() {
    super.initState();
    // Auto-start all services after first frame
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 500));
      ref.read(serviceManagerProvider.notifier).startAll();
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Thermal Print Service',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      initialRoute: '/',
      routes: {
        '/': (_) => const HomeScreen(),
        '/settings': (_) => const SettingsScreen(),
        '/monitor': (_) => const MonitorScreen(),
      },
    );
  }
}