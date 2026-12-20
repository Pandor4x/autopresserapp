package com.pandorax.pandorax_auto_touch

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.ContentValues
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.RectF
import android.graphics.SweepGradient
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.util.DisplayMetrics
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import org.json.JSONArray
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

class TouchAutomationAccessibilityService : AccessibilityService() {
    companion object {
        private const val TAG = "PandoraXAutomation"
        private const val SESSION_LIMIT_MS = 15 * 60 * 1000L
        private const val TAP_GROUP_DELAY_MS = 350L
        private const val GAMING_OPTIONS_LONG_PRESS_MS = 600L
        const val PREFERENCES_NAME = "pandorax_automation"
        const val CAPTURED_POINTS_KEY_PREFIX = "captured_tap_points_"

        @Volatile
        var instance: TouchAutomationAccessibilityService? = null
            private set
    }

    private val handler = Handler(Looper.getMainLooper())
    private var windowManager: WindowManager? = null
    private var overlay: LinearLayout? = null
    private var optionsPanel: LinearLayout? = null
    private var setupOverlay: View? = null
    private var statusView: TextView? = null
    private var activeProfileName = "Auto Touch"
    private var homePackage = ""
    private var targetPackage = ""
    private var profileId = 0L
    private var mode = ""
    private var foregroundPackageName = ""
    private var setupPackageName = ""
    private var tapPoints: List<Map<String, Any?>> = emptyList()
    private var gestures: List<Map<String, Any?>> = emptyList()
    private var showFloatingShortcuts = true
    private var selectedGestureIndex = 0
    private var pointIndex = 0
    private var remainingForPoint: Int? = null
    private var tapSequenceGeneration = 0L
    private var pendingBubbleTaps = 0
    private var tapInProgress = false
    private var tapLoopActive = false
    private var sequenceStarted = false
    private var delayedTap: Runnable? = null
    private var gestureInProgress = false
    private var isRunning = false
    private var isPaused = false
    private var foregroundAppAvailable = false
    private var setupOnly = false
    private var setupStarted = false
    private val pointsCapturedThisSetup = mutableListOf<Map<String, Double>>()

    val automationRunning: Boolean
        get() = isRunning

    private val sessionTimeout = Runnable {
        stopAutomation("Session time limit reached")
    }

    private val resolveBubbleTaps = Runnable {
        val taps = pendingBubbleTaps
        pendingBubbleTaps = 0
        if (mode == "gaming") {
            handleGamingBallTap(taps)
        } else {
            handleSocialBallTap(taps)
        }
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
        val homeIntent = android.content.Intent(android.content.Intent.ACTION_MAIN)
            .addCategory(android.content.Intent.CATEGORY_HOME)
        homePackage = packageManager.resolveActivity(homeIntent, 0)
            ?.activityInfo?.packageName.orEmpty()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (!isRunning) return
        val packageName = event?.packageName?.toString() ?: return
        if (mode == "gaming" &&
            event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
        ) {
            return
        }
        if (mode == "gaming" && packageName == applicationContext.packageName) {
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
            !Settings.canDrawOverlays(this)
        ) {
            if (mode != "gaming") {
                stopAutomation("Overlay permission was revoked")
                return
            }
        }
        if (mode == "gaming") {
            if (setupOverlay != null && packageName != setupPackageName) {
                finishPointSetup(false)
            }
            foregroundPackageName = packageName
            val isAppAvailable = packageName != applicationContext.packageName &&
                !isSystemOrHomePackage(packageName)
            if (isAppAvailable) {
                val wasUnavailable = !foregroundAppAvailable
                setGamingAppAvailable(true)
                if (wasUnavailable) {
                    overlay?.visibility = View.VISIBLE
                    optionsPanel?.visibility = View.GONE
                    refreshOptions(activeProfileName)
                    android.util.Log.i(TAG, "Gaming controller is available over a user app")
                }
                if (setupOnly && !setupStarted && packageName == targetPackage) {
                    setupStarted = true
                    beginPointSetup()
                } else {
                    when {
                        sequenceStarted && !isPaused -> {
                            updateGamingStatus("Running")
                            if (wasUnavailable && tapLoopActive) runNextTap()
                        }
                        sequenceStarted -> updateGamingStatus("Paused")
                        else -> updateGamingStatus("Ready")
                    }
                }
            } else {
                setGamingAppAvailable(false)
            }
            return
        }
        if (packageName == applicationContext.packageName ||
            isSystemOrHomePackage(packageName)
        ) {
            foregroundAppAvailable = false
            tapInProgress = false
            tapLoopActive = false
            delayedTap?.let(handler::removeCallbacks)
            delayedTap = null
            statusView?.text = "Waiting\nfor app"
            overlay?.visibility = if (mode == "social") View.VISIBLE else View.GONE
            return
        }
        foregroundAppAvailable = true
        overlay?.visibility = View.VISIBLE
        if (isPaused) {
            statusView?.text = "Paused"
        } else {
            statusView?.text = "Ready"
        }
    }

