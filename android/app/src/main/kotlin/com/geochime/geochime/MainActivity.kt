package com.geochime.geochime

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val methodChannelName = "com.geochime.geochime/alarms"
    private val eventChannelName = "com.geochime.geochime/tracking"
    private var pendingDeepLink: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureDeepLink(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureDeepLink(intent)
    }

    private fun captureDeepLink(intent: Intent?) {
        val data = intent?.data ?: return
        if (data.scheme == "geochime" && data.host == "pin") {
            pendingDeepLink = data.toString()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, methodChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "syncAlarms" -> {
                        val rawList = call.argument<List<*>>("alarms").orEmpty()
                        val alarms = rawList.mapNotNull { item ->
                            (item as? Map<*, *>)?.let { GeoAlarmData.fromMap(it) }
                        }
                        AlarmStore.saveAlarms(this, alarms)
                        if (alarms.any { it.isEnabled }) {
                            LocationTrackingService.startOrUpdate(this)
                        } else {
                            LocationTrackingService.stop(this)
                        }
                        GeoChimeWidgetProvider.updateAll(this)
                        GeoChimeTileService.requestUpdate(this)
                        result.success(null)
                    }

                    "isIgnoringBatteryOptimizations" -> {
                        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                        result.success(pm.isIgnoringBatteryOptimizations(packageName))
                    }

                    "requestIgnoreBatteryOptimizations" -> {
                        val intent = Intent(
                            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                            Uri.parse("package:$packageName"),
                        )
                        startActivity(intent)
                        result.success(null)
                    }

                    "getGpsLostAlertEnabled" -> {
                        result.success(AlarmStore.isGpsLostAlertEnabled(this))
                    }

                    "setGpsLostAlertEnabled" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        AlarmStore.setGpsLostAlertEnabled(this, enabled)
                        result.success(null)
                    }

                    "consumePendingDeepLink" -> {
                        val link = pendingDeepLink
                        pendingDeepLink = null
                        result.success(link)
                    }

                    "shareText" -> {
                        val text = call.argument<String>("text") ?: ""
                        val subject = call.argument<String>("subject") ?: "GeoChime Pin"
                        val sendIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_SUBJECT, subject)
                            putExtra(Intent.EXTRA_TEXT, text)
                        }
                        startActivity(Intent.createChooser(sendIntent, "Share GeoChime Pin"))
                        result.success(null)
                    }

                    "testAlarm" -> {
                        val args = call.arguments as? Map<*, *>
                        val alarm = args?.let { GeoAlarmData.fromMap(it) }
                        if (alarm != null) {
                            AlarmService.trigger(this, alarm, distanceMeters = 0.0)
                        }
                        result.success(null)
                    }

                    "getNativeStates" -> {
                        val states = AlarmStore.loadAlarms(this).associate {
                            it.id to mapOf(
                                "isEnabled" to it.isEnabled,
                                "radiusMeters" to it.radiusMeters,
                            )
                        }
                        result.success(states)
                    }

                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, eventChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    LocationTrackingService.eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    LocationTrackingService.eventSink = null
                }
            })
    }
}
