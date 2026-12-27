package com.example.calon_mantoe

import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothSocket
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException

class MainActivity : FlutterActivity() {
    private val bluetoothPermissionChannel = "calon_mantoe/bluetooth_permissions"
    private val nativePrinterChannel = "calon_mantoe/native_bluetooth_printer"
    private val appPermissionChannel = "calon_mantoe/app_permissions"
    private val bluetoothPermissionRequestCode = 4120
    private val startupPermissionRequestCode = 4121
    private val sppUuid = UUID.fromString("00001101-0000-1000-8000-00805f9b34fb")
    private val printerLogTag = "NativeBtPrinter"
    private var pendingBluetoothPermissionResult: MethodChannel.Result? = null
    private var pendingStartupPermissionResult: MethodChannel.Result? = null

    /**
     * Opening and writing a printer socket block, for many seconds when the
     * printer does not answer. On the main thread that froze the app until
     * Android closed it, so this one thread does that work, in call order.
     */
    private val printerExecutor: ExecutorService = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile private var printerSocket: BluetoothSocket? = null
    @Volatile private var printerName: String? = null
    @Volatile private var printerAddress: String? = null
    @Volatile private var printerMode: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            bluetoothPermissionChannel,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestBluetooth" -> requestBluetoothPermissions(result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            appPermissionChannel,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "requestStartup" -> requestStartupPermissions(result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            nativePrinterChannel,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "pairedDevices" -> pairedPrinterDevices(result)
                "connect" -> {
                    val address = call.argument<String>("address")
                    if (address == null) {
                        result.error("missing_address", "Printer address is required", null)
                    } else {
                        runOnPrinterThread(result) { connectPrinter(address, it) }
                    }
                }
                "disconnect" -> runOnPrinterThread(result) { disconnectPrinter(it) }
                "status" -> printerStatus(result)
                "writeBytes" -> {
                    val bytes = call.arguments as? ByteArray
                    if (bytes == null) {
                        result.error("missing_bytes", "Printer bytes are required", null)
                    } else {
                        runOnPrinterThread(result) { writePrinterBytes(bytes, it) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        printerExecutor.shutdown()
        super.onDestroy()
    }

    /**
     * Runs [work] on the printer thread. Its answer reaches Flutter on the
     * main thread, as the channel requires, and anything it throws becomes an
     * error answer instead of closing the app.
     */
    private fun runOnPrinterThread(
        result: MethodChannel.Result,
        work: (MethodChannel.Result) -> Unit,
    ) {
        val reply = MainThreadResult(result)
        try {
            printerExecutor.execute {
                try {
                    work(reply)
                } catch (error: Exception) {
                    Log.e(printerLogTag, "printer call failed", error)
                    reply.error(
                        "printer_failed",
                        "Printer tidak merespons. Hubungkan ulang printer lalu coba lagi.",
                        null,
                    )
                }
            }
        } catch (_: RejectedExecutionException) {
            reply.error("printer_unavailable", "Printer sedang tidak tersedia.", null)
        }
    }

    /** Answers Flutter on the main thread, once; later answers are dropped. */
    private inner class MainThreadResult(
        private val result: MethodChannel.Result,
    ) : MethodChannel.Result {
        private var answered = false

        override fun success(value: Any?) = answer { result.success(value) }

        override fun error(code: String, message: String?, details: Any?) =
            answer { result.error(code, message, details) }

        override fun notImplemented() = answer { result.notImplemented() }

        private fun answer(send: () -> Unit) {
            mainHandler.post {
                if (!answered) {
                    answered = true
                    send()
                }
            }
        }
    }

    private fun requestBluetoothPermissions(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            result.success(true)
            return
        }

        val permissions = arrayOf(
            Manifest.permission.BLUETOOTH_CONNECT,
            Manifest.permission.BLUETOOTH_SCAN,
        )
        val granted = permissions.all { permission ->
            ContextCompat.checkSelfPermission(
                this,
                permission,
            ) == PackageManager.PERMISSION_GRANTED
        }

        if (granted) {
            result.success(true)
            return
        }

        pendingBluetoothPermissionResult?.success(false)
        pendingBluetoothPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            permissions,
            bluetoothPermissionRequestCode,
        )
    }

