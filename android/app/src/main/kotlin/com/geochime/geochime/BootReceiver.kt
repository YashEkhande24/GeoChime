package com.geochime.geochime

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_BOOT_COMPLETED) return
        val hasEnabled = AlarmStore.loadAlarms(context).any { it.isEnabled }
        if (hasEnabled) {
            LocationTrackingService.startOrUpdate(context)
        }
    }
}
