package com.geochime.geochime

import android.content.ComponentName
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import android.content.Context

class GeoChimeTileService : TileService() {

    override fun onStartListening() {
        super.onStartListening()
        refreshTile()
    }

    override fun onClick() {
        super.onClick()
        val nowActive = AlarmStore.toggleQuickArm(this)
        if (nowActive) {
            LocationTrackingService.startOrUpdate(this)
        } else {
            LocationTrackingService.stop(this)
        }
        GeoChimeWidgetProvider.updateAll(this)
        refreshTile()
    }

    private fun refreshTile() {
        val tile = qsTile ?: return
        val alarms = AlarmStore.loadAlarms(this)
        val active = alarms.filter { it.isEnabled }
        val summary = AlarmStore.loadLastSummary(this)

        if (active.isNotEmpty()) {
            tile.state = Tile.STATE_ACTIVE
            tile.label = summary?.first ?: active.first().label
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                tile.subtitle = summary?.second ?: "${active.size} armed"
            }
        } else {
            tile.state = Tile.STATE_INACTIVE
            tile.label = "GeoChime"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                tile.subtitle = if (alarms.isEmpty()) "No alarms" else "Tap to arm"
            }
        }
        tile.updateTile()
    }

    companion object {
        fun requestUpdate(context: Context) {
            requestListeningState(
                context,
                ComponentName(context, GeoChimeTileService::class.java),
            )
        }
    }
}
