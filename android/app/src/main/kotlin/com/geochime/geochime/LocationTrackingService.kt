package com.geochime.geochime

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import com.google.android.gms.location.FusedLocationProviderClient
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import io.flutter.plugin.common.EventChannel
import kotlin.math.roundToInt

class LocationTrackingService : Service() {

    private lateinit var fusedClient: FusedLocationProviderClient
    private var currentIntervalMs: Long = 30_000L
    private val wasInside = mutableMapOf<String, Boolean>()
    private val enteredZoneAtMs = mutableMapOf<String, Long>()
    private val preAlertSent = mutableSetOf<String>()
    private val firedThisVisit = mutableSetOf<String>()

    private val watchdogHandler = Handler(Looper.getMainLooper())
    private var lastLocationAtMs: Long = System.currentTimeMillis()
    private var gpsLostNotified = false

    private val gpsWatchdogRunnable = object : Runnable {
        override fun run() {
            val activeCount = AlarmStore.loadAlarms(this@LocationTrackingService)
                .count { it.isEnabled }
            if (activeCount > 0 && AlarmStore.isGpsLostAlertEnabled(this@LocationTrackingService)) {
                val elapsed = System.currentTimeMillis() - lastLocationAtMs
                if (elapsed >= 180_000L && !gpsLostNotified) {
                    gpsLostNotified = true
                    sendGpsLostAlert()
                }
            }
            watchdogHandler.postDelayed(this, 45_000L)
        }
    }

    private val locationCallback = object : LocationCallback() {
        override fun onLocationResult(result: LocationResult) {
            val loc = result.lastLocation ?: return
            lastLocationAtMs = System.currentTimeMillis()
            if (gpsLostNotified) {
                gpsLostNotified = false
                val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                nm.cancel(GPS_LOST_NOTIFICATION_ID)
            }
            handleLocation(loc)
        }
    }

    override fun onCreate() {
        super.onCreate()
        fusedClient = LocationServices.getFusedLocationProviderClient(this)
        createChannels()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            AlarmStore.clearLastSummary(this)
            GeoChimeWidgetProvider.updateAll(this)
            GeoChimeTileService.requestUpdate(this)
            stopSelf()
            return START_NOT_STICKY
        }

        val activeCount = AlarmStore.loadAlarms(this).count { it.isEnabled }
        if (activeCount == 0) {
            AlarmStore.clearLastSummary(this)
            GeoChimeWidgetProvider.updateAll(this)
            GeoChimeTileService.requestUpdate(this)
            stopSelf()
            return START_NOT_STICKY
        }

        lastLocationAtMs = System.currentTimeMillis()
        watchdogHandler.removeCallbacks(gpsWatchdogRunnable)
        watchdogHandler.postDelayed(gpsWatchdogRunnable, 45_000L)

