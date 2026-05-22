package com.kaesnap_print_service

import android.app.*
import android.content.Intent
import android.graphics.BitmapFactory
import android.graphics.Color
import android.os.*
import android.util.Log
import androidx.core.app.NotificationCompat
import com.kaesnap_print_service.bluetooth.BluetoothPrinterManager
import com.kaesnap_print_service.escpos.EscPosHelper
import com.kaesnap_print_service.usb.UsbPrinterManager
import kotlinx.coroutines.*
import org.json.JSONObject
import java.util.concurrent.LinkedBlockingQueue

class PrinterForegroundService : Service() {

    companion object {
        const val TAG = "PrinterForegroundSvc"
        const val NOTIFICATION_ID = 1001
        const val CHANNEL_ID = "thermal_printer_channel"
        const val CHANNEL_NAME = "Thermal Print Service"

        @Volatile
        var isRunning = false

        // Shared state accessible from plugin
        var usbPrinterManager: UsbPrinterManager? = null
        var bluetoothPrinterManager: BluetoothPrinterManager? = null
        var printerStatus = PrinterStatus()
        var printQueue = LinkedBlockingQueue<PrintJob>(100)

        // Event callback
        var onStatusChanged: ((Map<String, Any>) -> Unit)? = null
    }

    private val serviceScope = CoroutineScope(Dispatchers.IO + SupervisorJob())
    private var printWorkerJob: Job? = null

    override fun onCreate() {
        super.onCreate()
        Log.d(TAG, "PrinterForegroundService created")
        createNotificationChannel()
        usbPrinterManager = UsbPrinterManager(applicationContext)
        bluetoothPrinterManager = BluetoothPrinterManager(applicationContext)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        Log.d(TAG, "PrinterForegroundService started")

        startForeground(NOTIFICATION_ID, buildNotification("Thermal Print Service Running", "Waiting for print jobs..."))
        isRunning = true

        // Start print worker
        startPrintWorker()

        // Monitor USB connections
        usbPrinterManager?.startMonitoring { status ->
            updatePrinterStatus("usb", status)
        }

        return START_STICKY // Restart if killed
    }

    private fun startPrintWorker() {
        printWorkerJob = serviceScope.launch {
            Log.d(TAG, "Print worker started")
            while (isActive) {
                try {
                    val job = withContext(Dispatchers.IO) {
                        printQueue.poll(500, java.util.concurrent.TimeUnit.MILLISECONDS)
                    } ?: continue

                    processPrintJob(job)
                } catch (e: InterruptedException) {
                    break
                } catch (e: Exception) {
                    Log.e(TAG, "Print worker error: ${e.message}", e)
                    delay(1000)
                }
            }
        }
    }

    private suspend fun processPrintJob(job: PrintJob) {
        Log.d(TAG, "Processing job: ${job.id}")

        updateNotification("Printing: ${job.id.take(8)}...")
        broadcastStatus("PRINTING", job.id)

        var attempt = 0
        val maxRetries = job.retryCount

        while (attempt <= maxRetries) {
            try {
                val printer = getActivePrinter() ?: throw Exception("No printer connected")

                // Get image bytes
                val imageData = job.imageData ?: throw Exception("No image data")

                // Send to printer
                val copies = job.copies
                repeat(copies) { copy ->
                    Log.d(TAG, "Printing copy ${copy + 1}/$copies")
                    printer.write(imageData)
                    if (copies > 1 && copy < copies - 1) {
                        delay(500)
                    }
                }

                // Auto cut if enabled
                if (job.autoCut) {
                    printer.write(EscPosHelper.cutPaper())
                }

                printerStatus.lastPrintSuccess = true
                printerStatus.totalPrinted++
                broadcastStatus("SUCCESS", job.id)
                updateNotification("Last print: Success ✓")
                return

            } catch (e: Exception) {
                attempt++
                Log.e(TAG, "Print attempt $attempt failed: ${e.message}")
                printerStatus.lastError = e.message ?: "Unknown error"

                if (attempt <= maxRetries) {
                    broadcastStatus("RETRYING", job.id, mapOf(
                        "attempt" to attempt,
                        "maxRetries" to maxRetries,
                        "error" to (e.message ?: "")
                    ))
                    delay(2000L * attempt) // Exponential backoff
                } else {
                    printerStatus.lastPrintSuccess = false
                    broadcastStatus("FAILED", job.id, mapOf("error" to (e.message ?: "")))
                    updateNotification("Last print: FAILED ✗")
                }
            }
        }
    }

    private fun getActivePrinter(): PrinterInterface? {
        return when {
            usbPrinterManager?.isConnected == true -> usbPrinterManager
            bluetoothPrinterManager?.isConnected == true -> bluetoothPrinterManager
            else -> null
        }
    }

    private fun updatePrinterStatus(type: String, connected: Boolean) {
        printerStatus.isConnected = connected
        printerStatus.connectionType = type
        broadcastStatus(if (connected) "CONNECTED" else "DISCONNECTED", null)

        val notifText = if (connected) "Printer ($type) Connected ●" else "No Printer Connected ○"
        updateNotification(notifText)
    }

    private fun broadcastStatus(status: String, jobId: String?, extra: Map<String, Any> = emptyMap()) {
        val payload = mutableMapOf<String, Any>(
            "status" to status,
            "timestamp" to System.currentTimeMillis(),
            "isConnected" to printerStatus.isConnected,
            "connectionType" to printerStatus.connectionType,
            "queueSize" to printQueue.size,
            "totalPrinted" to printerStatus.totalPrinted,
            "lastError" to (printerStatus.lastError ?: "")
        )
        jobId?.let { payload["jobId"] = it }
        payload.putAll(extra)

        onStatusChanged?.invoke(payload)
    }

    private fun updateNotification(contentText: String) {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIFICATION_ID, buildNotification("Thermal Print Service", contentText))
    }

    private fun buildNotification(title: String, content: String): Notification {
        val pendingIntent = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(content)
            .setSmallIcon(android.R.drawable.stat_notify_sync_noanim)
            .setOngoing(true)
            .setContentIntent(pendingIntent)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID, CHANNEL_NAME, NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Thermal Printer Background Service"
                enableLights(true)
                lightColor = Color.BLUE
            }
            (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(channel)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        super.onDestroy()
        isRunning = false
        printWorkerJob?.cancel()
        serviceScope.cancel()
        usbPrinterManager?.disconnect()
        bluetoothPrinterManager?.disconnect()
        Log.d(TAG, "PrinterForegroundService destroyed")
    }
}

// Data classes
data class PrinterStatus(
    var isConnected: Boolean = false,
    var connectionType: String = "none",
    var paperEmpty: Boolean = false,
    var overheating: Boolean = false,
    var lastPrintSuccess: Boolean = false,
    var lastError: String? = null,
    var totalPrinted: Int = 0
)

data class PrintJob(
    val id: String,
    var imageData: ByteArray? = null,
    val imageUrl: String? = null,
    val copies: Int = 1,
    val autoCut: Boolean = true,
    val retryCount: Int = 3,
    val brightness: Int = 0,
    val contrast: Double = 1.0,
    val threshold: Int = 128,
    val dithering: String = "floyd",
    val paperWidth: Int = 384,
    val createdAt: Long = System.currentTimeMillis()
)

interface PrinterInterface {
    val isConnected: Boolean
    fun write(data: ByteArray)
    fun disconnect()
}