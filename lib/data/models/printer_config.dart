import '../../core/constants.dart';

class PrinterConfig {
  final PrinterType printerType;
  final int? usbDeviceId;
  final String? btAddress;
  final String? btName;
  final int paperWidth;
  final int printDensity;
  final int threshold;
  final double contrast;
  final int brightness;
  final String dithering;
  final bool autoCut;
  final bool autoReconnect;
  final String? wsUrl;
  final bool httpEnabled;
  final int copies;
  final int retryCount;

  const PrinterConfig({
    this.printerType = PrinterType.none,
    this.usbDeviceId,
    this.btAddress,
    this.btName,
    this.paperWidth = AppConstants.defaultPaperWidth,
    this.printDensity = AppConstants.defaultPrintDensity,
    this.threshold = AppConstants.defaultThreshold,
    this.contrast = AppConstants.defaultContrast,
    this.brightness = AppConstants.defaultBrightness,
    this.dithering = AppConstants.defaultDithering,
    this.autoCut = AppConstants.defaultAutoCut,
    this.autoReconnect = true,
    this.wsUrl,
    this.httpEnabled = true,
    this.copies = AppConstants.defaultCopies,
    this.retryCount = AppConstants.defaultRetryCount,
  });

  PrinterConfig copyWith({
    PrinterType? printerType,
    int? usbDeviceId,
    String? btAddress,
    String? btName,
    int? paperWidth,
    int? printDensity,
    int? threshold,
    double? contrast,
    int? brightness,
    String? dithering,
    bool? autoCut,
    bool? autoReconnect,
    String? wsUrl,
    bool? httpEnabled,
    int? copies,
    int? retryCount,
  }) {
    return PrinterConfig(
      printerType: printerType ?? this.printerType,
      usbDeviceId: usbDeviceId ?? this.usbDeviceId,
      btAddress: btAddress ?? this.btAddress,
      btName: btName ?? this.btName,
      paperWidth: paperWidth ?? this.paperWidth,
      printDensity: printDensity ?? this.printDensity,
      threshold: threshold ?? this.threshold,
      contrast: contrast ?? this.contrast,
      brightness: brightness ?? this.brightness,
      dithering: dithering ?? this.dithering,
      autoCut: autoCut ?? this.autoCut,
      autoReconnect: autoReconnect ?? this.autoReconnect,
      wsUrl: wsUrl ?? this.wsUrl,
      httpEnabled: httpEnabled ?? this.httpEnabled,
      copies: copies ?? this.copies,
      retryCount: retryCount ?? this.retryCount,
    );
  }
}