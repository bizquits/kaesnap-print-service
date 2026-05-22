import 'dart:async';
import '../core/constants.dart';
import '../core/logger.dart';
import '../data/models/printer_config.dart';
import '../data/repositories/config_repository.dart';
import '../data/repositories/printer_repository.dart';

class PrinterConnectionState {
  final ConnectionStatus status;
  final PrinterType type;
  final String? deviceName;
  final bool paperEmpty;
  final bool overheating;
  final String? errorMessage;

  const PrinterConnectionState({
    this.status = ConnectionStatus.disconnected,
    this.type = PrinterType.none,
    this.deviceName,
    this.paperEmpty = false,
    this.overheating = false,
    this.errorMessage,
  });

  PrinterConnectionState copyWith({
    ConnectionStatus? status,
    PrinterType? type,
    String? deviceName,
    bool? paperEmpty,
    bool? overheating,
    String? errorMessage,
  }) {
    return PrinterConnectionState(
      status: status ?? this.status,
      type: type ?? this.type,
      deviceName: deviceName ?? this.deviceName,
      paperEmpty: paperEmpty ?? this.paperEmpty,
      overheating: overheating ?? this.overheating,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }

  bool get isConnected => status == ConnectionStatus.connected;
}

class PrinterService {
  final PrinterRepository _repository;
  final ConfigRepository _configRepo;

  final _stateController = StreamController<PrinterConnectionState>.broadcast();
  Stream<PrinterConnectionState> get stateStream => _stateController.stream;

  PrinterConnectionState _state = const PrinterConnectionState();
  PrinterConnectionState get currentState => _state;

  StreamSubscription? _eventSubscription;
  Timer? _reconnectTimer;

  PrinterService(this._repository, this._configRepo);

  Future<void> initialize() async {
    AppLogger.info('PrinterService initializing...');

    // Subscribe to native events
    _eventSubscription = _repository.printerEvents.listen(
      _onNativeEvent,
      onError: (e) => AppLogger.error('Printer event error', e),
    );

    // Start native service
    await _repository.startService();

    // Auto-connect based on saved config
    final config = _configRepo.load();
    if (config.autoReconnect) {
      await _autoConnect(config);
    }
  }

  void _onNativeEvent(Map<String, dynamic> event) {
    final status = event['status'] as String? ?? '';
    AppLogger.debug('Native event: $status');

    switch (status) {
      case 'CONNECTED':
        _updateState(_state.copyWith(
          status: ConnectionStatus.connected,
          type: event['connectionType'] == 'usb' ? PrinterType.usb : PrinterType.bluetooth,
        ));
      case 'DISCONNECTED':
        _updateState(_state.copyWith(status: ConnectionStatus.disconnected));
        _scheduleReconnect();
      case 'PRINTING':
      case 'SUCCESS':
      case 'FAILED':
      case 'RETRYING':
        // Forward to queue service via stream
        break;
    }
  }

  void _updateState(PrinterConnectionState state) {
    _state = state;
    if (!_stateController.isClosed) {
      _stateController.add(state);
    }
  }

  Future<void> _autoConnect(PrinterConfig config) async {
    switch (config.printerType) {
      case PrinterType.usb:
        if (config.usbDeviceId != null) {
          _updateState(_state.copyWith(status: ConnectionStatus.connecting));
          final ok = await _repository.connectUsb(config.usbDeviceId!);
          if (!ok) {
            _updateState(_state.copyWith(
              status: ConnectionStatus.error,
              errorMessage: 'USB device not found',
            ));
          }
        }
      case PrinterType.bluetooth:
        if (config.btAddress != null) {
          _updateState(_state.copyWith(status: ConnectionStatus.connecting));
          final ok = await _repository.connectBluetooth(config.btAddress!);
          if (!ok) {
            _updateState(_state.copyWith(
              status: ConnectionStatus.error,
              errorMessage: 'Bluetooth connect failed',
            ));
          }
        }
      case PrinterType.none:
        break;
    }
  }

  void _scheduleReconnect() {
    final config = _configRepo.load();
    if (!config.autoReconnect) return;

    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), () async {
      AppLogger.info('Attempting auto-reconnect...');
      await _autoConnect(config);
    });
  }

  Future<bool> connectUsb(int deviceId) async {
    _updateState(_state.copyWith(status: ConnectionStatus.connecting));
    final ok = await _repository.connectUsb(deviceId);
    if (ok) {
      _updateState(_state.copyWith(
        status: ConnectionStatus.connected,
        type: PrinterType.usb,
      ));
    } else {
      _updateState(_state.copyWith(status: ConnectionStatus.error));
    }
    return ok;
  }

  Future<bool> connectBluetooth(String address, String name) async {
    _updateState(_state.copyWith(status: ConnectionStatus.connecting));
    final ok = await _repository.connectBluetooth(address);
    if (ok) {
      _updateState(_state.copyWith(
        status: ConnectionStatus.connected,
        type: PrinterType.bluetooth,
        deviceName: name,
      ));
    } else {
      _updateState(_state.copyWith(status: ConnectionStatus.error));
    }
    return ok;
  }

  Future<void> disconnect() async {
    final config = _configRepo.load();
    if (config.printerType == PrinterType.usb) {
      await _repository.disconnectUsb();
    } else {
      await _repository.disconnectBluetooth();
    }
    _updateState(_state.copyWith(status: ConnectionStatus.disconnected));
  }

  Future<bool> printTestPage() => _repository.printTestPage();

  Future<List<UsbDeviceInfo>> getUsbDevices() => _repository.getUsbDevices();
  Future<List<BtDeviceInfo>> getPairedBtDevices() => _repository.getPairedBtDevices();

  void dispose() {
    _eventSubscription?.cancel();
    _reconnectTimer?.cancel();
    _stateController.close();
  }
}