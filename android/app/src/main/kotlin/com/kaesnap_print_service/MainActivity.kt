package com.kaesnap_print_service

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    companion object {
        const val PRINTER_METHOD_CHANNEL = "com.kaesnap_print_service/printer"
        const val PRINTER_EVENT_CHANNEL = "com.kaesnap_print_service/printer_events"
        const val SERVICE_METHOD_CHANNEL = "com.kaesnap_print_service/service"
    }

    private lateinit var thermalPrinterPlugin: ThermalPrinterPlugin
    private lateinit var printerEventSink: EventChannel.EventSink

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // Keep screen on for kiosk mode
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        // Auto-start foreground service
        startPrinterService()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        thermalPrinterPlugin = ThermalPrinterPlugin(this, flutterEngine.dartExecutor.binaryMessenger)

        // Service control channel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SERVICE_METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startService" -> {
                        startPrinterService()
                        result.success(true)
                    }
                    "stopService" -> {
                        stopPrinterService()
                        result.success(true)
                    }
                    "isServiceRunning" -> {
                        result.success(PrinterForegroundService.isRunning)
                    }
                    "getDeviceInfo" -> {
                        result.success(mapOf(
                            "model" to Build.MODEL,
                            "manufacturer" to Build.MANUFACTURER,
                            "androidVersion" to Build.VERSION.RELEASE,
                            "sdkInt" to Build.VERSION.SDK_INT
                        ))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun startPrinterService() {
        val intent = Intent(this, PrinterForegroundService::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
    }

    private fun stopPrinterService() {
        val intent = Intent(this, PrinterForegroundService::class.java)
        stopService(intent)
    }

    override fun onDestroy() {
        super.onDestroy()
        // Service continues running even if activity is destroyed
    }
}