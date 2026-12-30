package com.captionary.captionary

import android.app.ActivityManager
import android.content.Context
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val memoryChannel = "com.captionary.captionary/system_memory"
    private val deviceIdentityChannel = "com.captionary.captionary/device_identity"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, memoryChannel).setMethodCallHandler { call, result ->
            if (call.method == "getMemoryInfo") {
                try {
                    val actManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                    val memInfo = ActivityManager.MemoryInfo()
                    actManager.getMemoryInfo(memInfo)

                    val data = mapOf(
                        "totalMem" to memInfo.totalMem,
                        "availMem" to memInfo.availMem,
                        "lowMemory" to memInfo.lowMemory,
                        "threshold" to memInfo.threshold
                    )
                    result.success(data)
                } catch (e: Exception) {
                    result.error("MEMORY_ERROR", e.message, null)
                }
            } else if (call.method == "scanFile") {
                try {
                    val path = call.argument<String>("path")
                    if (path != null) {
                        android.media.MediaScannerConnection.scanFile(
                            applicationContext,
                            arrayOf(path),
                            arrayOf("video/mp4"),
                            null
                        )
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                } catch (e: Exception) {
                    result.error("SCAN_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }

            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deviceIdentityChannel).setMethodCallHandler { call, result ->
                if (call.method == "getStableDeviceId") {
                    val androidId = Settings.Secure.getString(
                        contentResolver,
                        Settings.Secure.ANDROID_ID
                    )
                    if (androidId.isNullOrBlank()) {
                        result.error("DEVICE_ID_UNAVAILABLE", "Android device ID is unavailable", null)
                    } else {
                        result.success(androidId)
                    }
                } else {
                    result.notImplemented()
                }
            }
        }
    }
}
