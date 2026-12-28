package com.nengyongbot.dev.new_bot_mobile

import android.content.Intent
import android.net.Uri
import java.io.ByteArrayOutputStream
import com.google.mlkit.vision.barcode.common.Barcode
import com.google.mlkit.vision.codescanner.GmsBarcodeScannerOptions
import com.google.mlkit.vision.codescanner.GmsBarcodeScanning
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : FlutterActivity() {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val active = mutableListOf<MobileConnection>()
    private var alerts: TaskAlerts? = null

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (alerts?.permissionResult(requestCode) == true) return
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    private var scanning = false

    private var inbox: MethodChannel? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        alerts?.opened(intent)
        if (intent.action == Intent.ACTION_SEND) inbox?.invokeMethod("available", null)
    }

    @Suppress("DEPRECATION")
    private fun readIncoming(source: Intent): Map<String, Any> {
        val uri = source.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
        if (uri == null) return mapOf("text" to (source.getStringExtra(Intent.EXTRA_TEXT) ?: ""))
        require(uri.scheme == "content" && uri.authority?.startsWith(packageName) == false)
        val bytes = ByteArrayOutputStream()
        requireNotNull(contentResolver.openInputStream(uri)).use { stream ->
            val buffer = ByteArray(8192)
            while (true) {
                val size = stream.read(buffer)
                if (size < 0) break
                require(bytes.size() + size <= 8000000)
                bytes.write(buffer, 0, size)
            }
        }
        return mapOf("bytes" to bytes.toByteArray())
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        alerts = TaskAlerts(this, messenger)
        inbox = MethodChannel(messenger, "newbot/inbox").apply {
            setMethodCallHandler { call, result ->
                val source = intent
                if (call.method != "take" || source.action != Intent.ACTION_SEND) {
                    result.success(null)
                } else {
                    setIntent(Intent())
                    scope.launch {
                        try {
                            result.success(withContext(Dispatchers.IO) { readIncoming(source) })
                        } catch (_: Exception) {
                            result.error("invalid", null, null)
                        }
                    }
                }
            }
        }
        MethodChannel(messenger, "newbot/phone").setMethodCallHandler { call, result ->
            when (call.method) {
                "version" -> {
                    @Suppress("DEPRECATION")
                    val info = packageManager.getPackageInfo(packageName, 0)
                    @Suppress("DEPRECATION")
                    val build = if (android.os.Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode
                    result.success("${info.versionName} ($build)")
                }
                "database" -> result.success(File(noBackupFilesDir, "phone.db").absolutePath)
                else -> result.notImplemented()
            }
        }
        for (slot in listOf("", "1", "2", "3")) {
            val store = PairingStore(applicationContext, slot)
            for (action in listOf(true, false)) {
                val connection = MobileConnection(scope, action)
                active.add(connection)
                val name = if (action) "action" else "connection"
                EventChannel(messenger, "newbot/$name$slot").setStreamHandler(connection)
            }
            MethodChannel(messenger, "newbot/pairing$slot").setMethodCallHandler { call, result ->
                when (call.method) {
                    "scan" -> scan(result)
                    "save", "remove", "read" -> scope.launch {
                        try {
                            val data = withContext(Dispatchers.IO) {
                                when (call.method) {
                                    "read" -> store.read()
                                    "remove" -> {
                                        store.remove()
                                        null
                                    }
                                    else -> {
                                        store.save(requireNotNull(call.arguments as? String))
                                        null
                                    }
                                }
                            }
                            result.success(data)
                        } catch (error: CancellationException) {
                            throw error
                        } catch (_: Exception) {
                            result.error("storage", null, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun scan(result: MethodChannel.Result) {
        if (scanning) return result.error("camera", null, null)
        scanning = true
        try {
            val options = GmsBarcodeScannerOptions.Builder().setBarcodeFormats(Barcode.FORMAT_QR_CODE).build()
            GmsBarcodeScanning.getClient(this, options).startScan().addOnCompleteListener { task ->
                scanning = false
                if (!isDestroyed) {
                    when {
                        task.isCanceled -> result.success(null)
                        task.isSuccessful -> result.success(task.result.rawValue)
                        else -> result.error("camera", null, null)
                    }
                }
            }
        } catch (_: Exception) {
            scanning = false
            result.error("camera", null, null)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        active.forEach { it.onCancel(null) }
        active.clear()
        alerts?.close()
        alerts = null
        inbox?.setMethodCallHandler(null)
        inbox = null
        scope.cancel()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
