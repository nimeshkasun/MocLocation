package com.nimeshkasun.moc_location

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.location.Location
import android.location.LocationManager
import android.location.provider.ProviderProperties
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.google.android.gms.location.FusedLocationProviderClient
import com.google.android.gms.location.LocationServices
import kotlin.math.cos

/**
 * Foreground service that keeps pushing a fake location into every location
 * provider (GPS, network, fused) once per second, so that every app on the
 * device – Google Maps included – sees the mocked position, even while this
 * app is in the background or the screen is off.
 *
 * Requires this app to be selected as the "mock location app" in
 * Settings → Developer options → Select mock location app.
 */
class MockLocationService : Service() {

    companion object {
        private const val TAG = "MockLocationService"
        private const val CHANNEL_ID = "mock_location_channel"
        private const val NOTIFICATION_ID = 4711
        private const val UPDATE_INTERVAL_MS = 1000L

        const val ACTION_START = "com.nimeshkasun.moc_location.START"
        const val ACTION_STOP = "com.nimeshkasun.moc_location.STOP"
        const val EXTRA_LAT = "lat"
        const val EXTRA_LNG = "lng"
        const val EXTRA_ACCURACY = "accuracy"
        const val EXTRA_ALTITUDE = "altitude"
        const val EXTRA_JITTER = "jitter"
        const val EXTRA_LABEL = "label"

        @Volatile var isRunning = false; private set
        @Volatile var latitude = 0.0; private set
        @Volatile var longitude = 0.0; private set
        @Volatile var label: String? = null; private set
        @Volatile var lastError: String? = null; private set
        @Volatile var startedAt: Long = 0L; private set

        /** Listener used by MainActivity to stream status to Flutter. */
        var statusListener: ((Map<String, Any?>) -> Unit)? = null

        fun status(): Map<String, Any?> = mapOf(
            "running" to isRunning,
            "lat" to latitude,
            "lng" to longitude,
            "label" to label,
            "error" to lastError,
            "startedAt" to startedAt,
        )

        private fun publish() {
            val s = status()
            Handler(Looper.getMainLooper()).post { statusListener?.invoke(s) }
        }
    }

    private val providers = listOf(LocationManager.GPS_PROVIDER, LocationManager.NETWORK_PROVIDER)
    private val handler = Handler(Looper.getMainLooper())
    private lateinit var locationManager: LocationManager
    private var fusedClient: FusedLocationProviderClient? = null
    private var wakeLock: PowerManager.WakeLock? = null

    private var accuracy = 3f
    private var altitude = 10.0
    private var jitter = false
    private var addedProviders = mutableListOf<String>()

    private val ticker = object : Runnable {
        override fun run() {
            if (!isRunning) return
            pushLocation()
            handler.postDelayed(this, UPDATE_INTERVAL_MS)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        locationManager = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        fusedClient = try {
            LocationServices.getFusedLocationProviderClient(this)
        } catch (t: Throwable) {
            Log.w(TAG, "Fused location client unavailable (no Play services?)", t)
            null
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopMocking()
                return START_NOT_STICKY
            }
            ACTION_START -> {
                latitude = intent.getDoubleExtra(EXTRA_LAT, latitude)
                longitude = intent.getDoubleExtra(EXTRA_LNG, longitude)
                accuracy = intent.getFloatExtra(EXTRA_ACCURACY, accuracy)
                altitude = intent.getDoubleExtra(EXTRA_ALTITUDE, altitude)
                jitter = intent.getBooleanExtra(EXTRA_JITTER, jitter)
                label = intent.getStringExtra(EXTRA_LABEL)
                saveLastState()
            }
            null -> {
                // Restarted by the system after being killed (START_STICKY) – restore.
                val p = getSharedPreferences("mock_state", MODE_PRIVATE)
                if (!p.getBoolean("running", false)) {
                    stopSelf(); return START_NOT_STICKY
                }
                latitude = p.getFloat("lat", 0f).toDouble()
                longitude = p.getFloat("lng", 0f).toDouble()
                accuracy = p.getFloat("accuracy", 3f)
                jitter = p.getBoolean("jitter", false)
                label = p.getString("label", null)
            }
        }

        startAsForeground()

        if (!isRunning) {
            if (!setupProviders()) {
                stopMocking()
                return START_NOT_STICKY
            }
            isRunning = true
            lastError = null
            startedAt = System.currentTimeMillis()
            acquireWakeLock()
            handler.post(ticker)
        } else {
            // Location changed while running – push immediately and refresh notification.
            pushLocation()
            notificationManager().notify(NOTIFICATION_ID, buildNotification())
        }
        markRunning(true)
        publish()
        return START_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacks(ticker)
        teardownProviders()
        releaseWakeLock()
        isRunning = false
        publish()
        super.onDestroy()
    }

    // ---------------------------------------------------------------- providers

