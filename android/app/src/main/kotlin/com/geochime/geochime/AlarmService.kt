package com.geochime.geochime

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat

class AlarmService : Service() {

    private var mediaPlayer: MediaPlayer? = null
    private var vibrator: Vibrator? = null
    private val handler = Handler(Looper.getMainLooper())
    private var currentAlarmId: String? = null
    private var currentVolume = 0.15f
    private var fadeRunnable: Runnable? = null

    override fun onCreate() {
        super.onCreate()
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_DISMISS -> {
                val hasMoreActive = currentAlarmId?.let {
                    AlarmStore.markFired(this, it)
                } ?: AlarmStore.loadAlarms(this).any { it.isEnabled }
                if (hasMoreActive) {
                    LocationTrackingService.startOrUpdate(this)
                } else {
                    LocationTrackingService.stop(this)
                }
                GeoChimeWidgetProvider.updateAll(this)
                GeoChimeTileService.requestUpdate(this)
                stopAlarmAndSelf()
                return START_NOT_STICKY
            }

            ACTION_SNOOZE_CLOSER -> {
                currentAlarmId?.let { id ->
                    AlarmStore.snoozeCloser(this, id)
                    LocationTrackingService.startOrUpdate(this)
                }
                GeoChimeWidgetProvider.updateAll(this)
                GeoChimeTileService.requestUpdate(this)
                stopAlarmAndSelf()
                return START_NOT_STICKY
            }
        }

        val alarmId = intent?.getStringExtra(EXTRA_ALARM_ID) ?: return START_NOT_STICKY
        val label = intent.getStringExtra(EXTRA_LABEL) ?: "Pinned Location"
        val note = intent.getStringExtra(EXTRA_NOTE) ?: ""
        val triggerMode = intent.getStringExtra(EXTRA_TRIGGER_MODE) ?: "arrive"
        val soundType = intent.getStringExtra(EXTRA_SOUND_TYPE) ?: "alarm"
        val dismissChallenge = intent.getStringExtra(EXTRA_DISMISS_CHALLENGE) ?: "none"
        val distanceMeters = intent.getDoubleExtra(EXTRA_DISTANCE_METERS, 0.0)
        val headphoneFirst = intent.getBooleanExtra(EXTRA_HEADPHONE_FIRST, true)
        val overrideSilent = intent.getBooleanExtra(EXTRA_OVERRIDE_SILENT, true)

        currentAlarmId = alarmId