    override fun onInterrupt() {
        pauseAutomation()
    }

    override fun onDestroy() {
        stopAutomation()
        if (instance === this) instance = null
        super.onDestroy()
    }

    fun startAutomation(
        profileName: String,
        profileId: Long,
        automationMode: String,
        targetPackageName: String,
        setupOnly: Boolean,
        showFloatingShortcuts: Boolean,
        points: List<Map<String, Any?>>,
        savedGestures: List<Map<String, Any?>>,
    ) {
        stopAutomation()
        mode = automationMode
        this.profileId = profileId
        targetPackage = targetPackageName
        foregroundPackageName = ""
        setupPackageName = ""
        this.setupOnly = setupOnly
        setupStarted = false
        tapPoints = points
        gestures = savedGestures
        this.showFloatingShortcuts = showFloatingShortcuts
        pointIndex = 0
        remainingForPoint = null
        tapSequenceGeneration++
        sequenceStarted = false
        selectedGestureIndex = 0
        isPaused = automationMode == "gaming"
        isRunning = true
        foregroundAppAvailable = false
        pointsCapturedThisSetup.clear()
        tapInProgress = false
        tapLoopActive = false
        delayedTap = null
        gestureInProgress = false
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
        showOverlay(profileName)
        if (automationMode != "gaming") {
            handler.postDelayed(sessionTimeout, SESSION_LIMIT_MS)
        }
    }

    fun stopAutomation(reason: String? = null) {
        if (reason != null) android.util.Log.i(TAG, reason)
        isRunning = false
        foregroundAppAvailable = false
        tapSequenceGeneration++
        tapInProgress = false
        tapLoopActive = false
        sequenceStarted = false
        delayedTap = null
        gestureInProgress = false
        pendingBubbleTaps = 0
        handler.removeCallbacksAndMessages(null)
        overlay?.let { view ->
            try {
                windowManager?.removeView(view)
            } catch (error: IllegalArgumentException) {
                android.util.Log.w(TAG, "Overlay was already detached", error)
            }
        }
        setupOverlay?.let { view ->
            try {
                windowManager?.removeView(view)
            } catch (error: IllegalArgumentException) {
                android.util.Log.w(TAG, "Point setup overlay was already detached", error)
            }
        }
        overlay = null
        setupOverlay = null
        optionsPanel = null
        statusView = null
        tapPoints = emptyList()
        gestures = emptyList()
        targetPackage = ""
        foregroundPackageName = ""
        setupPackageName = ""
        profileId = 0L
        setupOnly = false
        setupStarted = false
        pointsCapturedThisSetup.clear()
    }

    fun updateTapPoints(profileId: Long, points: List<Map<String, Any?>>) {
        if (!isRunning || mode != "gaming" || this.profileId != profileId) return
        tapPoints = points.sortedBy {
            (it["executionOrder"] as? Number)?.toInt() ?: 0
        }
        tapSequenceGeneration++
        pointIndex = 0
        remainingForPoint = null
        tapInProgress = false
        tapLoopActive = false
        sequenceStarted = false
        isPaused = true
    }

    fun onHostActivityResumed() {
        if (!isRunning || mode != "gaming") return
        if (setupOverlay != null) finishPointSetup(false)
        setGamingAppAvailable(false)
    }

    private fun setGamingAppAvailable(available: Boolean) {
        if (available) {
            foregroundAppAvailable = true
            return
        }
        val wasAvailable = foregroundAppAvailable
        foregroundAppAvailable = false
        overlay?.visibility = View.GONE
        optionsPanel?.visibility = View.GONE
        updateGamingStatus("Waiting")
        if (!wasAvailable) return
        tapSequenceGeneration++
        tapInProgress = false
        delayedTap?.let(handler::removeCallbacks)
        delayedTap = null
        android.util.Log.i(
            TAG,
            "Gaming taps suspended outside supported apps; session remains active",
        )
    }

    private fun isSystemOrHomePackage(packageName: String): Boolean {
        if (packageName == homePackage ||
            packageName == "com.android.systemui" ||
            packageName.startsWith("com.android.permissioncontroller")
        ) {
            return true
        }
        return packageName == "com.android.settings"
    }

