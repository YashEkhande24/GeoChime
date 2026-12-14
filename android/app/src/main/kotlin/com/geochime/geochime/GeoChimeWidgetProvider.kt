package com.geochime.geochime

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

class GeoChimeWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, buildRemoteViews(context))
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_WIDGET_TOGGLE) {
            val nowActive = AlarmStore.toggleQuickArm(context)
            if (nowActive) {
                LocationTrackingService.startOrUpdate(context)
            } else {
                LocationTrackingService.stop(context)
            }
            GeoChimeTileService.requestUpdate(context)
            updateAll(context)
        }
    }

    companion object {
        private const val ACTION_WIDGET_TOGGLE = "com.geochime.geochime.WIDGET_TOGGLE"

        fun updateAll(context: Context) {
            val mgr = AppWidgetManager.getInstance(context)
            val ids = mgr.getAppWidgetIds(
                ComponentName(context, GeoChimeWidgetProvider::class.java),
            )
            if (ids.isEmpty()) return
            val views = buildRemoteViews(context)
            for (id in ids) {
                mgr.updateAppWidget(id, views)
            }
        }

        private fun buildRemoteViews(context: Context): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.geochime_widget)
            val alarms = AlarmStore.loadAlarms(context)
            val active = alarms.filter { it.isEnabled }
            val summary = AlarmStore.loadLastSummary(context)

            if (active.isNotEmpty()) {
                views.setTextViewText(
                    R.id.widget_title,
                    summary?.first ?: active.first().label,
                )
                views.setTextViewText(
                    R.id.widget_subtitle,
                    summary?.second ?: "${active.size} GeoChime(s) armed",
                )
                views.setTextViewText(R.id.widget_toggle_btn, "Pause")
            } else {
                views.setTextViewText(
                    R.id.widget_title,
                    if (alarms.isEmpty()) "No alarms saved" else "GeoChime Idle",
                )
                views.setTextViewText(
                    R.id.widget_subtitle,
                    if (alarms.isEmpty()) "Tap to drop a pin" else "Tap Arm to resume",
                )
                views.setTextViewText(R.id.widget_toggle_btn, "Arm")
            }

            val openIntent = Intent(context, MainActivity::class.java)
            val openPending = PendingIntent.getActivity(
                context,
                0,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_root, openPending)

            val toggleIntent = Intent(context, GeoChimeWidgetProvider::class.java).apply {
                action = ACTION_WIDGET_TOGGLE
            }
            val togglePending = PendingIntent.getBroadcast(
                context,
                1,
                toggleIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_toggle_btn, togglePending)

            return views
        }
    }
}
