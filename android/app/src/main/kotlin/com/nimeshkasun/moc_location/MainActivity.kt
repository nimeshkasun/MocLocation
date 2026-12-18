package com.nimeshkasun.moc_location

import android.Manifest
import android.annotation.SuppressLint
import android.app.AppOpsManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.LocationManager
import android.os.Build
import android.os.Process
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val methodChannelName = "moc_location/control"
    private val eventChannelName = "moc_location/status"
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, methodChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "platformInfo" -> result.success(
                    mapOf(
                        "platform" to "android",
                        "supportsSystemMock" to true,
                        "sdk" to Build.VERSION.SDK_INT,
                        "packageName" to packageName,
                    )
                )
                "checkSetup" -> result.success(checkSetup())
                "requestPermissions" -> requestPermissions(result)
                "openDeveloperOptions" -> result.success(openDeveloperOptions())
                "openAppSettings" -> {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                            .setData(android.net.Uri.parse("package:$packageName"))
                    )
                    result.success(true)
                }
                "startMock" -> {
                    val lat = call.argument<Double>("lat")
                    val lng = call.argument<Double>("lng")
                    if (lat == null || lng == null) {
                        result.error("bad_args", "lat/lng required", null); return@setMethodCallHandler
                    }
                    if (!isMockLocationApp()) {
                        result.error("not_mock_app", "Select this app as mock location app in Developer options", null)
                        return@setMethodCallHandler
                    }
                    if (!hasLocationPermission()) {
                        result.error("no_permission", "Location permission is required", null)
                        return@setMethodCallHandler
                    }
                    val intent = Intent(this, MockLocationService::class.java).apply {
                        action = MockLocationService.ACTION_START
                        putExtra(MockLocationService.EXTRA_LAT, lat)
                        putExtra(MockLocationService.EXTRA_LNG, lng)
                        putExtra(MockLocationService.EXTRA_ACCURACY, (call.argument<Double>("accuracy") ?: 3.0).toFloat())
                        putExtra(MockLocationService.EXTRA_ALTITUDE, call.argument<Double>("altitude") ?: 10.0)
                        putExtra(MockLocationService.EXTRA_JITTER, call.argument<Boolean>("jitter") ?: false)
                        putExtra(MockLocationService.EXTRA_LABEL, call.argument<String>("label"))
                    }
                    ContextCompat.startForegroundService(this, intent)
                    result.success(true)
                }
                "stopMock" -> {
                    if (MockLocationService.isRunning) {
                        startService(
                            Intent(this, MockLocationService::class.java)
                                .setAction(MockLocationService.ACTION_STOP)
                        )
                    }
                    result.success(true)
                }
                "status" -> result.success(MockLocationService.status())
                "lastKnownLocation" -> result.success(lastKnownLocation())
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, eventChannelName).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                MockLocationService.statusListener = { events.success(it) }
                events.success(MockLocationService.status())
            }

            override fun onCancel(arguments: Any?) {
                MockLocationService.statusListener = null
            }
        })
    }

    // ------------------------------------------------------------------ setup

    private fun checkSetup(): Map<String, Any> = mapOf(
        "locationPermission" to hasLocationPermission(),
        "notificationPermission" to hasNotificationPermission(),
        "developerOptions" to isDeveloperOptionsEnabled(),
        "mockApp" to isMockLocationApp(),
    )

    private fun hasLocationPermission() =
        ContextCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

    private fun hasNotificationPermission() =
        Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED

    private fun isDeveloperOptionsEnabled() =
        Settings.Global.getInt(contentResolver, Settings.Global.DEVELOPMENT_SETTINGS_ENABLED, 0) != 0

    private fun isMockLocationApp(): Boolean = try {
        val ops = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_MOCK_LOCATION, Process.myUid(), packageName)
        } else {
            @Suppress("DEPRECATION")
            ops.checkOpNoThrow(AppOpsManager.OPSTR_MOCK_LOCATION, Process.myUid(), packageName)
        }
        mode == AppOpsManager.MODE_ALLOWED
    } catch (_: Exception) {
        false
    }

    private fun openDeveloperOptions(): Boolean = try {
        startActivity(
            Intent(Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        )
        true
    } catch (_: Exception) {
        // Developer options not enabled yet – send the user to "About phone" to tap Build number.
        try {
            startActivity(Intent(Settings.ACTION_DEVICE_INFO_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        } catch (_: Exception) {
            startActivity(Intent(Settings.ACTION_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
        false
    }

    private fun requestPermissions(result: MethodChannel.Result) {
        val perms = mutableListOf(
            Manifest.permission.ACCESS_FINE_LOCATION,
            Manifest.permission.ACCESS_COARSE_LOCATION,
        )
        if (Build.VERSION.SDK_INT >= 33) perms.add(Manifest.permission.POST_NOTIFICATIONS)
        pendingPermissionResult?.success(checkSetup())
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(this, perms.toTypedArray(), 1001)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 1001) {
            pendingPermissionResult?.success(checkSetup())
            pendingPermissionResult = null
        }
    }

    @SuppressLint("MissingPermission")
    private fun lastKnownLocation(): Map<String, Double>? {
        if (!hasLocationPermission()) return null
        val lm = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        val best = lm.getProviders(true)
            .mapNotNull { runCatching { lm.getLastKnownLocation(it) }.getOrNull() }
            .maxByOrNull { it.time } ?: return null
        return mapOf("lat" to best.latitude, "lng" to best.longitude)
    }
}
