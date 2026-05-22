import 'package:shared_preferences/shared_preferences.dart';
import '../models/printer_config.dart';
import '../../core/constants.dart';

class ConfigRepository {
  final SharedPreferences _prefs;

  ConfigRepository(this._prefs);

  PrinterConfig load() {
    final typeStr = _prefs.getString(AppConstants.keyPrinterType) ?? 'none';
    return PrinterConfig(
      printerType: PrinterType.values.firstWhere(
        (e) => e.name == typeStr,
        orElse: () => PrinterType.none,
      ),
      usbDeviceId: _prefs.getInt(AppConstants.keyUsbDeviceId),
      btAddress: _prefs.getString(AppConstants.keyBtAddress),
      btName: _prefs.getString(AppConstants.keyBtName),
      paperWidth: _prefs.getInt(AppConstants.keyPaperWidth) ?? AppConstants.defaultPaperWidth,
      printDensity: _prefs.getInt(AppConstants.keyPrintDensity) ?? AppConstants.defaultPrintDensity,
      threshold: _prefs.getInt(AppConstants.keyThreshold) ?? AppConstants.defaultThreshold,
      contrast: _prefs.getDouble(AppConstants.keyContrast) ?? AppConstants.defaultContrast,
      brightness: _prefs.getInt(AppConstants.keyBrightness) ?? AppConstants.defaultBrightness,
      dithering: _prefs.getString(AppConstants.keyDithering) ?? AppConstants.defaultDithering,
      autoCut: _prefs.getBool(AppConstants.keyAutoCut) ?? AppConstants.defaultAutoCut,
      autoReconnect: _prefs.getBool(AppConstants.keyAutoReconnect) ?? true,
      wsUrl: _prefs.getString(AppConstants.keyWsUrl),
      httpEnabled: _prefs.getBool(AppConstants.keyHttpEnabled) ?? true,
      copies: _prefs.getInt(AppConstants.keyCopies) ?? AppConstants.defaultCopies,
      retryCount: _prefs.getInt(AppConstants.keyRetryCount) ?? AppConstants.defaultRetryCount,
    );
  }

  Future<void> save(PrinterConfig config) async {
    await Future.wait([
      _prefs.setString(AppConstants.keyPrinterType, config.printerType.name),
      if (config.usbDeviceId != null)
        _prefs.setInt(AppConstants.keyUsbDeviceId, config.usbDeviceId!)
      else
        _prefs.remove(AppConstants.keyUsbDeviceId),
      if (config.btAddress != null)
        _prefs.setString(AppConstants.keyBtAddress, config.btAddress!)
      else
        _prefs.remove(AppConstants.keyBtAddress),
      if (config.btName != null)
        _prefs.setString(AppConstants.keyBtName, config.btName!)
      else
        _prefs.remove(AppConstants.keyBtName),
      _prefs.setInt(AppConstants.keyPaperWidth, config.paperWidth),
      _prefs.setInt(AppConstants.keyPrintDensity, config.printDensity),
      _prefs.setInt(AppConstants.keyThreshold, config.threshold),
      _prefs.setDouble(AppConstants.keyContrast, config.contrast),
      _prefs.setInt(AppConstants.keyBrightness, config.brightness),
      _prefs.setString(AppConstants.keyDithering, config.dithering),
      _prefs.setBool(AppConstants.keyAutoCut, config.autoCut),
      _prefs.setBool(AppConstants.keyAutoReconnect, config.autoReconnect),
      if (config.wsUrl != null)
        _prefs.setString(AppConstants.keyWsUrl, config.wsUrl!)
      else
        _prefs.remove(AppConstants.keyWsUrl),
      _prefs.setBool(AppConstants.keyHttpEnabled, config.httpEnabled),
      _prefs.setInt(AppConstants.keyCopies, config.copies),
      _prefs.setInt(AppConstants.keyRetryCount, config.retryCount),
    ]);
  }

  Future<void> clear() => _prefs.clear();
}