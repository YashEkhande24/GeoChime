package com.geochime.geochime

import android.bluetooth.BluetoothDevice
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BluetoothReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != BluetoothDevice.ACTION_ACL_CONNECTED) return
        val alarms = AlarmStore.loadAlarms(context)
        val hasBtAutoArm = alarms.any { it.autoArmOnBluetooth }
        if (!hasBtAutoArm) return

        val armedCount = AlarmStore.armBluetoothAlarms(context)
        if (armedCount > 0) {
            LocationTrackingService.startOrUpdate(context)
            GeoChimeWidgetProvider.updateAll(context)
            GeoChimeTileService.requestUpdate(context)
        }
    }
}
