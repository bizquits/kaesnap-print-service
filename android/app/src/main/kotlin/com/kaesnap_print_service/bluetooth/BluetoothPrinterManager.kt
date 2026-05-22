package com.kaesnap_print_service.bluetooth

import android.annotation.SuppressLint
import android.bluetooth.*
import android.content.Context
import android.os.Build
import android.util.Log
import com.kaesnap_print_service.PrinterInterface
import kotlinx.coroutines.*
import java.io.OutputStream
import java.util.UUID

@SuppressLint("MissingPermission")
class BluetoothPrinterManager(private val context: Context) : PrinterInterface {

    companion object {
        const val TAG = "BluetoothPrinterManager"
        val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
        const val CONNECT_TIMEOUT_MS = 10_000L
        const val WRITE_BUFFER_SIZE = 4096
    }

    data class BtDeviceInfo(val name: String, val address: String, val type: Int)

    private val bluetoothAdapter: BluetoothAdapter? =
        (context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager)?.adapter

    private var socket: BluetoothSocket? = null
    private var outputStream: OutputStream? = null
    private var autoReconnectJob: Job? = null
    private var targetAddress: String? = null

    override var isConnected: Boolean = false
        private set

    private var onStatusCallback: ((Boolean) -> Unit)? = null

    fun getPairedDevices(): List<BtDeviceInfo> {
        if (bluetoothAdapter?.isEnabled != true) return emptyList()
        return bluetoothAdapter.bondedDevices?.map { device ->
            BtDeviceInfo(
                name = device.name ?: "Unknown",
                address = device.address,
                type = device.type
            )
        } ?: emptyList()
    }

    fun setStatusCallback(callback: (Boolean) -> Unit) {
        onStatusCallback = callback
    }

    fun connect(address: String): Boolean {
        targetAddress = address

        val adapter = bluetoothAdapter ?: run {
            Log.e(TAG, "Bluetooth not available")
            return false
        }

        if (!adapter.isEnabled) {
            Log.e(TAG, "Bluetooth disabled")
            return false
        }

        val device = adapter.getRemoteDevice(address)
        return connectToDevice(device)
    }

    private fun connectToDevice(device: BluetoothDevice): Boolean {
        try {
            disconnect()

            // Cancel discovery to improve connection speed
            bluetoothAdapter?.cancelDiscovery()

            val btSocket = device.createRfcommSocketToServiceRecord(SPP_UUID)
            btSocket.connect()

            socket = btSocket
            outputStream = btSocket.outputStream
            isConnected = true

            Log.d(TAG, "Bluetooth printer connected: ${device.name} (${device.address})")
            onStatusCallback?.invoke(true)

            return true
        } catch (e: Exception) {
            Log.e(TAG, "Bluetooth connect error: ${e.message}", e)

            // Try fallback method for some devices
            return try {
                val btSocket = device.javaClass
                    .getMethod("createRfcommSocket", Int::class.java)
                    .invoke(device, 1) as BluetoothSocket
                btSocket.connect()

                socket = btSocket
                outputStream = btSocket.outputStream
                isConnected = true
                Log.d(TAG, "Connected via fallback method")
                onStatusCallback?.invoke(true)
                true
            } catch (e2: Exception) {
                Log.e(TAG, "Fallback connect failed: ${e2.message}")
                disconnect()
                false
            }
        }
    }

    override fun write(data: ByteArray) {
        val os = outputStream ?: throw Exception("Bluetooth not connected")

        try {
            var offset = 0
            while (offset < data.size) {
                val chunkSize = minOf(WRITE_BUFFER_SIZE, data.size - offset)
                os.write(data, offset, chunkSize)
                os.flush()
                offset += chunkSize
                Thread.sleep(10) // Small delay between chunks for stable transmission
            }
            Log.d(TAG, "Wrote ${data.size} bytes to Bluetooth printer")
        } catch (e: Exception) {
            isConnected = false
            onStatusCallback?.invoke(false)
            throw Exception("Bluetooth write failed: ${e.message}")
        }
    }

    override fun disconnect() {
        autoReconnectJob?.cancel()
        try {
            outputStream?.close()
            socket?.close()
        } catch (e: Exception) {
            Log.e(TAG, "Error disconnecting BT: ${e.message}")
        } finally {
            socket = null
            outputStream = null
            isConnected = false
            onStatusCallback?.invoke(false)
        }
    }

    /**
     * Enable auto-reconnect with exponential backoff
     */
    fun startAutoReconnect(scope: CoroutineScope) {
        autoReconnectJob = scope.launch {
            var delay = 2000L
            while (isActive) {
                delay(delay)
                if (!isConnected && targetAddress != null) {
                    Log.d(TAG, "Attempting auto-reconnect to $targetAddress")
                    val success = connect(targetAddress!!)
                    delay = if (success) 2000L else minOf(delay * 2, 30000L)
                }
            }
        }
    }
}