        startForeground(
            NOTIFICATION_ID,
            buildTrackingNotification("Armed $activeCount GeoChime(s) • Locating..."),
        )
        requestUpdates(currentIntervalMs)
        GeoChimeWidgetProvider.updateAll(this)
        GeoChimeTileService.requestUpdate(this)
        return START_STICKY
    }

    override fun onDestroy() {
        watchdogHandler.removeCallbacks(gpsWatchdogRunnable)
        fusedClient.removeLocationUpdates(locationCallback)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun requestUpdates(intervalMs: Long) {
        val hasFine = ActivityCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED
        val hasCoarse = ActivityCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_COARSE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED

        if (!hasFine && !hasCoarse) {
            stopSelf()
            return
        }

        fusedClient.removeLocationUpdates(locationCallback)
        val priority = if (intervalMs <= 10_000L) {
            Priority.PRIORITY_HIGH_ACCURACY
        } else {
            Priority.PRIORITY_BALANCED_POWER_ACCURACY
        }
        val request = LocationRequest.Builder(priority, intervalMs)
            .setMinUpdateIntervalMillis((intervalMs / 2).coerceAtLeast(3_000L))
            .build()

        fusedClient.requestLocationUpdates(request, locationCallback, Looper.getMainLooper())
        currentIntervalMs = intervalMs
    }

    private fun handleLocation(location: Location) {
        val alarms = AlarmStore.loadAlarms(this).filter { it.isEnabled }
        if (alarms.isEmpty()) {
            AlarmStore.clearLastSummary(this)
            GeoChimeWidgetProvider.updateAll(this)
            GeoChimeTileService.requestUpdate(this)
            stopSelf()
            return
        }

        val nowMs = System.currentTimeMillis()
        val distances = mutableMapOf<String, Double>()
        var nearestAlarm: GeoAlarmData? = null
        var nearestDistance = Double.MAX_VALUE

        for (alarm in alarms) {
            val out = FloatArray(1)
            Location.distanceBetween(
                location.latitude,
                location.longitude,
                alarm.latitude,
                alarm.longitude,
                out,
            )
            val dist = out[0].toDouble()
            distances[alarm.id] = dist

            if (!alarm.isWithinTimeWindow()) {
                wasInside[alarm.id] = dist <= alarm.radiusMeters
                continue
            }

            if (dist < nearestDistance) {
                nearestDistance = dist
                nearestAlarm = alarm
            }

            val inside = dist <= alarm.radiusMeters
            val previouslyInside = wasInside[alarm.id]

            if (dist > alarm.radiusMeters * 1.25) {
                firedThisVisit.remove(alarm.id)
                preAlertSent.remove(alarm.id)
            }

            if (inside) {
                if (!enteredZoneAtMs.containsKey(alarm.id)) {
                    enteredZoneAtMs[alarm.id] = nowMs
                }
            } else {
                enteredZoneAtMs.remove(alarm.id)
            }

            if (alarm.triggerMode == "arrive") {
                val enteredAt = enteredZoneAtMs[alarm.id] ?: nowMs
                val dwellMet = (nowMs - enteredAt) >= (alarm.dwellSeconds * 1000L)
                if (inside && dwellMet && !firedThisVisit.contains(alarm.id)) {
                    firedThisVisit.add(alarm.id)
                    AlarmStore.markFired(this, alarm.id)
                    AlarmService.trigger(this, alarm, dist)
                } else if (
                    !inside &&
                    alarm.preAlertEnabled &&
                    dist <= alarm.radiusMeters * 2.0 &&
                    !preAlertSent.contains(alarm.id)
                ) {
                    preAlertSent.add(alarm.id)
                    sendPreAlert(alarm, dist)
                }
            } else if (alarm.triggerMode == "leave") {
                if (previouslyInside == true && !inside && !firedThisVisit.contains(alarm.id)) {
                    firedThisVisit.add(alarm.id)
                    AlarmStore.markFired(this, alarm.id)
                    AlarmService.trigger(this, alarm, dist)
                }
            }

            wasInside[alarm.id] = inside
        }

        eventSink?.success(
            mapOf(
                "latitude" to location.latitude,
                "longitude" to location.longitude,
                "speedMps" to if (location.hasSpeed()) location.speed.toDouble() else 0.0,
                "distances" to distances,
            ),
        )

        if (nearestAlarm != null && nearestDistance < Double.MAX_VALUE) {
            val formatted = formatDistance(nearestDistance)
            AlarmStore.saveLastSummary(this, nearestAlarm.label, "$formatted away")
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(
                NOTIFICATION_ID,
                buildTrackingNotification("${nearestAlarm.label} • $formatted away"),
            )
        } else {
            AlarmStore.saveLastSummary(this, "Scheduled", "Waiting for time window")
            val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            nm.notify(
                NOTIFICATION_ID,
                buildTrackingNotification("Armed • Waiting for scheduled window"),
            )
        }

        GeoChimeWidgetProvider.updateAll(this)
        GeoChimeTileService.requestUpdate(this)

        val desiredInterval = when {
            nearestDistance > 10_000.0 -> 120_000L
            nearestDistance > 2_000.0 -> 30_000L
            else -> 6_000L
        }
        if (desiredInterval != currentIntervalMs) {
            requestUpdates(desiredInterval)
        }
    }

    private fun sendPreAlert(alarm: GeoAlarmData, distMeters: Double) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val text = buildString {
            append("About ${formatDistance(distMeters)} away")
            if (alarm.note.isNotBlank()) append(" • ${alarm.note}")
        }
        val notification = NotificationCompat.Builder(this, PRE_ALERT_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_map)
            .setContentTitle("Approaching ${alarm.label}")
            .setContentText(text)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .build()
        nm.notify(alarm.id.hashCode(), notification)
    }

    private fun sendGpsLostAlert() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val notification = NotificationCompat.Builder(this, PRE_ALERT_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_dialog_alert)
            .setContentTitle("GPS Signal Lost")
            .setContentText("Tunnel or indoor dead zone? GeoChime will resume once signal returns.")
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .build()
        nm.notify(GPS_LOST_NOTIFICATION_ID, notification)
    }

    private fun buildTrackingNotification(content: String): Notification {
        val openIntent = Intent(this, MainActivity::class.java)
        val pendingIntent = PendingIntent.getActivity(
            this,
            0,
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        return NotificationCompat.Builder(this, TRACKING_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_menu_mylocation)
            .setContentTitle("GeoChime Active")
            .setContentText(content)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(pendingIntent)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    private fun createChannels() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val trackingChannel = NotificationChannel(
            TRACKING_CHANNEL_ID,
            "Active GeoChime Tracking",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Shows live distance to your armed location alarms"
        }
        val preAlertChannel = NotificationChannel(
            PRE_ALERT_CHANNEL_ID,
            "Approaching & GPS Alerts",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Pre-alert heads-up and GPS signal lost warnings"
        }
        nm.createNotificationChannel(trackingChannel)
        nm.createNotificationChannel(preAlertChannel)
    }

    private fun formatDistance(meters: Double): String {
        return if (meters >= 1000) {
            String.format("%.1f km", meters / 1000.0)
        } else {
            "${meters.roundToInt()} m"
        }
    }

    companion object {
        private const val TRACKING_CHANNEL_ID = "geochime_tracking"
        private const val PRE_ALERT_CHANNEL_ID = "geochime_pre_alert"
        private const val NOTIFICATION_ID = 4101
        private const val GPS_LOST_NOTIFICATION_ID = 4199
        private const val ACTION_STOP = "com.geochime.geochime.STOP_TRACKING"

        @Volatile
        var eventSink: EventChannel.EventSink? = null

        fun startOrUpdate(context: Context) {
            val intent = Intent(context, LocationTrackingService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun stop(context: Context) {
            val intent = Intent(context, LocationTrackingService::class.java).apply {
                action = ACTION_STOP
            }
            context.startService(intent)
        }
    }
}
