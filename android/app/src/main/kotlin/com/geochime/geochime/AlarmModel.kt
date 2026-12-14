package com.geochime.geochime

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

data class GeoAlarmData(
    val id: String,
    val label: String,
    val note: String = "",
    val latitude: Double,
    val longitude: Double,
    val radiusMeters: Double,
    val triggerMode: String,
    val soundType: String = "alarm",
    val dismissChallenge: String = "none",
    val isEnabled: Boolean,
    val preAlertEnabled: Boolean,
    val headphoneFirst: Boolean,
    val overrideSilent: Boolean,
    val repeatDaily: Boolean = false,
    val autoArmOnBluetooth: Boolean = false,
    val dwellSeconds: Int = 0,
    val nextAlarmId: String = "",
    val activeStartMinutes: Int = -1,
    val activeEndMinutes: Int = -1,
) {
    fun isWithinTimeWindow(): Boolean {
        if (activeStartMinutes < 0 || activeEndMinutes < 0) return true
        val cal = Calendar.getInstance()
        val nowMinutes = cal.get(Calendar.HOUR_OF_DAY) * 60 + cal.get(Calendar.MINUTE)
        return if (activeStartMinutes <= activeEndMinutes) {
            nowMinutes in activeStartMinutes..activeEndMinutes
        } else {
            nowMinutes >= activeStartMinutes || nowMinutes <= activeEndMinutes
        }
    }

    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("label", label)
        put("note", note)
        put("latitude", latitude)
        put("longitude", longitude)
        put("radiusMeters", radiusMeters)
        put("triggerMode", triggerMode)
        put("soundType", soundType)
        put("dismissChallenge", dismissChallenge)
        put("isEnabled", isEnabled)
        put("preAlertEnabled", preAlertEnabled)
        put("headphoneFirst", headphoneFirst)
        put("overrideSilent", overrideSilent)
        put("repeatDaily", repeatDaily)
        put("autoArmOnBluetooth", autoArmOnBluetooth)
        put("dwellSeconds", dwellSeconds)
        put("nextAlarmId", nextAlarmId)
        put("activeStartMinutes", activeStartMinutes)
        put("activeEndMinutes", activeEndMinutes)
    }

    companion object {
        fun fromMap(map: Map<*, *>): GeoAlarmData? {
            val id = map["id"] as? String ?: return null
            val label = map["label"] as? String ?: "Pinned Location"
            val note = map["note"] as? String ?: ""
            val lat = (map["latitude"] as? Number)?.toDouble() ?: return null
            val lon = (map["longitude"] as? Number)?.toDouble() ?: return null
            val radius = (map["radiusMeters"] as? Number)?.toDouble() ?: 500.0
            val mode = map["triggerMode"] as? String ?: "arrive"
            val sound = map["soundType"] as? String ?: "alarm"
            val challenge = map["dismissChallenge"] as? String ?: "none"
            val enabled = map["isEnabled"] as? Boolean ?: true
            val preAlert = map["preAlertEnabled"] as? Boolean ?: true
            val headphone = map["headphoneFirst"] as? Boolean ?: true
            val overrideSilent = map["overrideSilent"] as? Boolean ?: true
            val repeatDaily = map["repeatDaily"] as? Boolean ?: false
            val autoBt = map["autoArmOnBluetooth"] as? Boolean ?: false
            val dwellSeconds = (map["dwellSeconds"] as? Number)?.toInt() ?: 0
            val nextId = map["nextAlarmId"] as? String ?: ""
            val startMin = (map["activeStartMinutes"] as? Number)?.toInt() ?: -1
            val endMin = (map["activeEndMinutes"] as? Number)?.toInt() ?: -1
            return GeoAlarmData(
                id = id,
                label = label,
                note = note,
                latitude = lat,
                longitude = lon,
                radiusMeters = radius,
                triggerMode = mode,
                soundType = sound,
                dismissChallenge = challenge,
                isEnabled = enabled,
                preAlertEnabled = preAlert,
                headphoneFirst = headphone,
                overrideSilent = overrideSilent,
                repeatDaily = repeatDaily,
                autoArmOnBluetooth = autoBt,
                dwellSeconds = dwellSeconds,
                nextAlarmId = nextId,
                activeStartMinutes = startMin,
                activeEndMinutes = endMin,
            )
        }

        fun fromJson(obj: JSONObject): GeoAlarmData = GeoAlarmData(
            id = obj.getString("id"),
            label = obj.optString("label", "Pinned Location"),
            note = obj.optString("note", ""),
            latitude = obj.getDouble("latitude"),
            longitude = obj.getDouble("longitude"),
            radiusMeters = obj.optDouble("radiusMeters", 500.0),
            triggerMode = obj.optString("triggerMode", "arrive"),
            soundType = obj.optString("soundType", "alarm"),
            dismissChallenge = obj.optString("dismissChallenge", "none"),
            isEnabled = obj.optBoolean("isEnabled", true),
            preAlertEnabled = obj.optBoolean("preAlertEnabled", true),
            headphoneFirst = obj.optBoolean("headphoneFirst", true),
            overrideSilent = obj.optBoolean("overrideSilent", true),
            repeatDaily = obj.optBoolean("repeatDaily", false),
            autoArmOnBluetooth = obj.optBoolean("autoArmOnBluetooth", false),
            dwellSeconds = obj.optInt("dwellSeconds", 0),
            nextAlarmId = obj.optString("nextAlarmId", ""),
            activeStartMinutes = obj.optInt("activeStartMinutes", -1),
            activeEndMinutes = obj.optInt("activeEndMinutes", -1),
        )
    }
}