    @Suppress("DEPRECATION")
    private fun setupProviders(): Boolean {
        addedProviders.clear()
        for (provider in providers) {
            try {
                try { locationManager.removeTestProvider(provider) } catch (_: Exception) {}
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val props = ProviderProperties.Builder()
                        .setHasNetworkRequirement(provider == LocationManager.NETWORK_PROVIDER)
                        .setHasSatelliteRequirement(provider == LocationManager.GPS_PROVIDER)
                        .setHasAltitudeSupport(true)
                        .setHasSpeedSupport(true)
                        .setHasBearingSupport(true)
                        .setPowerUsage(ProviderProperties.POWER_USAGE_LOW)
                        .setAccuracy(ProviderProperties.ACCURACY_FINE)
                        .build()
                    locationManager.addTestProvider(provider, props)
                } else {
                    locationManager.addTestProvider(
                        provider,
                        provider == LocationManager.NETWORK_PROVIDER,
                        provider == LocationManager.GPS_PROVIDER,
                        false, false, true, true, true,
                        android.location.Criteria.POWER_LOW,
                        android.location.Criteria.ACCURACY_FINE,
                    )
                }
                locationManager.setTestProviderEnabled(provider, true)
                addedProviders.add(provider)
            } catch (se: SecurityException) {
                lastError = "not_mock_app"
                Log.e(TAG, "Not selected as mock location app", se)
                return false
            } catch (e: Exception) {
                // Some devices don't allow overriding a provider – keep going with the others.
                Log.w(TAG, "Could not add test provider $provider", e)
            }
        }

        try {
            fusedClient?.setMockMode(true)
        } catch (se: SecurityException) {
            Log.w(TAG, "Fused mock mode refused", se)
        }

        if (addedProviders.isEmpty() && fusedClient == null) {
            lastError = "no_providers"
            return false
        }
        return true
    }

    private fun teardownProviders() {
        for (provider in addedProviders) {
            try {
                locationManager.setTestProviderEnabled(provider, false)
                locationManager.removeTestProvider(provider)
            } catch (_: Exception) {}
        }
        addedProviders.clear()
        try { fusedClient?.setMockMode(false) } catch (_: Exception) {}
    }

    @SuppressLint("MissingPermission")
    private fun pushLocation() {
        var lat = latitude
        var lng = longitude
        if (jitter) {
            // Tiny (~±1.5 m) random drift so the position looks "alive" to apps that expect noise.
            val meters = 1.5
            lat += (Math.random() - 0.5) * 2 * meters / 111_320.0
            lng += (Math.random() - 0.5) * 2 * meters / (111_320.0 * cos(Math.toRadians(lat)))
        }

        for (provider in addedProviders) {
            try {
                locationManager.setTestProviderLocation(provider, buildLocation(provider, lat, lng))
            } catch (se: SecurityException) {
                lastError = "not_mock_app"
                publish()
                stopMocking()
                return
            } catch (e: Exception) {
                Log.w(TAG, "setTestProviderLocation failed for $provider", e)
            }
        }
        try {
            fusedClient?.setMockLocation(buildLocation("fused", lat, lng))
        } catch (e: Exception) {
            Log.w(TAG, "Fused setMockLocation failed", e)
        }
    }

    private fun buildLocation(provider: String, lat: Double, lng: Double): Location =
        Location(provider).apply {
            latitude = lat
            longitude = lng
            altitude = this@MockLocationService.altitude
            accuracy = this@MockLocationService.accuracy
            speed = 0f
            bearing = 0f
            time = System.currentTimeMillis()
            elapsedRealtimeNanos = SystemClock.elapsedRealtimeNanos()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                verticalAccuracyMeters = 3f
                speedAccuracyMetersPerSecond = 0.1f
                bearingAccuracyDegrees = 0.1f
            }
        }

    // ------------------------------------------------------------- lifecycle

    private fun stopMocking() {
        handler.removeCallbacks(ticker)
        teardownProviders()
        releaseWakeLock()
        isRunning = false
        markRunning(false)
        publish()
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun startAsForeground() {
        createChannel()
        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q)
            ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION else 0
        ServiceCompat.startForeground(this, NOTIFICATION_ID, buildNotification(), type)
    }

    private fun acquireWakeLock() {
        if (wakeLock?.isHeld == true) return
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "MocLocation::mock").apply {
            setReferenceCounted(false)
            acquire()
        }
    }

    private fun releaseWakeLock() {
        try { wakeLock?.takeIf { it.isHeld }?.release() } catch (_: Exception) {}
        wakeLock = null
    }

    private fun saveLastState() {
        getSharedPreferences("mock_state", MODE_PRIVATE).edit()
            .putFloat("lat", latitude.toFloat())
            .putFloat("lng", longitude.toFloat())
            .putFloat("accuracy", accuracy)
            .putBoolean("jitter", jitter)
            .putString("label", label)
            .apply()
    }

    private fun markRunning(running: Boolean) {
        getSharedPreferences("mock_state", MODE_PRIVATE).edit().putBoolean("running", running).apply()
    }

    // ---------------------------------------------------------- notification

    private fun notificationManager() =
        getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID, "Mock location", NotificationManager.IMPORTANCE_LOW
            ).apply {
                description = "Shown while the GPS location is being mocked"
                setShowBadge(false)
            }
            notificationManager().createNotificationChannel(channel)
        }
    }

    private fun buildNotification(): Notification {
        val openIntent = PendingIntent.getActivity(
            this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val stopIntent = PendingIntent.getService(
            this, 1,
            Intent(this, MockLocationService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val coords = "%.6f, %.6f".format(latitude, longitude)
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_mock)
            .setContentTitle(label?.takeIf { it.isNotBlank() } ?: "Mocking location")
            .setContentText(coords)
            .setSubText("MocLocation active")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(openIntent)
            .setColor(0xFF7C5CFF.toInt())
            .addAction(0, "Stop", stopIntent)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }
}