        val fullScreenIntent = Intent(this, AlarmActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            putExtra(EXTRA_ALARM_ID, alarmId)
            putExtra(EXTRA_LABEL, label)
            putExtra(EXTRA_NOTE, note)
            putExtra(EXTRA_TRIGGER_MODE, triggerMode)
            putExtra(EXTRA_DISMISS_CHALLENGE, dismissChallenge)
            putExtra(EXTRA_DISTANCE_METERS, distanceMeters)
        }
        val fullScreenPending = PendingIntent.getActivity(
            this,
            alarmId.hashCode(),
            fullScreenIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val subtitle = buildString {
            append(if (triggerMode == "leave") "You left $label" else "Arriving at $label")
            if (note.isNotBlank()) append(" • $note")
        }

        val builder = NotificationCompat.Builder(this, ALARM_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle("GeoChime")
            .setContentText(subtitle)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setFullScreenIntent(fullScreenPending, true)
            .setOngoing(true)

        if (dismissChallenge == "none") {
            val dismissIntent = PendingIntent.getService(
                this,
                101,
                Intent(this, AlarmService::class.java).apply { action = ACTION_DISMISS },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            builder.addAction(0, "Dismiss", dismissIntent)
        }

        startForeground(NOTIFICATION_ID, builder.build())
        startActivity(fullScreenIntent)
        startAudioAndVibration(soundType, headphoneFirst, overrideSilent)

        return START_NOT_STICKY
    }

    private fun startAudioAndVibration(
        soundType: String,
        headphoneFirst: Boolean,
        overrideSilent: Boolean,
    ) {
        stopAudioAndVibration()

        if (soundType != "vibrateOnly") {
            val hasHeadphones = areHeadphonesConnected()
            val useHeadphoneStage = headphoneFirst && hasHeadphones

            startMediaPlayer(
                soundType = soundType,
                useAlarmStream = overrideSilent && !useHeadphoneStage,
                initialVolume = if (useHeadphoneStage) 0.5f else 0.15f,
            )

            if (useHeadphoneStage) {
                handler.postDelayed({
                    if (mediaPlayer != null && overrideSilent) {
                        startMediaPlayer(
                            soundType = soundType,
                            useAlarmStream = true,
                            initialVolume = 0.25f,
                        )
                    }
                }, 12_000L)
            }
        }

        startVibration()
    }

    private fun startMediaPlayer(
        soundType: String,
        useAlarmStream: Boolean,
        initialVolume: Float,
    ) {
        mediaPlayer?.release()
        val ringtoneType = when (soundType) {
            "ringtone" -> RingtoneManager.TYPE_RINGTONE
            "notification" -> RingtoneManager.TYPE_NOTIFICATION
            else -> RingtoneManager.TYPE_ALARM
        }
        val uri = RingtoneManager.getDefaultUri(ringtoneType)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)

        val usage = if (useAlarmStream) {
            AudioAttributes.USAGE_ALARM
        } else {
            AudioAttributes.USAGE_MEDIA
        }

        val player = MediaPlayer().apply {
            setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(usage)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            setDataSource(this@AlarmService, uri)
            isLooping = true
            prepare()
            setVolume(initialVolume, initialVolume)
            start()
        }
        mediaPlayer = player
        currentVolume = initialVolume

        fadeRunnable?.let { handler.removeCallbacks(it) }
        val fadeTask = object : Runnable {
            override fun run() {
                if (currentVolume < 1.0f && mediaPlayer != null) {
                    currentVolume = (currentVolume + 0.08f).coerceAtMost(1.0f)
                    mediaPlayer?.setVolume(currentVolume, currentVolume)
                    handler.postDelayed(this, 1_000L)
                }
            }
        }
        fadeRunnable = fadeTask
        handler.postDelayed(fadeTask, 1_000L)
    }

    private fun startVibration() {
        val vib = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager
            vm.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        vibrator = vib
        val pattern = longArrayOf(0, 500, 350, 500, 800)
        vib.vibrate(VibrationEffect.createWaveform(pattern, 0))
    }

    private fun areHeadphonesConnected(): Boolean {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val devices = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        return devices.any {
            it.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                it.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                it.type == AudioDeviceInfo.TYPE_USB_HEADSET
        }
    }

    private fun stopAudioAndVibration() {
        fadeRunnable?.let { handler.removeCallbacks(it) }
        handler.removeCallbacksAndMessages(null)
        mediaPlayer?.run {
            if (isPlaying) stop()
            release()
        }
        mediaPlayer = null
        vibrator?.cancel()
        vibrator = null
    }

    private fun stopAlarmAndSelf() {
        stopAudioAndVibration()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        stopAudioAndVibration()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun createChannel() {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channel = NotificationChannel(
            ALARM_CHANNEL_ID,
            "GeoChime Alarms",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Full-screen arrival and departure alarms"
            setSound(null, null)
            enableVibration(false)
        }
        nm.createNotificationChannel(channel)
    }

    companion object {
        private const val ALARM_CHANNEL_ID = "geochime_alarms"
        private const val NOTIFICATION_ID = 4201

        const val ACTION_DISMISS = "com.geochime.geochime.DISMISS_ALARM"
        const val ACTION_SNOOZE_CLOSER = "com.geochime.geochime.SNOOZE_CLOSER"

        const val EXTRA_ALARM_ID = "alarm_id"
        const val EXTRA_LABEL = "label"
        const val EXTRA_NOTE = "note"
        const val EXTRA_TRIGGER_MODE = "trigger_mode"
        const val EXTRA_SOUND_TYPE = "sound_type"
        const val EXTRA_DISMISS_CHALLENGE = "dismiss_challenge"
        const val EXTRA_DISTANCE_METERS = "distance_meters"
        const val EXTRA_HEADPHONE_FIRST = "headphone_first"
        const val EXTRA_OVERRIDE_SILENT = "override_silent"

        fun trigger(context: Context, alarm: GeoAlarmData, distanceMeters: Double) {
            val intent = Intent(context, AlarmService::class.java).apply {
                putExtra(EXTRA_ALARM_ID, alarm.id)
                putExtra(EXTRA_LABEL, alarm.label)
                putExtra(EXTRA_NOTE, alarm.note)
                putExtra(EXTRA_TRIGGER_MODE, alarm.triggerMode)
                putExtra(EXTRA_SOUND_TYPE, alarm.soundType)
                putExtra(EXTRA_DISMISS_CHALLENGE, alarm.dismissChallenge)
                putExtra(EXTRA_DISTANCE_METERS, distanceMeters)
                putExtra(EXTRA_HEADPHONE_FIRST, alarm.headphoneFirst)
                putExtra(EXTRA_OVERRIDE_SILENT, alarm.overrideSilent)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }
    }
}
