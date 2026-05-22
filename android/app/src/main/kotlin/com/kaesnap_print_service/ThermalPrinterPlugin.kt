package com.kaesnap_print_service

import android.content.Context
import android.graphics.*
import android.util.Log
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import com.kaesnap_print_service.escpos.EscPosHelper
import com.kaesnap_print_service.usb.UsbPrinterManager
import com.kaesnap_print_service.bluetooth.BluetoothPrinterManager
import kotlinx.coroutines.*
import java.io.ByteArrayOutputStream
import java.net.URL
import java.util.UUID

class ThermalPrinterPlugin(
    private val context: Context,
    messenger: BinaryMessenger
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    companion object {
        const val TAG = "ThermalPrinterPlugin"
    }

    private val scope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    private var eventSink: EventChannel.EventSink? = null

    init {
        MethodChannel(messenger, MainActivity.PRINTER_METHOD_CHANNEL)
            .setMethodCallHandler(this)

        EventChannel(messenger, MainActivity.PRINTER_EVENT_CHANNEL)
            .setStreamHandler(this)

        // Register for service status updates
        PrinterForegroundService.onStatusChanged = { status ->
            scope.launch(Dispatchers.Main) {
                eventSink?.success(status)
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {

            // ── USB Printer ──────────────────────────────────────────────
            "usb_getDeviceList" -> {
                val devices = PrinterForegroundService.usbPrinterManager?.listDevices()
                    ?.map { mapOf("name" to it.deviceName, "vendorId" to it.vendorId,
                                 "productId" to it.productId, "deviceId" to it.deviceId) }
                result.success(devices ?: emptyList<Map<String, Any>>())
            }

            "usb_connect" -> {
                val deviceId = call.argument<Int>("deviceId")!!
                scope.launch {
                    try {
                        val success = PrinterForegroundService.usbPrinterManager?.connect(deviceId) ?: false
                        withContext(Dispatchers.Main) { result.success(success) }
                    } catch (e: Exception) {
                        withContext(Dispatchers.Main) { result.error("USB_ERROR", e.message, null) }
                    }
                }
            }

            "usb_disconnect" -> {
                PrinterForegroundService.usbPrinterManager?.disconnect()
                result.success(true)
            }

            "usb_isConnected" -> {
                result.success(PrinterForegroundService.usbPrinterManager?.isConnected ?: false)
            }

            // ── Bluetooth Printer ────────────────────────────────────────
            "bt_getPairedDevices" -> {
                val devices = PrinterForegroundService.bluetoothPrinterManager?.getPairedDevices()
                    ?.map { mapOf("name" to it.name, "address" to it.address, "type" to it.type) }
                result.success(devices ?: emptyList<Map<String, Any>>())
            }

            "bt_connect" -> {
                val address = call.argument<String>("address")!!
                scope.launch {
                    try {
                        val success = PrinterForegroundService.bluetoothPrinterManager?.connect(address) ?: false
                        withContext(Dispatchers.Main) { result.success(success) }
                    } catch (e: Exception) {
                        withContext(Dispatchers.Main) { result.error("BT_ERROR", e.message, null) }
                    }
                }
            }

            "bt_disconnect" -> {
                PrinterForegroundService.bluetoothPrinterManager?.disconnect()
                result.success(true)
            }

            "bt_isConnected" -> {
                result.success(PrinterForegroundService.bluetoothPrinterManager?.isConnected ?: false)
            }

            // ── Print Operations ─────────────────────────────────────────
            "print_fromUrl" -> {
                val url = call.argument<String>("url")!!
                val params = extractPrintParams(call)
                val jobId = UUID.randomUUID().toString()

                scope.launch {
                    try {
                        // Download image
                        val imageBytes = downloadImage(url)
                        val processedBytes = processImageForThermal(imageBytes, params)

                        val job = PrintJob(
                            id = jobId,
                            imageData = processedBytes,
                            imageUrl = url,
                            copies = params.copies,
                            autoCut = params.autoCut,
                            retryCount = params.retryCount,
                            brightness = params.brightness,
                            contrast = params.contrast,
                            threshold = params.threshold,
                            dithering = params.dithering,
                            paperWidth = params.paperWidth
                        )

                        PrinterForegroundService.printQueue.offer(job)
                        withContext(Dispatchers.Main) {
                            result.success(mapOf("jobId" to jobId, "queued" to true))
                        }
                    } catch (e: Exception) {
                        Log.e(TAG, "Error queuing print job: ${e.message}", e)
                        withContext(Dispatchers.Main) {
                            result.error("PRINT_ERROR", e.message, null)
                        }
                    }
                }
            }

            "print_fromBytes" -> {
                val bytes = call.argument<ByteArray>("bytes")!!
                val params = extractPrintParams(call)
                val jobId = UUID.randomUUID().toString()

                scope.launch {
                    try {
                        val processedBytes = processImageForThermal(bytes, params)
                        val job = PrintJob(
                            id = jobId,
                            imageData = processedBytes,
                            copies = params.copies,
                            autoCut = params.autoCut,
                            retryCount = params.retryCount,
                            brightness = params.brightness,
                            contrast = params.contrast,
                            threshold = params.threshold,
                            dithering = params.dithering,
                            paperWidth = params.paperWidth
                        )
                        PrinterForegroundService.printQueue.offer(job)
                        withContext(Dispatchers.Main) {
                            result.success(mapOf("jobId" to jobId, "queued" to true))
                        }
                    } catch (e: Exception) {
                        withContext(Dispatchers.Main) {
                            result.error("PRINT_ERROR", e.message, null)
                        }
                    }
                }
            }

            "print_testPage" -> {
                scope.launch {
                    try {
                        val printer = getActivePrinter() ?: throw Exception("No printer connected")
                        val testData = EscPosHelper.buildTestPage()
                        printer.write(testData)
                        withContext(Dispatchers.Main) { result.success(true) }
                    } catch (e: Exception) {
                        withContext(Dispatchers.Main) { result.error("TEST_ERROR", e.message, null) }
                    }
                }
            }

            "print_cancelJob" -> {
                val jobId = call.argument<String>("jobId")!!
                val removed = PrinterForegroundService.printQueue.removeIf { it.id == jobId }
                result.success(removed)
            }

            "print_clearQueue" -> {
                PrinterForegroundService.printQueue.clear()
                result.success(true)
            }

            "print_getQueueStatus" -> {
                val queue = PrinterForegroundService.printQueue.map { job ->
                    mapOf(
                        "id" to job.id,
                        "imageUrl" to (job.imageUrl ?: ""),
                        "copies" to job.copies,
                        "createdAt" to job.createdAt
                    )
                }
                result.success(queue)
            }

            "print_getPrinterStatus" -> {
                val status = PrinterForegroundService.printerStatus
                result.success(mapOf(
                    "isConnected" to status.isConnected,
                    "connectionType" to status.connectionType,
                    "paperEmpty" to status.paperEmpty,
                    "overheating" to status.overheating,
                    "lastPrintSuccess" to status.lastPrintSuccess,
                    "lastError" to (status.lastError ?: ""),
                    "totalPrinted" to status.totalPrinted,
                    "queueSize" to PrinterForegroundService.printQueue.size
                ))
            }

            else -> result.notImplemented()
        }
    }

    // ── Image Processing Pipeline ────────────────────────────────────────

    private data class PrintParams(
        val paperWidth: Int = 384,
        val brightness: Int = 0,
        val contrast: Double = 1.0,
        val threshold: Int = 128,
        val dithering: String = "floyd",
        val copies: Int = 1,
        val autoCut: Boolean = true,
        val retryCount: Int = 3,
        val printDensity: Int = 8
    )

    private fun extractPrintParams(call: MethodCall) = PrintParams(
        paperWidth = call.argument<Int>("paperWidth") ?: 384,
        brightness = call.argument<Int>("brightness") ?: 0,
        contrast = call.argument<Double>("contrast") ?: 1.0,
        threshold = call.argument<Int>("threshold") ?: 128,
        dithering = call.argument<String>("dithering") ?: "floyd",
        copies = call.argument<Int>("copies") ?: 1,
        autoCut = call.argument<Boolean>("autoCut") ?: true,
        retryCount = call.argument<Int>("retryCount") ?: 3,
        printDensity = call.argument<Int>("printDensity") ?: 8
    )

    private fun downloadImage(url: String): ByteArray {
        return URL(url).openStream().use { it.readBytes() }
    }

    /**
     * Full thermal image processing pipeline:
     * 1. Decode → 2. Resize → 3. Grayscale → 4. Brightness →
     * 5. Contrast → 6. Threshold/Dither → 7. ESC/POS encode
     */
    private fun processImageForThermal(imageBytes: ByteArray, params: PrintParams): ByteArray {
        // Step 1: Decode
        val options = BitmapFactory.Options().apply { inMutable = true }
        var bitmap = BitmapFactory.decodeByteArray(imageBytes, 0, imageBytes.size, options)
            ?: throw Exception("Failed to decode image")

        // Step 2: Resize to paper width
        val targetWidth = params.paperWidth
        val targetHeight = (bitmap.height * targetWidth.toFloat() / bitmap.width).toInt()
        bitmap = Bitmap.createScaledBitmap(bitmap, targetWidth, targetHeight, true)

        // Step 3: Grayscale
        val grayscale = Bitmap.createBitmap(targetWidth, targetHeight, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(grayscale)
        val paint = Paint()
        val colorMatrix = ColorMatrix()
        colorMatrix.setSaturation(0f)
        paint.colorFilter = ColorMatrixColorFilter(colorMatrix)
        canvas.drawBitmap(bitmap, 0f, 0f, paint)
        bitmap.recycle()

        // Step 4 & 5: Brightness + Contrast adjustments → pixel manipulation
        val width = grayscale.width
        val height = grayscale.height
        val pixels = IntArray(width * height)
        grayscale.getPixels(pixels, 0, width, 0, 0, width, height)
        grayscale.recycle()

        val brightness = params.brightness.toFloat()
        val contrast = params.contrast.toFloat()
        val factor = (259f * (contrast * 255f + 255f)) / (255f * (259f - contrast * 255f))

        for (i in pixels.indices) {
            val pixel = pixels[i]
            var r = Color.red(pixel).toFloat()
            var g = Color.green(pixel).toFloat()
            var b = Color.blue(pixel).toFloat()

            // Grayscale value
            var gray = 0.299f * r + 0.587f * g + 0.114f * b

            // Brightness
            gray = (gray + brightness).coerceIn(0f, 255f)

            // Contrast
            gray = (factor * (gray - 128f) + 128f).coerceIn(0f, 255f)

            val g8 = gray.toInt()
            pixels[i] = Color.rgb(g8, g8, g8)
        }

        // Step 6: Dithering or Threshold
        val monoPixels = when (params.dithering) {
            "floyd" -> floydSteinbergDither(pixels, width, height, params.threshold)
            "atkinson" -> atkinsonDither(pixels, width, height, params.threshold)
            "ordered" -> orderedDither(pixels, width, height, params.threshold)
            else -> applyThreshold(pixels, params.threshold)
        }

        // Step 7: Build ESC/POS raster image command
        return EscPosHelper.buildRasterImage(monoPixels, width, height, params.printDensity)
    }

    /** Floyd-Steinberg dithering algorithm */
    private fun floydSteinbergDither(pixels: IntArray, width: Int, height: Int, threshold: Int): BooleanArray {
        val gray = FloatArray(pixels.size) { Color.red(pixels[it]).toFloat() }
        val mono = BooleanArray(pixels.size)

        for (y in 0 until height) {
            for (x in 0 until width) {
                val idx = y * width + x
                val old = gray[idx]
                val new = if (old < threshold) 0f else 255f
                mono[idx] = new == 0f
                val err = old - new

                if (x + 1 < width) gray[idx + 1] += err * 7f / 16f
                if (y + 1 < height) {
                    if (x - 1 >= 0) gray[idx + width - 1] += err * 3f / 16f
                    gray[idx + width] += err * 5f / 16f
                    if (x + 1 < width) gray[idx + width + 1] += err * 1f / 16f
                }
            }
        }
        return mono
    }

    /** Atkinson dithering algorithm */
    private fun atkinsonDither(pixels: IntArray, width: Int, height: Int, threshold: Int): BooleanArray {
        val gray = FloatArray(pixels.size) { Color.red(pixels[it]).toFloat() }
        val mono = BooleanArray(pixels.size)

        for (y in 0 until height) {
            for (x in 0 until width) {
                val idx = y * width + x
                val old = gray[idx]
                val new = if (old < threshold) 0f else 255f
                mono[idx] = new == 0f
                val err = (old - new) / 8f

                fun add(ox: Int, oy: Int) {
                    val nx = x + ox; val ny = y + oy
                    if (nx in 0 until width && ny in 0 until height)
                        gray[ny * width + nx] += err
                }
                add(1, 0); add(2, 0); add(-1, 1); add(0, 1); add(1, 1); add(0, 2)
            }
        }
        return mono
    }

    /** Ordered (Bayer 4x4) dithering */
    private val BAYER_4X4 = arrayOf(
        intArrayOf(0, 8, 2, 10), intArrayOf(12, 4, 14, 6),
        intArrayOf(3, 11, 1, 9), intArrayOf(15, 7, 13, 5)
    )

    private fun orderedDither(pixels: IntArray, width: Int, height: Int, threshold: Int): BooleanArray {
        return BooleanArray(pixels.size) { idx ->
            val x = idx % width; val y = idx / width
            val gray = Color.red(pixels[idx])
            val bayer = BAYER_4X4[y % 4][x % 4] * 16
            gray + bayer < threshold + 128
        }
    }

    private fun applyThreshold(pixels: IntArray, threshold: Int): BooleanArray {
        return BooleanArray(pixels.size) { Color.red(pixels[it]) < threshold }
    }

    private fun getActivePrinter(): PrinterInterface? {
        return when {
            PrinterForegroundService.usbPrinterManager?.isConnected == true ->
                PrinterForegroundService.usbPrinterManager
            PrinterForegroundService.bluetoothPrinterManager?.isConnected == true ->
                PrinterForegroundService.bluetoothPrinterManager
            else -> null
        }
    }

    // ── EventChannel ─────────────────────────────────────────────────────

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        eventSink = events
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
    }
}