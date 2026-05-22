package com.kaesnap_print_service.usb

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.*
import android.os.Build
import android.util.Log
import com.kaesnap_print_service.PrinterInterface
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking

class UsbPrinterManager(private val context: Context) : PrinterInterface {

    companion object {
        const val TAG = "UsbPrinterManager"
        const val ACTION_USB_PERMISSION = "com.kaesnap_print_service.USB_PERMISSION"
        const val WRITE_TIMEOUT_MS = 5000
        const val BUFFER_SIZE = 16384
    }

    private val usbManager: UsbManager =
        context.getSystemService(Context.USB_SERVICE) as UsbManager

    private var usbDevice: UsbDevice? = null
    private var usbConnection: UsbDeviceConnection? = null
    private var usbInterface: UsbInterface? = null
    private var usbEndpointOut: UsbEndpoint? = null

    override var isConnected: Boolean = false
        private set

    private var onStatusCallback: ((Boolean) -> Unit)? = null

    fun listDevices(): List<UsbDevice> {
        return usbManager.deviceList.values
            .filter { isPrinterDevice(it) }
            .toList()
    }

    fun startMonitoring(onStatus: (Boolean) -> Unit) {
        this.onStatusCallback = onStatus
    }

    private fun isPrinterDevice(device: UsbDevice): Boolean {
        // Check if any interface is a printer class (7)
        for (i in 0 until device.interfaceCount) {
            if (device.getInterface(i).interfaceClass == UsbConstants.USB_CLASS_PRINTER) {
                return true
            }
        }
        // Also accept HID devices that might be printers
        return device.deviceClass == UsbConstants.USB_CLASS_PRINTER
    }

    fun connect(deviceId: Int): Boolean {
        val device = usbManager.deviceList.values.find { it.deviceId == deviceId }
            ?: run {
                Log.e(TAG, "Device $deviceId not found")
                return false
            }

        return connectToDevice(device)
    }

    fun connectByDevice(device: UsbDevice): Boolean = connectToDevice(device)

    private fun connectToDevice(device: UsbDevice): Boolean {
        // Check/request permission
        if (!usbManager.hasPermission(device)) {
            requestPermission(device)
            return false
        }

        // Find printer interface and OUT endpoint
        var printerInterface: UsbInterface? = null
        var outEndpoint: UsbEndpoint? = null

        for (i in 0 until device.interfaceCount) {
            val iface = device.getInterface(i)
            if (iface.interfaceClass == UsbConstants.USB_CLASS_PRINTER ||
                iface.interfaceClass == 7) {
                for (j in 0 until iface.endpointCount) {
                    val ep = iface.getEndpoint(j)
                    if (ep.direction == UsbConstants.USB_DIR_OUT) {
                        printerInterface = iface
                        outEndpoint = ep
                        break
                    }
                }
            }
            if (printerInterface != null) break
        }

        // Fallback: use first interface with OUT endpoint
        if (printerInterface == null) {
            for (i in 0 until device.interfaceCount) {
                val iface = device.getInterface(i)
                for (j in 0 until iface.endpointCount) {
                    val ep = iface.getEndpoint(j)
                    if (ep.direction == UsbConstants.USB_DIR_OUT &&
                        ep.type == UsbConstants.USB_ENDPOINT_XFER_BULK) {
                        printerInterface = iface
                        outEndpoint = ep
                        break
                    }
                }
                if (printerInterface != null) break
            }
        }

        if (printerInterface == null || outEndpoint == null) {
            Log.e(TAG, "No suitable interface/endpoint found")
            return false
        }

        val connection = usbManager.openDevice(device) ?: run {
            Log.e(TAG, "Failed to open device")
            return false
        }

        if (!connection.claimInterface(printerInterface, true)) {
            Log.e(TAG, "Failed to claim interface")
            connection.close()
            return false
        }

        usbDevice = device
        usbConnection = connection
        usbInterface = printerInterface
        usbEndpointOut = outEndpoint
        isConnected = true

        Log.d(TAG, "USB printer connected: ${device.deviceName}")
        onStatusCallback?.invoke(true)

        return true
    }

    override fun write(data: ByteArray) {
        val connection = usbConnection ?: throw Exception("USB not connected")
        val endpoint = usbEndpointOut ?: throw Exception("No OUT endpoint")

        var offset = 0
        while (offset < data.size) {
            val chunkSize = minOf(BUFFER_SIZE, data.size - offset)
            val chunk = data.copyOfRange(offset, offset + chunkSize)

            val transferred = connection.bulkTransfer(
                endpoint, chunk, chunk.size, WRITE_TIMEOUT_MS
            )

            if (transferred < 0) {
                throw Exception("USB write failed at offset $offset (transferred=$transferred)")
            }

            offset += transferred
        }

        Log.d(TAG, "Wrote ${data.size} bytes to USB printer")
    }

    override fun disconnect() {
        try {
            usbInterface?.let { usbConnection?.releaseInterface(it) }
            usbConnection?.close()
        } catch (e: Exception) {
            Log.e(TAG, "Error disconnecting USB: ${e.message}")
        } finally {
            usbDevice = null
            usbConnection = null
            usbInterface = null
            usbEndpointOut = null
            isConnected = false
            onStatusCallback?.invoke(false)
        }
    }

    private fun requestPermission(device: UsbDevice) {
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M)
            PendingIntent.FLAG_IMMUTABLE else 0

        val permissionIntent = PendingIntent.getBroadcast(
            context, 0,
            Intent(ACTION_USB_PERMISSION),
            flags
        )

        val filter = IntentFilter(ACTION_USB_PERMISSION)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            context.registerReceiver(permissionReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            context.registerReceiver(permissionReceiver, filter)
        }

        usbManager.requestPermission(device, permissionIntent)
        Log.d(TAG, "Requested USB permission for ${device.deviceName}")
    }

    private val permissionReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context?, intent: Intent?) {
            if (intent?.action == ACTION_USB_PERMISSION) {
                val device = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
                }

                if (intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)) {
                    device?.let { connectToDevice(it) }
                } else {
                    Log.w(TAG, "USB permission denied for ${device?.deviceName}")
                }
                try { context.unregisterReceiver(this) } catch (_: Exception) {}
            }
        }
    }
}

class UsbBroadcastReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        when (intent?.action) {
            UsbManager.ACTION_USB_DEVICE_ATTACHED -> {
                Log.d("UsbBroadcast", "USB device attached")
                // Notify Flutter via service
            }
            UsbManager.ACTION_USB_DEVICE_DETACHED -> {
                Log.d("UsbBroadcast", "USB device detached")
                com.kaesnap_print_service.PrinterForegroundService.usbPrinterManager?.disconnect()
            }
        }
    }
}