    /**
     * What the cashier needs, asked once on the first launch: the camera
     * (attendance selfie), location (attendance) and, from Android 12,
     * Bluetooth (receipt printer). Older Android grants Bluetooth at install.
     */
    private fun startupPermissions(): List<String> {
        val permissions = mutableListOf(
            Manifest.permission.CAMERA,
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            permissions += Manifest.permission.BLUETOOTH_CONNECT
            permissions += Manifest.permission.BLUETOOTH_SCAN
        }
        return permissions
    }

    private fun isGranted(permission: String): Boolean =
        ContextCompat.checkSelfPermission(this, permission) ==
            PackageManager.PERMISSION_GRANTED

    private fun startupPermissionState(): Map<String, Boolean> =
        startupPermissions().associateWith { isGranted(it) }

    /**
     * Asks for the startup permissions not granted yet, in one request, and
     * answers with whether each one is granted.
     */
    private fun requestStartupPermissions(result: MethodChannel.Result) {
        val missing = startupPermissions().filterNot { isGranted(it) }
        if (missing.isEmpty()) {
            result.success(startupPermissionState())
            return
        }

        pendingStartupPermissionResult?.success(startupPermissionState())
        pendingStartupPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            missing.toTypedArray(),
            startupPermissionRequestCode,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        when (requestCode) {
            bluetoothPermissionRequestCode -> {
                val granted = grantResults.isNotEmpty() && grantResults.all { result ->
                    result == PackageManager.PERMISSION_GRANTED
                }
                pendingBluetoothPermissionResult?.success(granted)
                pendingBluetoothPermissionResult = null
            }
            startupPermissionRequestCode -> {
                pendingStartupPermissionResult?.success(startupPermissionState())
                pendingStartupPermissionResult = null
            }
        }
    }

    private fun pairedPrinterDevices(result: MethodChannel.Result) {
        val adapter = BluetoothAdapter.getDefaultAdapter()
        if (adapter == null) {
            result.error("bluetooth_unavailable", "Bluetooth tidak tersedia di perangkat ini.", null)
            return
        }
        if (!hasBluetoothPermission()) {
            result.error("permission_denied", "Izin Bluetooth belum aktif.", null)
            return
        }

        val devices = adapter.bondedDevices.map { device ->
            mapOf(
                "name" to (device.name ?: device.address),
                "address" to device.address,
            )
        }
        result.success(devices)
    }

    private fun connectPrinter(address: String, result: MethodChannel.Result) {
        val adapter = BluetoothAdapter.getDefaultAdapter()
        if (adapter == null) {
            result.error("bluetooth_unavailable", "Bluetooth tidak tersedia di perangkat ini.", null)
            return
        }
        if (!adapter.isEnabled) {
            result.error("bluetooth_disabled", "Bluetooth belum aktif.", null)
            return
        }
        if (!hasBluetoothPermission()) {
            result.error("permission_denied", "Izin Bluetooth belum aktif.", null)
            return
        }

        disconnectPrinterSilently()
        adapter.cancelDiscovery()
        Log.i(printerLogTag, "connect start address=$address")

        val device = try {
            adapter.getRemoteDevice(address)
        } catch (error: IllegalArgumentException) {
            result.error("invalid_address", "MAC address printer tidak valid.", null)
            return
        }

        val insecure = tryConnect(device, insecure = true)
        if (insecure != null) {
            saveConnectedPrinter(device, insecure, "native_insecure")
            Log.i(printerLogTag, "connect success mode=native_insecure")
            result.success(printerStatusMap())
            return
        }

        val secure = tryConnect(device, insecure = false)
        if (secure != null) {
            saveConnectedPrinter(device, secure, "native_secure")
            Log.i(printerLogTag, "connect success mode=native_secure")
            result.success(printerStatusMap())
            return
        }

        val channelOne = tryConnectChannelOne(device)
        if (channelOne != null) {
            saveConnectedPrinter(device, channelOne, "native_channel_1")
            Log.i(printerLogTag, "connect success mode=native_channel_1")
            result.success(printerStatusMap())
            return
        }

        Log.e(printerLogTag, "connect failed all native modes")

        result.error(
            "connect_failed",
            "Gagal membuka socket Bluetooth printer. Pastikan printer tidak dipakai aplikasi/device lain.",
            null,
        )
    }

