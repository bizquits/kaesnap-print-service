import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/di.dart';
import '../../core/logger.dart';
import '../../data/models/printer_config.dart';
import '../../data/repositories/config_repository.dart';
import '../../services/http_server_service.dart';
import '../../services/print_queue_service.dart';
import '../../services/printer_service.dart';
import '../../services/websocket_service.dart';

// ── Config ────────────────────────────────────────────────────────────────

final configProvider =
    NotifierProvider<ConfigNotifier, PrinterConfig>(ConfigNotifier.new);

class ConfigNotifier extends Notifier<PrinterConfig> {
  @override
  PrinterConfig build() => getIt<ConfigRepository>().load();

  Future<void> update(PrinterConfig config) async {
    await getIt<ConfigRepository>().save(config);
    state = config;
  }

  Future<void> reset() async {
    const def = PrinterConfig();
    await getIt<ConfigRepository>().save(def);
    state = def;
  }
}

// ── Printer Connection ────────────────────────────────────────────────────

final printerServiceProvider =
    Provider<PrinterService>((ref) => getIt<PrinterService>());

final printerStateProvider = StreamProvider<PrinterConnectionState>((ref) {
  return ref.watch(printerServiceProvider).stateStream;
});

// ── Queue ─────────────────────────────────────────────────────────────────

final queueServiceProvider =
    Provider<PrintQueueService>((ref) => getIt<PrintQueueService>());

final queueStateProvider = StreamProvider<QueueState>((ref) {
  return ref.watch(queueServiceProvider).queueStream;
});

// ── WebSocket ─────────────────────────────────────────────────────────────

final wsServiceProvider =
    Provider<WebSocketService>((ref) => getIt<WebSocketService>());

final wsStatusProvider = StreamProvider<WsStatus>((ref) {
  return ref.watch(wsServiceProvider).statusStream;
});

// ── HTTP ──────────────────────────────────────────────────────────────────

final httpServiceProvider =
    Provider<HttpServerService>((ref) => getIt<HttpServerService>());

// ── Service Manager ───────────────────────────────────────────────────────

class ServiceManagerState {
  final bool printerReady;
  final bool httpRunning;
  final bool wsConnected;
  final String? error;

  const ServiceManagerState({
    this.printerReady = false,
    this.httpRunning = false,
    this.wsConnected = false,
    this.error,
  });

  ServiceManagerState copyWith({
    bool? printerReady,
    bool? httpRunning,
    bool? wsConnected,
    String? error,
  }) =>
      ServiceManagerState(
        printerReady: printerReady ?? this.printerReady,
        httpRunning: httpRunning ?? this.httpRunning,
        wsConnected: wsConnected ?? this.wsConnected,
        error: error ?? this.error,
      );
}

final serviceManagerProvider =
    NotifierProvider<ServiceManagerNotifier, ServiceManagerState>(
        ServiceManagerNotifier.new);

class ServiceManagerNotifier extends Notifier<ServiceManagerState> {
  @override
  ServiceManagerState build() => const ServiceManagerState();

  Future<void> startAll() async {
    AppLogger.info('Starting all services...');

    try {
      await ref.read(printerServiceProvider).initialize();
      state = state.copyWith(printerReady: true);
    } catch (e) {
      AppLogger.error('Printer service init failed', e);
      state = state.copyWith(error: 'Printer: $e');
    }

    final config = ref.read(configProvider);
    if (config.httpEnabled) {
      try {
        await ref.read(httpServiceProvider).start();
        state = state.copyWith(httpRunning: true);
      } catch (e) {
        AppLogger.error('HTTP server failed', e);
      }
    }

    if (config.wsUrl != null && config.wsUrl!.isNotEmpty) {
      try {
        await ref.read(wsServiceProvider).connect(config.wsUrl!);
        state = state.copyWith(wsConnected: true);
      } catch (e) {
        AppLogger.error('WebSocket connect failed', e);
      }
    }
  }

  Future<void> restartHttp() async {
    await ref.read(httpServiceProvider).stop();
    await ref.read(httpServiceProvider).start();
    state = state.copyWith(httpRunning: true);
  }

  Future<void> connectWs(String url) async {
    await ref.read(wsServiceProvider).disconnect();
    await ref.read(wsServiceProvider).connect(url);
    state = state.copyWith(wsConnected: true);
  }

  Future<void> disconnectWs() async {
    await ref.read(wsServiceProvider).disconnect();
    state = state.copyWith(wsConnected: false);
  }
}