    private fun showOverlay(profileName: String) {
        val manager = windowManager ?: return
        activeProfileName = profileName
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            visibility = if (mode == "gaming") View.GONE else View.VISIBLE
        }
        statusView = TextView(this).apply {
            text = if (mode == "gaming") "Ready\n${tapPoints.size} points" else "Waiting\nfor app"
            textSize = 9f
            maxLines = 2
            gravity = Gravity.CENTER
            setTextColor(0xFFFFFFFF.toInt())
            setPadding(0, dp(3), 0, dp(3))
            background = roundedBackground(0xDD20251D.toInt(), 12)
        }
        val ball = PandoraXBallView().apply {
            contentDescription = if (mode == "gaming") {
                "PandoraX Gaming controller. Single tap starts, pauses, or resumes the tap sequence. Double tap or press and hold for options."
            } else {
                "PandoraX Social control ball. Single tap runs a gesture, double tap opens options, triple tap saves a screenshot."
            }
            elevation = dp(8).toFloat()
        }
        val ballLayoutParams = LinearLayout.LayoutParams(dp(58), dp(58))
        val statusLayoutParams = LinearLayout.LayoutParams(
            dp(58),
            LinearLayout.LayoutParams.WRAP_CONTENT,
        ).apply {
            topMargin = dp(3)
        }
        root.addView(ball, ballLayoutParams)
        root.addView(statusView, statusLayoutParams)
        optionsPanel = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(8), dp(6), dp(8), dp(6))
            background = roundedBackground(0xEE20251D.toInt(), 12)
            visibility = View.GONE
        }
        root.addView(
            optionsPanel,
            LinearLayout.LayoutParams(dp(220), LinearLayout.LayoutParams.WRAP_CONTENT)
                .apply { topMargin = dp(6) },
        )
        ball.setOnTouchListener(OverlayDragListener(manager))
        refreshOptions(profileName)
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            },
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.END
            x = dp(12)
            y = dp(160)
        }
        manager.addView(root, params)
        overlay = root
    }

    private inner class PandoraXBallView : View(this@TouchAutomationAccessibilityService) {
        private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        private val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = dp(4).toFloat()
            setShadowLayer(dp(9).toFloat(), 0f, 0f, 0xCC315BFF.toInt())
        }
        private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = dp(3).toFloat()
        }
        private val markPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.FILL
        }

        init {
            setLayerType(View.LAYER_TYPE_SOFTWARE, null)
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val size = minOf(width, height).toFloat()
            val centerX = width / 2f
            val centerY = height / 2f
            val radius = size * 0.42f
            glowPaint.color = 0xAA4C36FF.toInt()
            glowPaint.setShadowLayer(dp(9).toFloat(), 0f, 0f, 0xCCB23CFF.toInt())
            canvas.drawCircle(centerX, centerY, radius, glowPaint)
            glowPaint.color = 0xAA16A8FF.toInt()
            glowPaint.clearShadowLayer()
            canvas.drawCircle(centerX, centerY, radius, glowPaint)
            fillPaint.color = 0xFF070A14.toInt()
            canvas.drawCircle(centerX, centerY, radius - dp(2).toFloat(), fillPaint)
            ringPaint.shader = SweepGradient(
                centerX,
                centerY,
                intArrayOf(
                    0xFFB23CFF.toInt(),
                    0xFF7848FF.toInt(),
                    0xFF267BFF.toInt(),
                    0xFF16D5FF.toInt(),
                    0xFF267BFF.toInt(),
                    0xFFB23CFF.toInt(),
                ),
                null,
            )
            canvas.drawCircle(centerX, centerY, radius, ringPaint)
            ringPaint.shader = null
            drawLogoMark(canvas, centerX, centerY, size * 0.48f)
        }

        private fun drawLogoMark(canvas: Canvas, centerX: Float, centerY: Float, size: Float) {
            val markScale = size / 100f
            canvas.save()
            canvas.translate(centerX - size / 2f, centerY - size / 2f)
            canvas.scale(markScale, markScale)

            val whiteShape = Path().apply {
                moveTo(16f, 6f)
                lineTo(57f, 15f)
                cubicTo(78f, 19f, 86f, 35f, 79f, 49f)
                cubicTo(76f, 55f, 72f, 58f, 65f, 62f)
                lineTo(35f, 79f)
                lineTo(35f, 63f)
                lineTo(60f, 49f)
                cubicTo(68f, 45f, 67f, 37f, 59f, 34f)
                lineTo(26f, 27f)
                close()
            }
            markPaint.shader = null
            markPaint.color = 0xFFF7F8FF.toInt()
            canvas.drawPath(whiteShape, markPaint)

            val stem = Path().apply {
                moveTo(25f, 26f)
                lineTo(25f, 54f)
                lineTo(39f, 47f)
                lineTo(39f, 29f)
                close()
            }
            markPaint.color = 0xFFDDE5F4.toInt()
            canvas.drawPath(stem, markPaint)

            val lowerStroke = Path().apply {
                moveTo(35f, 58f)
                lineTo(63f, 42f)
                lineTo(61f, 60f)
                lineTo(35f, 79f)
                close()
            }
            markPaint.shader = android.graphics.LinearGradient(
                36f,
                56f,
                62f,
                77f,
                0xFF913DFF.toInt(),
                0xFF245CFF.toInt(),
                android.graphics.Shader.TileMode.CLAMP,
            )
            canvas.drawPath(lowerStroke, markPaint)

            val playTriangle = Path().apply {
                moveTo(47f, 34f)
                lineTo(64f, 41f)
                lineTo(47f, 51f)
                close()
            }
            markPaint.shader = android.graphics.LinearGradient(
                47f,
                35f,
                64f,
                49f,
                0xFFD42BFF.toInt(),
                0xFF7441FF.toInt(),
                android.graphics.Shader.TileMode.CLAMP,
            )
            canvas.drawPath(playTriangle, markPaint)
            markPaint.shader = null
            canvas.restore()
        }
    }

    private fun roundedBackground(color: Int, radiusDp: Int) =
        GradientDrawable().apply {
            setColor(color)
            cornerRadius = dp(radiusDp).toFloat()
        }

    private fun refreshOptions(profileName: String) {
        if (mode == "gaming") {
            refreshGamingOptions(profileName)
        } else {
            refreshSocialOptions()
        }
    }

    private fun refreshGamingOptions(profileName: String) {
        val panel = optionsPanel ?: return
        panel.removeAllViews()
        panel.addView(optionButton("Set up tap points in app") {
            panel.visibility = View.GONE
            beginPointSetup()
        })
        val sequenceAction = when {
            sequenceStarted && !isPaused -> "Pause tap sequence"
            sequenceStarted -> "Resume tap sequence"
            else -> "Start tap sequence"
        }
        panel.addView(optionButton(sequenceAction) {
            when {
                sequenceStarted && !isPaused -> pauseAutomation()
                sequenceStarted -> resumeAutomation()
                else -> startTapSequence()
            }
            refreshGamingOptions(profileName)
        })
        panel.addView(optionButton("Stop automation") {
            stopAutomation("Gaming automation stopped by user")
        })
        panel.addView(optionButton("Close options") { panel.visibility = View.GONE })
    }

    private fun refreshSocialOptions() {
        val panel = optionsPanel ?: return
        panel.removeAllViews()
        if (gestures.isNotEmpty()) {
            val available = if (showFloatingShortcuts) gestures else gestures.take(1)
            available.forEachIndexed { index, gesture ->
                panel.addView(
                    optionButton(
                        gesture["name"] as? String ?: "Gesture ${index + 1}",
                    ) {
                        selectedGestureIndex = gestures.indexOf(gesture)
                        performSavedGesture(gesture)
                        panel.visibility = View.GONE
                    },
                )
            }
        }
        panel.addView(optionButton("Stop Social controls") {
            stopAutomation("Social controls stopped by user")
        })
        panel.addView(optionButton("Close options") { panel.visibility = View.GONE })
    }

    private fun optionButton(label: String, action: () -> Unit) =
        Button(this).apply {
            text = label
            isAllCaps = false
            setOnClickListener { action() }
        }

    private fun toggleGamingOptions() {
        toggleOptions()
    }

    private fun toggleSocialOptions() {
        toggleOptions()
    }

    private fun toggleOptions() {
        val panel = optionsPanel ?: return
        panel.visibility = if (panel.visibility == View.VISIBLE) View.GONE else View.VISIBLE
    }

    private fun handleGamingBallTap(taps: Int) {
        when {
            taps >= 2 -> toggleGamingOptions()
            taps == 1 -> when {
                !sequenceStarted -> startTapSequence()
                isPaused -> resumeAutomation()
                else -> pauseAutomation()
            }
        }
    }

    private fun handleSocialBallTap(taps: Int) {
        when {
            taps >= 3 -> saveScreenshot()
            taps == 2 -> toggleSocialOptions()
            taps == 1 -> runSelectedSocialGesture()
        }
    }

    private fun runSelectedSocialGesture() {
        if (!isRunning || !foregroundAppAvailable) return
        gestures.getOrNull(selectedGestureIndex)?.let(::performSavedGesture)
    }

    private fun startTapSequence() {
        if (!foregroundAppAvailable) {
            updateGamingStatus("Waiting")
            return
        }
        if (tapPoints.isEmpty()) {
            updateGamingStatus("No points")
            return
        }
        pointIndex = 0
        remainingForPoint = null
        sequenceStarted = true
        isPaused = false
        tapLoopActive = true
        tapInProgress = false
        tapSequenceGeneration++
        android.util.Log.i(TAG, "Starting tap sequence with ${tapPoints.size} points")
        updateGamingStatus("Running")
        runNextTap()
        refreshOptions(activeProfileName)
    }

    private fun beginPointSetup() {
        if (!isRunning || mode != "gaming" || !foregroundAppAvailable) {
            statusView?.text = "Open an app before setup"
            return
        }
        if (setupOverlay != null) return
        pauseAutomation()
        pointsCapturedThisSetup.clear()
        setupPackageName = foregroundPackageName
        val view = PointSetupView()
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            },
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
        }
        windowManager?.addView(view, params)
        setupOverlay = view
    }

    private fun capturePoint(rawX: Float, rawY: Float) {
        if (pointsCapturedThisSetup.isNotEmpty()) return
        val width = displayWidth()
        val height = displayHeight()
        val x = (rawX / width).coerceIn(0f, 1f).toDouble()
        val y = (rawY / height).coerceIn(0f, 1f).toDouble()
        pointsCapturedThisSetup.add(mapOf("x" to x, "y" to y))
        android.util.Log.i(TAG, "Captured Gaming point ${tapPoints.size + 1}")
        setupOverlay?.invalidate()
        updateGamingStatus("Point captured")
        dispatchLine(
            x.toFloat() * (width - 1),
            y.toFloat() * (height - 1),
            x.toFloat() * (width - 1),
            y.toFloat() * (height - 1),
            50L,
            onCompleted = {
            if (setupOverlay != null) finishPointSetup(true)
            },
        )
        handler.postDelayed(
            { if (setupOverlay != null) finishPointSetup(true) },
            500L,
        )
    }

    private fun finishPointSetup(save: Boolean) {
        val points = if (save) pointsCapturedThisSetup.toList() else emptyList()
        if (save && points.isNotEmpty()) {
            val preferences = getSharedPreferences(PREFERENCES_NAME, MODE_PRIVATE)
            val key = "$CAPTURED_POINTS_KEY_PREFIX$profileId"
            val captured = try {
                JSONArray(preferences.getString(key, "[]") ?: "[]")
            } catch (error: org.json.JSONException) {
                android.util.Log.e(TAG, "Could not read pending captured tap points", error)
                JSONArray()
            }
            points.forEach { point ->
                val x = point["x"] ?: return@forEach
                val y = point["y"] ?: return@forEach
                captured.put(org.json.JSONObject().put("x", x).put("y", y))
                tapPoints = tapPoints + mapOf(
                    "x" to x,
                    "y" to y,
                    "intervalMs" to 500,
                    "durationMs" to 50,
                    "repeatCount" to 1,
                    "executionOrder" to tapPoints.size,
                )
            }
            preferences.edit().putString(key, captured.toString()).apply()
        }
        setupOverlay?.let { view ->
            try {
                windowManager?.removeView(view)
            } catch (error: IllegalArgumentException) {
                android.util.Log.w(TAG, "Point setup overlay was already detached", error)
            }
        }
        setupOverlay = null
        setupPackageName = ""
        setupOnly = false
        setupStarted = false
        pointsCapturedThisSetup.clear()
        if (isRunning && mode == "gaming") {
            overlay?.visibility =
                if (foregroundAppAvailable) View.VISIBLE else View.GONE
            optionsPanel?.visibility = View.GONE
            android.util.Log.i(
                TAG,
                if (save && points.isNotEmpty()) {
                    "Point saved; Gaming controller restored and sequence paused"
                } else {
                    "Point setup cancelled; Gaming controller restored"
                },
            )
        }
        updateGamingStatus(if (save && points.isNotEmpty()) "Ready" else "Paused")
        if (save && points.isNotEmpty()) {
            isPaused = true
        }
        refreshOptions(activeProfileName)
    }

    private inner class PointSetupView : View(this@TouchAutomationAccessibilityService) {
        private val markerPaint = Paint(Paint.ANTI_ALIAS_FLAG)
        private val toolbarHeight = dp(76).toFloat()

        init {
            setBackgroundColor(0x22000000)
            isClickable = true
        }

        override fun onDraw(canvas: Canvas) {
            super.onDraw(canvas)
            val width = width.toFloat()
            val height = height.toFloat()
            pointsCapturedThisSetup.forEachIndexed { index, point ->
                val cx = (point["x"] ?: 0.5) * width
                val cy = (point["y"] ?: 0.5) * height
                markerPaint.color = 0xCCB8F34A.toInt()
                markerPaint.style = Paint.Style.FILL
                canvas.drawCircle(cx.toFloat(), cy.toFloat(), dp(19).toFloat(), markerPaint)
                markerPaint.color = 0xFF20251D.toInt()
                markerPaint.textSize = dp(14).toFloat()
                canvas.drawText("${index + 1}", cx.toFloat() - dp(4), cy.toFloat() + dp(5), markerPaint)
            }
            markerPaint.color = 0xEE20251D.toInt()
            canvas.drawRoundRect(
                RectF(0f, height - toolbarHeight, width, height),
                dp(18).toFloat(),
                dp(18).toFloat(),
                markerPaint,
            )
            markerPaint.color = 0xFFFFFFFF.toInt()
            markerPaint.textSize = dp(14).toFloat()
            canvas.drawText(
                "Tap once to save one point",
                dp(14).toFloat(),
                height - dp(49).toFloat(),
                markerPaint,
            )
            val buttonY = height - dp(18).toFloat()
            canvas.drawText("Cancel", width * 0.08f, buttonY, markerPaint)
        }

        override fun onTouchEvent(event: MotionEvent): Boolean {
            if (event.action != MotionEvent.ACTION_UP) return true
            if (event.y >= height - toolbarHeight) {
                finishPointSetup(false)
            } else {
                capturePoint(event.rawX, event.rawY)
            }
            return true
        }
    }

    private fun pauseAutomation() {
        if (!isRunning) return
        isPaused = true
        tapLoopActive = false
        tapSequenceGeneration++
        tapInProgress = false
        delayedTap?.let(handler::removeCallbacks)
        delayedTap = null
        if (mode == "gaming") {
            updateGamingStatus("Paused")
        } else {
            statusView?.text = "Paused"
        }
    }

    private fun resumeAutomation() {
        if (!isRunning) return
        if (!sequenceStarted) {
            startTapSequence()
            return
        }
        tapSequenceGeneration++
        isPaused = false
        if (foregroundAppAvailable && mode == "gaming") {
            if (pointIndex >= tapPoints.size) {
                pointIndex = 0
                remainingForPoint = null
            }
            tapInProgress = false
            tapLoopActive = true
            runNextTap()
        }
        if (mode == "gaming") {
            updateGamingStatus(if (foregroundAppAvailable) "Running" else "Waiting")
        } else {
            statusView?.text = if (foregroundAppAvailable) "Ready" else "Waiting\nfor app"
        }
    }

    private fun runNextTap() {
        if (!isRunning || isPaused || !tapLoopActive || !foregroundAppAvailable ||
            mode != "gaming" || tapInProgress
        ) {
            return
        }
        val generation = tapSequenceGeneration
        if (pointIndex >= tapPoints.size) {
            pointIndex = 0
            remainingForPoint = null
        }
        val point = tapPoints[pointIndex]
        val repeatCount = (point["repeatCount"] as? Number)?.toInt() ?: 1
        val repeatsForThisPoint = repeatCount.coerceAtLeast(1)
        val remaining = remainingForPoint ?: repeatsForThisPoint
        val x = normalizedPixel(point["x"], displayWidth())
        val y = normalizedPixel(point["y"], displayHeight())
        val duration = ((point["durationMs"] as? Number)?.toLong() ?: 50L)
            .coerceIn(1L, 1000L)
        val interval = ((point["intervalMs"] as? Number)?.toLong() ?: 500L)
            .coerceAtLeast(duration)
        tapInProgress = true
        android.util.Log.i(
            TAG,
            "Running tap point ${pointIndex + 1}/${tapPoints.size} at ($x, $y)",
        )
        updateGamingStatus("Running")
        dispatchLine(
            x,
            y,
            x,
            y,
            duration,
            onCompleted = {
                if (generation != tapSequenceGeneration || !tapLoopActive) {
                    return@dispatchLine
                }
                tapInProgress = false
                if (!isRunning || isPaused || !foregroundAppAvailable) return@dispatchLine
                if (remaining > 1) {
                    remainingForPoint = remaining - 1
                } else {
                    pointIndex = (pointIndex + 1) % tapPoints.size
                    remainingForPoint = null
                }
                scheduleNextTap(interval, generation)
            },
            onFailed = {
                if (generation != tapSequenceGeneration) return@dispatchLine
                tapInProgress = false
                if (isRunning && !isPaused) {
                    isPaused = true
                    tapLoopActive = false
                    updateGamingStatus("Tap failed")
                    refreshOptions(activeProfileName)
                    android.util.Log.e(TAG, "Tap point ${pointIndex + 1} failed; sequence paused")
                }
            }
        )
    }

    private fun updateGamingStatus(state: String) {
        val pointCount = tapPoints.size
        val text = when (state) {
            "Running" -> {
                if (pointCount == 0) "Running\nNo points"
                else "Running\nPoint ${pointIndex + 1}/$pointCount"
            }
            "Paused" -> {
                if (pointCount == 0) "Paused\nNo points"
                else "Paused\nPoint ${minOf(pointIndex + 1, pointCount)}/$pointCount"
            }
            "Tap failed" -> "Tap failed\nPoint ${pointIndex + 1}/$pointCount"
            "Done" -> "Done\n$pointCount points"
            "Waiting" -> "Waiting\nfor app"
            "No points" -> "Ready\nNo points"
            "Point captured" -> "Point\ncaptured"
            else -> "$state\n$pointCount points"
        }
        statusView?.text = text
    }

    private fun scheduleNextTap(intervalMs: Long, generation: Long) {
        val next = Runnable {
            delayedTap = null
            if (generation == tapSequenceGeneration && isRunning && !isPaused &&
                tapLoopActive && foregroundAppAvailable
            ) {
                runNextTap()
            }
        }
        delayedTap = next
        handler.postDelayed(next, intervalMs)
    }

    private fun performSavedGesture(gesture: Map<String, Any?>) {
        if (!isRunning || isPaused || !foregroundAppAvailable || mode != "social" ||
            gestureInProgress
        ) {
            return
        }
        val points = gesture["pathPoints"] as? List<Map<String, Any?>> ?: emptyList()
        val path = Path()
        if (points.size > 1) {
            points.forEachIndexed { index, point ->
                val x = normalizedPixel(point["x"], displayWidth())
                val y = normalizedPixel(point["y"], displayHeight())
                if (index == 0) path.moveTo(x, y) else path.lineTo(x, y)
            }
        } else {
            val startX = normalizedPixel(gesture["startX"], displayWidth())
            val startY = normalizedPixel(gesture["startY"], displayHeight())
            val endX = normalizedPixel(gesture["endX"], displayWidth())
            val endY = normalizedPixel(gesture["endY"], displayHeight())
            path.moveTo(startX, startY)
            path.lineTo(endX, endY)
        }
        val duration = ((gesture["durationMs"] as? Number)?.toLong() ?: 400L)
            .coerceIn(1L, 10_000L)
        gestureInProgress = true
        statusView?.text = "Swiping"
        dispatchPath(
            path,
            duration,
            onCompleted = {
                gestureInProgress = false
                if (isRunning && foregroundAppAvailable) statusView?.text = "Ready"
            },
            onFailed = {
                gestureInProgress = false
                if (isRunning && foregroundAppAvailable) statusView?.text = "Swipe\nfailed"
            },
        )
    }

    private fun dispatchLine(
        startX: Float,
        startY: Float,
        endX: Float,
        endY: Float,
        durationMs: Long,
        onCompleted: () -> Unit,
        onFailed: () -> Unit = {
            statusView?.text = if (mode == "social") "Swipe\nfailed" else "Gesture failed"
        },
    ) {
        val path = Path().apply {
            moveTo(startX, startY)
            lineTo(endX, endY)
        }
        dispatchPath(path, durationMs, onCompleted, onFailed)
    }

    private fun dispatchPath(
        path: Path,
        durationMs: Long,
        onCompleted: () -> Unit,
        onFailed: () -> Unit = {
            statusView?.text = if (mode == "social") "Swipe\nfailed" else "Gesture failed"
        },
    ) {
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, durationMs))
            .build()
        val accepted = dispatchGesture(
            gesture,
            object : GestureResultCallback() {
                override fun onCompleted(gestureDescription: GestureDescription?) {
                    onCompleted()
                }

                override fun onCancelled(gestureDescription: GestureDescription?) {
                    onFailed()
                }
            },
            handler,
        )
        if (!accepted && isRunning) {
            onFailed()
        }
    }

    private fun saveScreenshot() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            Toast.makeText(this, "Screenshots require Android 11 or later.", Toast.LENGTH_LONG)
                .show()
            return
        }
        try {
            takeScreenshot(
                android.view.Display.DEFAULT_DISPLAY,
                mainExecutor,
                object : TakeScreenshotCallback {
                override fun onSuccess(screenshot: ScreenshotResult) {
                    val hardwareBuffer = screenshot.hardwareBuffer
                    try {
                        val hardwareBitmap = Bitmap.wrapHardwareBuffer(
                            hardwareBuffer,
                            screenshot.colorSpace,
                        ) ?: throw IllegalStateException("Android returned no screenshot image.")
                        val bitmap = hardwareBitmap.copy(Bitmap.Config.ARGB_8888, false)
                            ?: throw IllegalStateException("Could not convert screenshot image.")
                        hardwareBitmap.recycle()
                        saveBitmap(bitmap)
                        bitmap.recycle()
                    } catch (error: Exception) {
                        android.util.Log.e(TAG, "Could not save screenshot", error)
                        Toast.makeText(
                            this@TouchAutomationAccessibilityService,
                            "Could not save screenshot: ${error.localizedMessage}",
                            Toast.LENGTH_LONG,
                        ).show()
                    } finally {
                        hardwareBuffer.close()
                    }
                }

                override fun onFailure(errorCode: Int) {
                    Toast.makeText(
                        this@TouchAutomationAccessibilityService,
                        "Android could not capture the screen (error $errorCode).",
                        Toast.LENGTH_LONG,
                    ).show()
                }
                },
            )
        } catch (error: Exception) {
            android.util.Log.e(TAG, "Could not request screenshot", error)
            Toast.makeText(
                this,
                "Could not request screenshot: ${error.localizedMessage}",
                Toast.LENGTH_LONG,
            ).show()
        }
    }

    private fun saveBitmap(bitmap: Bitmap) {
        val timestamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, "PandoraX_$timestamp.png")
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(
                MediaStore.Images.Media.RELATIVE_PATH,
                "${Environment.DIRECTORY_PICTURES}/PandoraX",
            )
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val resolver = contentResolver
        val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: throw IllegalStateException("Could not create screenshot file.")
        try {
            val output = resolver.openOutputStream(uri)
                ?: throw IllegalStateException("Could not write screenshot file.")
            output.use {
                if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, it)) {
                    throw IllegalStateException("Screenshot encoding failed.")
                }
            }
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            if (resolver.update(uri, values, null, null) != 1) {
                throw IllegalStateException("Could not finalize screenshot file.")
            }
            Toast.makeText(this, "Screenshot saved to Pictures/PandoraX.", Toast.LENGTH_SHORT)
                .show()
        } catch (error: Exception) {
            resolver.delete(uri, null, null)
            throw error
        }
    }

    private fun normalizedPixel(value: Any?, size: Int): Float {
        val normalized = (value as? Number)?.toDouble() ?: 0.5
        return (normalized.coerceIn(0.0, 1.0) * (size - 1)).toFloat()
    }

    @Suppress("DEPRECATION")
    private fun displayWidth(): Int = DisplayMetrics().also {
        windowManager?.defaultDisplay?.getRealMetrics(it)
    }.widthPixels.coerceAtLeast(1)

    @Suppress("DEPRECATION")
    private fun displayHeight(): Int = DisplayMetrics().also {
        windowManager?.defaultDisplay?.getRealMetrics(it)
    }.heightPixels.coerceAtLeast(1)

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density).toInt()

    private inner class OverlayDragListener(
        private val manager: WindowManager,
    ) : View.OnTouchListener {
        private var initialX = 0
        private var initialY = 0
        private var initialTouchX = 0f
        private var initialTouchY = 0f
        private var moved = false
        private var longPressTriggered = false
        private var ignoreBallTap = false
        private val gamingOptionsLongPress = Runnable {
            if (mode == "gaming" && !moved && !ignoreBallTap) {
                longPressTriggered = true
                toggleGamingOptions()
            }
        }

        override fun onTouch(view: View, event: MotionEvent): Boolean {
            val params = (overlay?.layoutParams as? WindowManager.LayoutParams)
                ?: return false
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    initialTouchX = event.rawX
                    initialTouchY = event.rawY
                    moved = false
                    longPressTriggered = false
                    ignoreBallTap = mode == "gaming" && tapInProgress
                    if (mode == "gaming") {
                        handler.postDelayed(
                            gamingOptionsLongPress,
                            GAMING_OPTIONS_LONG_PRESS_MS,
                        )
                    }
                    return true
                }
                MotionEvent.ACTION_MOVE -> {
                    val deltaX = (event.rawX - initialTouchX).toInt()
                    val deltaY = (event.rawY - initialTouchY).toInt()
                    if (kotlin.math.abs(deltaX) + kotlin.math.abs(deltaY) > dp(7)) {
                        moved = true
                    }
                    if (moved) {
                        handler.removeCallbacks(gamingOptionsLongPress)
                        params.x = (initialX - deltaX).coerceAtLeast(0)
                        params.y = (initialY + deltaY).coerceAtLeast(0)
                        overlay?.let { manager.updateViewLayout(it, params) }
                        return true
                    }
                    return true
                }
                MotionEvent.ACTION_UP -> {
                    handler.removeCallbacks(gamingOptionsLongPress)
                    if (!moved && !longPressTriggered && !ignoreBallTap) {
                        pendingBubbleTaps++
                        handler.removeCallbacks(resolveBubbleTaps)
                        handler.postDelayed(resolveBubbleTaps, TAP_GROUP_DELAY_MS)
                    }
                    return true
                }
                MotionEvent.ACTION_CANCEL -> {
                    handler.removeCallbacks(gamingOptionsLongPress)
                    return true
                }
            }
            return true
        }
    }
}