    private fun tryConnect(device: BluetoothDevice, insecure: Boolean): BluetoothSocket? {
        val mode = if (insecure) "native_insecure" else "native_secure"
        Log.i(printerLogTag, "try connect mode=$mode")
        val socket = try {
            if (insecure) {
                device.createInsecureRfcommSocketToServiceRecord(sppUuid)
            } else {
                device.createRfcommSocketToServiceRecord(sppUuid)
            }
        } catch (_: SecurityException) {
            return null
        }

        return try {
            socket.connect()
            Thread.sleep(500)
            socket
        } catch (_: IOException) {
            Log.e(printerLogTag, "connect failed mode=$mode")
            try {
                socket.close()
            } catch (_: IOException) {
            }
            null
        } catch (_: SecurityException) {
            Log.e(printerLogTag, "connect security failed mode=$mode")
            try {
                socket.close()
            } catch (_: IOException) {
            }
            null
        }
    }

    private fun tryConnectChannelOne(device: BluetoothDevice): BluetoothSocket? {
        Log.i(printerLogTag, "try connect mode=native_channel_1")
        val socket = try {
            val method = device.javaClass.getMethod("createRfcommSocket", Int::class.javaPrimitiveType)
            method.invoke(device, 1) as BluetoothSocket
        } catch (_: Exception) {
            return null
        }

        return try {
            socket.connect()
            Thread.sleep(500)
            socket
        } catch (_: IOException) {
            Log.e(printerLogTag, "connect failed mode=native_channel_1")
            try {
                socket.close()
            } catch (_: IOException) {
            }
            null
        } catch (_: SecurityException) {
            Log.e(printerLogTag, "connect security failed mode=native_channel_1")
            try {
                socket.close()
            } catch (_: IOException) {
            }
            null
        }
    }

    private fun saveConnectedPrinter(device: BluetoothDevice, socket: BluetoothSocket, mode: String) {
        printerSocket = socket
        printerName = try {
            device.name ?: device.address
        } catch (_: SecurityException) {
            device.address
        }
        printerAddress = device.address
        printerMode = mode
    }

    private fun disconnectPrinter(result: MethodChannel.Result) {
        disconnectPrinterSilently()
        result.success(printerStatusMap())
    }

    private fun disconnectPrinterSilently() {
        try {
            printerSocket?.close()
        } catch (_: IOException) {
        }
        printerSocket = null
        printerName = null
        printerAddress = null
        printerMode = null
    }

    private fun printerStatus(result: MethodChannel.Result) {
        result.success(printerStatusMap())
    }

    private fun printerStatusMap(): Map<String, Any?> {
        val connected = printerSocket?.isConnected == true
        return mapOf(
            "connected" to connected,
            "name" to if (connected) printerName else null,
            "address" to if (connected) printerAddress else null,
            "mode" to if (connected) printerMode else null,
        )
    }

    private fun writePrinterBytes(bytes: ByteArray, result: MethodChannel.Result) {
        val socket = printerSocket
        if (socket == null || !socket.isConnected) {
            result.error("not_connected", "Printer Bluetooth belum terhubung.", null)
            return
        }

        try {
            Log.i(printerLogTag, "write bytes length=${bytes.size} mode=$printerMode")
            socket.outputStream.write(bytes)
            socket.outputStream.flush()
            Log.i(printerLogTag, "write success length=${bytes.size} mode=$printerMode")
            result.success(true)
        } catch (error: IOException) {
            Log.e(printerLogTag, "write failed mode=$printerMode", error)
            disconnectPrinterSilently()
            result.error("write_failed", "Gagal mengirim data ke printer.", null)
        }
    }

    private fun hasBluetoothPermission(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.BLUETOOTH_CONNECT,
        ) == PackageManager.PERMISSION_GRANTED && ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.BLUETOOTH_SCAN,
        ) == PackageManager.PERMISSION_GRANTED
    }
}
