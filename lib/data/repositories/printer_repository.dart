import 'package:flutter/services.dart';
import '../../core/constants.dart';
import '../../core/logger.dart';

class UsbDeviceInfo {
  final String name;
  final int vendorId;
  final int productId;
  final int deviceId;
  UsbDeviceInfo({required this.name, required this.vendorId,
      required this.productId, required this.deviceId});
}

class BtDeviceInfo {
  final String name;
  final String address;
  final int type;
  BtDeviceInfo({required this.name, required this.address, required this.type});
}

class PrinterRepository {
  static const _ch = MethodChannel(AppConstants.printerMethodChannel);
  static const _sch = MethodChannel(AppConstants.serviceMethodChannel);
  static const _events = EventChannel(AppConstants.printerEventChannel);

  // ── Service ──────────────────────────────────────────────────────────

  Stream<Map<String, dynamic>> get printerEvents =>
      _events.receiveBroadcastStream().map((e) => Map<String, dynamic>.from(e));

  Future<bool> startService() async {
    try {
      return await _sch.invokeMethod('startService') ?? false;
    } catch (e) {
      AppLogger.error('startService error', e);
      return false;
    }
  }

  Future<bool> isServiceRunning() async {
    try {
      return await _sch.invokeMethod('isServiceRunning') ?? false;
    } catch (e) {
      return false;
    }
  }

  // ── USB ──────────────────────────────────────────────────────────────

  Future<List<UsbDeviceInfo>> getUsbDevices() async {
    try {
      final list = await _ch.invokeMethod<List>('usb_getDeviceList') ?? [];
      return list.map((e) {
        final m = Map<String, dynamic>.from(e);
        return UsbDeviceInfo(
          name: m['name'] ?? '',
          vendorId: m['vendorId'] ?? 0,
          productId: m['productId'] ?? 0,
          deviceId: m['deviceId'] ?? 0,
        );
      }).toList();
    } catch (e) {
      AppLogger.error('getUsbDevices error', e);
      return [];
    }
  }

  Future<bool> connectUsb(int deviceId) async {
    try {
      return await _ch.invokeMethod('usb_connect', {'deviceId': deviceId}) ?? false;
    } catch (e) {
      AppLogger.error('connectUsb error', e);
      return false;
    }
  }

  Future<void> disconnectUsb() => _ch.invokeMethod('usb_disconnect');

  Future<bool> isUsbConnected() async {
    try {
      return await _ch.invokeMethod('usb_isConnected') ?? false;
    } catch (e) {
      return false;
    }
  }

  // ── Bluetooth ─────────────────────────────────────────────────────────

  Future<List<BtDeviceInfo>> getPairedBtDevices() async {
    try {
      final list = await _ch.invokeMethod<List>('bt_getPairedDevices') ?? [];
      return list.map((e) {
        final m = Map<String, dynamic>.from(e);
        return BtDeviceInfo(
          name: m['name'] ?? 'Unknown',
          address: m['address'] ?? '',
          type: m['type'] ?? 0,
        );
      }).toList();
    } catch (e) {
      AppLogger.error('getPairedBtDevices error', e);
      return [];
    }
  }

  Future<bool> connectBluetooth(String address) async {
    try {
      return await _ch.invokeMethod('bt_connect', {'address': address}) ?? false;
    } catch (e) {
      AppLogger.error('connectBluetooth error', e);
      return false;
    }
  }

  Future<void> disconnectBluetooth() => _ch.invokeMethod('bt_disconnect');

  Future<bool> isBluetoothConnected() async {
    try {
      return await _ch.invokeMethod('bt_isConnected') ?? false;
    } catch (e) {
      return false;
    }
  }

  // ── Print Operations ──────────────────────────────────────────────────

  Future<Map<String, dynamic>> printFromUrl({
    required String url,
    required Map<String, dynamic> params,
  }) async {
    try {
      final result = await _ch.invokeMethod<Map>('print_fromUrl', {
        'url': url, ...params
      });
      return Map<String, dynamic>.from(result ?? {});
    } catch (e) {
      AppLogger.error('printFromUrl error', e);
      rethrow;
    }
  }

  Future<Map<String, dynamic>> printFromBytes({
    required Uint8List bytes,
    required Map<String, dynamic> params,
  }) async {
    try {
      final result = await _ch.invokeMethod<Map>('print_fromBytes', {
        'bytes': bytes, ...params
      });
      return Map<String, dynamic>.from(result ?? {});
    } catch (e) {
      AppLogger.error('printFromBytes error', e);
      rethrow;
    }
  }

  Future<bool> printTestPage() async {
    try {
      return await _ch.invokeMethod('print_testPage') ?? false;
    } catch (e) {
      AppLogger.error('printTestPage error', e);
      return false;
    }
  }

  Future<bool> cancelJob(String jobId) async {
    try {
      return await _ch.invokeMethod('print_cancelJob', {'jobId': jobId}) ?? false;
    } catch (e) {
      return false;
    }
  }

  Future<void> clearQueue() => _ch.invokeMethod('print_clearQueue');

  Future<List<Map<String, dynamic>>> getQueueStatus() async {
    try {
      final list = await _ch.invokeMethod<List>('print_getQueueStatus') ?? [];
      return list.map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>> getPrinterStatus() async {
    try {
      final result = await _ch.invokeMethod<Map>('print_getPrinterStatus');
      return Map<String, dynamic>.from(result ?? {});
    } catch (e) {
      return {};
    }
  }
}