object AlarmStore {
    private const val PREFS_NAME = "geochime_native_alarms"
    private const val KEY_ALARMS = "alarms_json"
    private const val KEY_GPS_LOST_ALERT = "gps_lost_alert_enabled"
    private const val KEY_SUMMARY_LABEL = "summary_label"
    private const val KEY_SUMMARY_DIST = "summary_dist"

    fun saveAlarms(context: Context, alarms: List<GeoAlarmData>) {
        val arr = JSONArray()
        alarms.forEach { arr.put(it.toJson()) }
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_ALARMS, arr.toString())
            .apply()
    }

    fun loadAlarms(context: Context): List<GeoAlarmData> {
        val raw = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_ALARMS, null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            List(arr.length()) { i -> GeoAlarmData.fromJson(arr.getJSONObject(i)) }
        } catch (_: Exception) {
            emptyList()
        }
    }

    /**
     * Marks an alarm as fired. If it has a chained nextAlarmId, arms that next stop.
     * Returns true if at least one alarm remains enabled after this transition.
     */
    fun markFired(context: Context, id: String): Boolean {
        val all = loadAlarms(context)
        val firedAlarm = all.firstOrNull { it.id == id }
        val nextId = firedAlarm?.nextAlarmId.orEmpty()

        val updated = all.map { alarm ->
            when {
                alarm.id == id && !alarm.repeatDaily -> alarm.copy(isEnabled = false)
                nextId.isNotEmpty() && alarm.id == nextId -> alarm.copy(isEnabled = true)
                else -> alarm
            }
        }
        saveAlarms(context, updated)
        return updated.any { it.isEnabled }
    }

    fun snoozeCloser(context: Context, id: String): GeoAlarmData? {
        var target: GeoAlarmData? = null
        val updated = loadAlarms(context).map {
            if (it.id == id) {
                val smaller = (it.radiusMeters * 0.5).coerceAtLeast(150.0)
                val next = it.copy(radiusMeters = smaller, isEnabled = true)
                target = next
                next
            } else {
                it
            }
        }
        saveAlarms(context, updated)
        return target
    }

    fun armBluetoothAlarms(context: Context): Int {
        val all = loadAlarms(context)
        var armedCount = 0
        val updated = all.map {
            if (it.autoArmOnBluetooth) {
                armedCount++
                it.copy(isEnabled = true)
            } else {
                if (it.isEnabled) armedCount++
                it
            }
        }
        saveAlarms(context, updated)
        return armedCount
    }

    /**
     * Toggles all alarms off if any are active, or arms the first alarm if none are active.
     * Returns true if tracking should be active after toggling.
     */
    fun toggleQuickArm(context: Context): Boolean {
        val all = loadAlarms(context)
        if (all.isEmpty()) return false
        val anyActive = all.any { it.isEnabled }
        val updated = if (anyActive) {
            all.map { it.copy(isEnabled = false) }
        } else {
            all.mapIndexed { index, alarm ->
                if (index == 0) alarm.copy(isEnabled = true) else alarm
            }
        }
        saveAlarms(context, updated)
        return !anyActive
    }

    fun setGpsLostAlertEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_GPS_LOST_ALERT, enabled)
            .apply()
    }

    fun isGpsLostAlertEnabled(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_GPS_LOST_ALERT, true)
    }

    fun saveLastSummary(context: Context, label: String, distanceText: String) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_SUMMARY_LABEL, label)
            .putString(KEY_SUMMARY_DIST, distanceText)
            .apply()
    }

    fun clearLastSummary(context: Context) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .remove(KEY_SUMMARY_LABEL)
            .remove(KEY_SUMMARY_DIST)
            .apply()
    }

    fun loadLastSummary(context: Context): Pair<String, String>? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val label = prefs.getString(KEY_SUMMARY_LABEL, null) ?: return null
        val dist = prefs.getString(KEY_SUMMARY_DIST, null) ?: return null
        return label to dist
    }
}
