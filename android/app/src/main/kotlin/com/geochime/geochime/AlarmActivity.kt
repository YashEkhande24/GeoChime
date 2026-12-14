package com.geochime.geochime

import android.animation.ValueAnimator
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.animation.LinearInterpolator
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.SeekBar
import android.widget.TextClock
import android.widget.TextView
import kotlin.math.min
import kotlin.math.sqrt
import kotlin.random.Random

class AlarmActivity : Activity(), SensorEventListener {

    private var radarView: PulsingRadarView? = null
    private var sensorManager: SensorManager? = null
    private var shakeCount = 0
    private var lastShakeAtMs = 0L
    private var shakeStatusText: TextView? = null
    private var shakeProgressBar: ProgressBar? = null
    private var challengeMode: String = "none"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
            )
        }

        val label = intent.getStringExtra(AlarmService.EXTRA_LABEL) ?: "Pinned Location"
        val note = intent.getStringExtra(AlarmService.EXTRA_NOTE) ?: ""
        val mode = intent.getStringExtra(AlarmService.EXTRA_TRIGGER_MODE) ?: "arrive"
        challengeMode = intent.getStringExtra(AlarmService.EXTRA_DISMISS_CHALLENGE) ?: "none"
        val subtitleText = if (mode == "leave") "Departed zone" else "Arriving at destination"

        val container = FrameLayout(this).apply {
            setBackgroundColor(Color.parseColor("#071013"))
        }

        val radar = PulsingRadarView(this)
        radarView = radar
        container.addView(
            radar,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )

        val content = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(64, 110, 64, 88)
        }

        val badge = TextView(this).apply {
            text = "GEOCHIME"
            textSize = 12f
            letterSpacing = 0.24f
            setTextColor(Color.parseColor("#4DB6AC"))
            typeface = Typeface.DEFAULT_BOLD
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#1A4DB6AC"))
                setStroke(2, Color.parseColor("#554DB6AC"))
                cornerRadius = 40f
            }
            setPadding(32, 12, 32, 12)
        }

        val clock = TextClock(this).apply {
            textSize = 46f
            setTextColor(Color.WHITE)
            typeface = Typeface.create("sans-serif-light", Typeface.NORMAL)
            gravity = Gravity.CENTER
            setPadding(0, 28, 0, 4)
        }

        val title = TextView(this).apply {
            text = label
            textSize = 28f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            setPadding(0, 24, 0, 8)
        }

        val subtitle = TextView(this).apply {
            text = subtitleText
            textSize = 16f
            setTextColor(Color.parseColor("#B2DFDB"))
            gravity = Gravity.CENTER
        }

        content.addView(badge)
        content.addView(clock)
        content.addView(title)
        content.addView(subtitle)

        if (note.isNotBlank()) {
            val noteCard = TextView(this).apply {
                text = note
                textSize = 15f
                setTextColor(Color.parseColor("#E0F2F1"))
                gravity = Gravity.CENTER
                background = GradientDrawable().apply {
                    setColor(Color.parseColor("#1FFFFFFF"))
                    setStroke(2, Color.parseColor("#33FFFFFF"))
                    cornerRadius = 32f
                }
                setPadding(40, 22, 40, 22)
            }
            val noteLp = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ).apply {
                topMargin = 24
            }
            content.addView(noteCard, noteLp)
        }

        content.addView(
            View(this),
            LinearLayout.LayoutParams(0, 0, 1f),
        )

        val snoozeButton = Button(this).apply {
            text = "Snooze Closer (Half Radius)"
            isAllCaps = false
            setTextColor(Color.parseColor("#071013"))
            textSize = 15f
            typeface = Typeface.DEFAULT_BOLD
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#80CBC4"))
                cornerRadius = 56f
            }
            setPadding(56, 28, 56, 28)
            setOnClickListener {
                startService(
                    Intent(this@AlarmActivity, AlarmService::class.java).apply {
                        action = AlarmService.ACTION_SNOOZE_CLOSER
                    },
                )
                finish()
            }
        }
        content.addView(snoozeButton)

        when (challengeMode) {
            "math" -> content.addView(buildMathChallengeCard())
            "shake" -> content.addView(buildShakeChallengeCard())
            else -> content.addView(buildSlideToDismiss())
        }

        container.addView(
            content,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )
        setContentView(container)

        if (challengeMode == "shake") {
            sensorManager = getSystemService(Context.SENSOR_SERVICE) as SensorManager
            val accel = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
            if (accel != null) {
                sensorManager?.registerListener(this, accel, SensorManager.SENSOR_DELAY_UI)
            }
        }
    }

    private fun dismissAlarm() {
        startService(
            Intent(this@AlarmActivity, AlarmService::class.java).apply {
                action = AlarmService.ACTION_DISMISS
            },
        )
        finish()
    }

    private fun buildMathChallengeCard(): LinearLayout {
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#1DFFFFFF"))
                setStroke(2, Color.parseColor("#4480CBC4"))
                cornerRadius = 36f
            }
            setPadding(36, 28, 36, 28)
        }
        val lp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply {
            topMargin = 32
        }
        card.layoutParams = lp

        val header = TextView(this).apply {
            text = "SOLVE TO DISMISS"
            textSize = 11f
            letterSpacing = 0.16f
            setTextColor(Color.parseColor("#80CBC4"))
            typeface = Typeface.DEFAULT_BOLD
        }
        val equationText = TextView(this).apply {
            textSize = 28f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            setPadding(0, 12, 0, 20)
        }
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }

        fun loadProblem() {
            row.removeAllViews()
            val a = Random.nextInt(14, 49)
            val b = Random.nextInt(7, 29)
            val answer = a + b
            equationText.text = "$a + $b = ?"

            val options = mutableSetOf(answer)
            while (options.size < 4) {
                val delta = listOf(-10, -4, -2, -1, 1, 2, 3, 5, 10).random()
                val candidate = answer + delta
                if (candidate > 0) options.add(candidate)
            }

            options.shuffled().forEach { opt ->
                val btn = Button(this).apply {
                    text = opt.toString()
                    setTextColor(Color.WHITE)
                    textSize = 18f
                    typeface = Typeface.DEFAULT_BOLD
                    background = GradientDrawable().apply {
                        setColor(Color.parseColor("#2A4DB6AC"))
                        setStroke(2, Color.parseColor("#6680CBC4"))
                        cornerRadius = 24f
                    }
                    setOnClickListener {
                        if (opt == answer) {
                            dismissAlarm()
                        } else {
                            header.text = "TRY AGAIN"
                            loadProblem()
                        }
                    }
                }
                val btnLp = LinearLayout.LayoutParams(0, 120, 1f).apply {
                    setMargins(8, 0, 8, 0)
                }
                row.addView(btn, btnLp)
            }
        }

        loadProblem()
        card.addView(header)
        card.addView(equationText)
        card.addView(row)
        return card
    }

    private fun buildShakeChallengeCard(): LinearLayout {
        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#1DFFFFFF"))
                setStroke(2, Color.parseColor("#4480CBC4"))
                cornerRadius = 36f
            }
            setPadding(40, 32, 40, 32)
        }
        card.layoutParams = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply {
            topMargin = 32
        }

        val status = TextView(this).apply {
            text = "Shake phone to dismiss (0 / $TARGET_SHAKES)"
            textSize = 17f
            setTextColor(Color.WHITE)
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
        }
        shakeStatusText = status

        val progress = ProgressBar(
            this,
            null,
            android.R.attr.progressBarStyleHorizontal,
        ).apply {
            max = TARGET_SHAKES
            this.progress = 0
        }
        shakeProgressBar = progress
        val progLp = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            24,
        ).apply {
            topMargin = 20
        }

        card.addView(status)
        card.addView(progress, progLp)
        return card
    }

    private fun buildSlideToDismiss(): FrameLayout {
        val slideTrackContainer = FrameLayout(this).apply {
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#22FFFFFF"))
                setStroke(2, Color.parseColor("#4480CBC4"))
                cornerRadius = 72f
            }
            setPadding(12, 12, 12, 12)
        }

        val slideHint = TextView(this).apply {
            text = "Slide right to dismiss  →"
            textSize = 14f
            setTextColor(Color.parseColor("#B3FFFFFF"))
            gravity = Gravity.CENTER
        }
        slideTrackContainer.addView(
            slideHint,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )

        val thumbDrawable = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.parseColor("#26A69A"))
            setSize(112, 112)
        }

        val dismissSlider = SeekBar(this).apply {
            max = 100
            progress = 0
            thumb = thumbDrawable
            progressDrawable = GradientDrawable().apply {
                setColor(Color.TRANSPARENT)
            }
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(sb: SeekBar?, progress: Int, fromUser: Boolean) {
                    slideHint.alpha = (1f - (progress / 70f)).coerceIn(0f, 1f)
                    if (fromUser && progress >= 85) {
                        dismissAlarm()
                    }
                }

                override fun onStartTrackingTouch(sb: SeekBar?) = Unit
                override fun onStopTrackingTouch(sb: SeekBar?) {
                    if ((sb?.progress ?: 0) < 85) {
                        sb?.progress = 0
                        slideHint.alpha = 1f
                    }
                }
            })
        }
        slideTrackContainer.addView(
            dismissSlider,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                128,
            ),
        )

        slideTrackContainer.layoutParams = LinearLayout.LayoutParams(
            LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply {
            topMargin = 36
        }
        return slideTrackContainer
    }

    override fun onSensorChanged(event: SensorEvent?) {
        if (challengeMode != "shake" || event == null) return
        val x = event.values[0]
        val y = event.values[1]
        val z = event.values[2]
        val magnitude = sqrt(x * x + y * y + z * z)
        if (magnitude > 17.5f) {
            val now = System.currentTimeMillis()
            if (now - lastShakeAtMs > 280L) {
                lastShakeAtMs = now
                shakeCount++
                shakeProgressBar?.progress = shakeCount
                shakeStatusText?.text = "Shake phone to dismiss ($shakeCount / $TARGET_SHAKES)"
                if (shakeCount >= TARGET_SHAKES) {
                    sensorManager?.unregisterListener(this)
                    dismissAlarm()
                }
            }
        }
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit

    override fun onDestroy() {
        sensorManager?.unregisterListener(this)
        radarView?.stop()
        super.onDestroy()
    }

    companion object {
        private const val TARGET_SHAKES = 6
    }
}

private class PulsingRadarView(context: Context) : View(context) {
    private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = 3f
    }
    private val dotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.FILL
        color = Color.parseColor("#3326A69A")
    }
    private var phase = 0f
    private val animator = ValueAnimator.ofFloat(0f, 1f).apply {
        duration = 3200L
        repeatCount = ValueAnimator.INFINITE
        interpolator = LinearInterpolator()
        addUpdateListener {
            phase = it.animatedValue as Float
            invalidate()
        }
    }

    init {
        animator.start()
    }

    fun stop() {
        animator.cancel()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val cx = width / 2f
        val cy = height * 0.34f
        val maxRadius = min(width, height) * 0.62f

        canvas.drawCircle(cx, cy, 44f, dotPaint)

        for (i in 0 until 3) {
            val t = (phase + i / 3f) % 1f
            val r = 48f + t * maxRadius
            val alpha = ((1f - t) * 110).toInt().coerceIn(0, 255)
            ringPaint.color = Color.argb(alpha, 77, 182, 172)
            canvas.drawCircle(cx, cy, r, ringPaint)
        }
    }
}
