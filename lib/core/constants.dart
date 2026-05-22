class AppConstants {
  // Channels
  static const String printerMethodChannel = 'com.kaesnap_print_service/printer';
  static const String printerEventChannel = 'com.kaesnap_print_service/printer_events';
  static const String serviceMethodChannel = 'com.kaesnap_print_service/service';

  // HTTP Server
  static const int httpPort = 8080;
  static const String httpHost = '0.0.0.0';

  // WebSocket
  static const int wsReconnectDelay = 3; // seconds
  static const int wsMaxReconnectAttempts = -1; // -1 = unlimited

  // Print defaults
  static const int defaultPaperWidth = 384;
  static const int defaultThreshold = 128;
  static const double defaultContrast = 1.0;
  static const int defaultBrightness = 0;
  static const String defaultDithering = 'floyd';
  static const int defaultCopies = 1;
  static const bool defaultAutoCut = true;
  static const int defaultPrintDensity = 8;
  static const int defaultRetryCount = 3;

  // Queue
  static const int maxQueueSize = 100;

  // Storage keys
  static const String keyPrinterType = 'printer_type';
  static const String keyUsbDeviceId = 'usb_device_id';
  static const String keyBtAddress = 'bt_address';
  static const String keyBtName = 'bt_name';
  static const String keyPaperWidth = 'paper_width';
  static const String keyPrintDensity = 'print_density';
  static const String keyThreshold = 'threshold';
  static const String keyContrast = 'contrast';
  static const String keyBrightness = 'brightness';
  static const String keyDithering = 'dithering';
  static const String keyAutoCut = 'auto_cut';
  static const String keyAutoReconnect = 'auto_reconnect';
  static const String keyWsUrl = 'ws_url';
  static const String keyHttpEnabled = 'http_enabled';
  static const String keyCopies = 'copies';
  static const String keyRetryCount = 'retry_count';
}

enum PrinterType { usb, bluetooth, none }

enum DitheringMode { floyd, atkinson, ordered, none }

extension DitheringModeX on DitheringMode {
  String get label => switch (this) {
        DitheringMode.floyd => 'Floyd-Steinberg',
        DitheringMode.atkinson => 'Atkinson',
        DitheringMode.ordered => 'Ordered (Bayer)',
        DitheringMode.none => 'Threshold Only',
      };

  String get value => name;
}

enum PrintJobStatus { pending, processing, success, failed, cancelled, retrying }

enum ConnectionStatus { connected, disconnected, connecting, error }