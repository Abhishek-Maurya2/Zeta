package com.abhishek.zeta.zeta

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Color
import android.media.AudioManager
import android.media.RingtoneManager
import android.media.ToneGenerator
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import androidx.annotation.RequiresApi
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import org.json.JSONArray
import org.json.JSONObject

class PomodoroNotificationService : Service() {

    private data class TimerState(
        var isRunning: Boolean = false,
        var mode: String = "focus",
        var timeLeftSeconds: Int = 25 * 60,
        var totalDurationSeconds: Int = 25 * 60,
        var targetEndEpochMs: Long = 0L,
        var sessionIndex: Int = 0,
        var totalSessions: Int = 1,
        var progressMode: String = "session",
        var queueModes: List<String> = listOf("focus"),
        var queueDurations: List<Int> = listOf(25 * 60),
        var autoStartBreaks: Boolean = false,
        var autoStartFocus: Boolean = false,
        var soundNotification: Boolean = true,
        var isActive: Boolean = false,
    )

    private val state = TimerState()
    private val tickerHandler = Handler(Looper.getMainLooper())
    private var tickRunnable: Runnable? = null
    private var isForegroundStarted = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
    }

    override fun onDestroy() {
        stopTicker()
        isForegroundStarted = false
        isServiceActive = false
        super.onDestroy()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null || intent.action == ACTION_CANCEL) {
            ensureForegroundBeforeStop()
            stopServiceAndClear(clearPending = false)
            return START_NOT_STICKY
        }

        when (intent.action) {
            ACTION_CONTROL -> {
                val control = intent.getStringExtra(EXTRA_CONTROL)
                if (state.isActive && control != null) {
                    handleNativeControl(control)
                } else {
                    ensureForegroundBeforeStop()
                    if (control == "stop") {
                        persistNativeState(stopped = true)
                        syncWidgetStopped(this)
                    }
                    stopServiceAndClear(clearPending = false)
                }
                return START_NOT_STICKY
            }
            ACTION_REPOST -> {
                if (state.isActive) {
                    refreshFromTargetEnd()
                    postNotification(asForeground = true)
                } else {
                    ensureForegroundBeforeStop()
                    stopServiceAndClear(clearPending = false)
                }
                return START_NOT_STICKY
            }
        }

        // Standard startOrUpdate from Dart
        state.isRunning = intent.getBooleanExtra(EXTRA_IS_RUNNING, false)
        state.mode = intent.getStringExtra(EXTRA_MODE) ?: "focus"
        state.timeLeftSeconds = intent.getIntExtra(EXTRA_TIME_LEFT, 0).coerceAtLeast(0)
        state.totalDurationSeconds = intent.getIntExtra(EXTRA_TOTAL_DURATION, 1).coerceAtLeast(1)
        state.targetEndEpochMs = intent.getLongExtra(
            EXTRA_TARGET_END_MS,
            if (state.isRunning) System.currentTimeMillis() + state.timeLeftSeconds * 1000L else 0L,
        )
        state.sessionIndex = intent.getIntExtra(EXTRA_SESSION_INDEX, 0).coerceAtLeast(0)
        state.totalSessions = intent.getIntExtra(EXTRA_TOTAL_SESSIONS, 1).coerceAtLeast(1)
        state.progressMode = intent.getStringExtra(EXTRA_PROGRESS_MODE) ?: "session"
        state.queueModes = intent.getStringArrayListExtra(EXTRA_QUEUE_MODES) ?: arrayListOf(state.mode)
        state.queueDurations = intent.getIntegerArrayListExtra(EXTRA_QUEUE_DURATIONS)
            ?: arrayListOf(state.totalDurationSeconds)
        state.autoStartBreaks = intent.getBooleanExtra(EXTRA_AUTO_START_BREAKS, false)
        state.autoStartFocus = intent.getBooleanExtra(EXTRA_AUTO_START_FOCUS, false)
        state.soundNotification = intent.getBooleanExtra(EXTRA_SOUND_NOTIFICATION, true)
        state.isActive = true
        isServiceActive = true

        persistQueueSettings()
        postNotification(asForeground = !isForegroundStarted)
        if (state.isRunning) {
            startTicker()
        } else {
            stopTicker()
        }
        return START_NOT_STICKY
    }

    private fun handleNativeControl(control: String) {
        when (control) {
            "toggle" -> {
                if (state.isRunning) {
                    refreshFromTargetEnd()
                    state.isRunning = false
                    state.targetEndEpochMs = 0L
                    stopTicker()
                } else {
                    if (state.timeLeftSeconds <= 0) {
                        state.timeLeftSeconds = state.totalDurationSeconds
                    }
                    state.isRunning = true
                    state.targetEndEpochMs = System.currentTimeMillis() + state.timeLeftSeconds * 1000L
                    startTicker()
                }
                persistNativeState(stopped = false)
                syncWidgetFromState()
                postNotification(asForeground = !isForegroundStarted)
                notifyDartStateChanged()
            }
            "skip" -> {
                stopTicker()
                advanceQueue(autoStart = false)
                persistNativeState(stopped = false)
                syncWidgetFromState()
                postNotification(asForeground = !isForegroundStarted)
                notifyDartStateChanged()
            }
            "reset" -> {
                stopTicker()
                state.isRunning = false
                state.timeLeftSeconds = state.totalDurationSeconds
                state.targetEndEpochMs = 0L
                persistNativeState(stopped = false)
                syncWidgetFromState()
                postNotification(asForeground = !isForegroundStarted)
                notifyDartStateChanged()
            }
            "stop" -> {
                persistNativeState(stopped = true)
                syncWidgetStopped(this)
                stopServiceAndClear(clearPending = false)
                notifyDartStateChanged(stopped = true)
            }
        }
    }

    private fun startTicker() {
        stopTicker()
        val runnable = object : Runnable {
            override fun run() {
                if (!state.isActive || !state.isRunning) return
                refreshFromTargetEnd()
                if (state.timeLeftSeconds <= 0) {
                    onNativeSessionComplete()
                } else {
                    postNotification(asForeground = false)
                    tickerHandler.postDelayed(this, 1000L)
                }
            }
        }
        tickRunnable = runnable
        tickerHandler.postDelayed(runnable, 1000L)
    }

    private fun stopTicker() {
        tickRunnable?.let { tickerHandler.removeCallbacks(it) }
        tickRunnable = null
    }

    private fun refreshFromTargetEnd() {
        if (!state.isRunning || state.targetEndEpochMs <= 0L) return
        val remainingMs = state.targetEndEpochMs - System.currentTimeMillis()
        state.timeLeftSeconds = ((remainingMs + 999L) / 1000L).toInt().coerceIn(0, state.totalDurationSeconds)
    }

    private fun onNativeSessionComplete() {
        stopTicker()
        state.isRunning = false
        state.timeLeftSeconds = 0
        state.targetEndEpochMs = 0L

        if (state.soundNotification) {
            playCompletionChime()
        }

        // Record completed session for Dart to log & cloud-sync
        appendCompletedSession(
            mode = state.mode,
            minutes = (state.totalDurationSeconds / 60).coerceAtLeast(1),
            completedAtMs = System.currentTimeMillis(),
        )

        val nextIndex = if (state.queueModes.isNotEmpty()) {
            (state.sessionIndex + 1) % state.queueModes.size
        } else {
            0
        }
        val nextMode = state.queueModes.getOrElse(nextIndex) { "focus" }
        val shouldAutoStart = if (nextMode == "focus") {
            state.autoStartFocus
        } else {
            state.autoStartBreaks
        }

        advanceQueue(autoStart = shouldAutoStart)
        persistNativeState(stopped = false)
        syncWidgetFromState()
        postNotification(asForeground = false)
        notifyDartStateChanged()
        if (!MainActivity.isForeground || MainActivity.activePomodoroNotificationChannel == null) {
            BackgroundSyncWorker.enqueue(applicationContext)
        }
    }

    private fun advanceQueue(autoStart: Boolean) {
        if (state.queueModes.isEmpty() || state.queueDurations.isEmpty()) return
        val nextIndex = (state.sessionIndex + 1) % state.queueModes.size
        state.sessionIndex = nextIndex
        state.mode = state.queueModes.getOrElse(nextIndex) { "focus" }
        val nextDuration = state.queueDurations.getOrElse(nextIndex) { 25 * 60 }.coerceAtLeast(1)
        state.totalDurationSeconds = nextDuration
        state.timeLeftSeconds = nextDuration
        state.isRunning = autoStart
        if (autoStart) {
            state.targetEndEpochMs = System.currentTimeMillis() + nextDuration * 1000L
            startTicker()
        } else {
            state.targetEndEpochMs = 0L
        }
    }

    private fun stopServiceAndClear(clearPending: Boolean) {
        stopTicker()
        state.isActive = false
        state.isRunning = false
        isForegroundStarted = false
        isServiceActive = false
        if (clearPending) {
            getSharedPreferences(PREFS_NATIVE_SYNC, MODE_PRIVATE).edit().clear().apply()
        }
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun ensureForegroundBeforeStop() {
        if (!isForegroundStarted) {
            postNotification(asForeground = true)
        }
    }

    private fun postNotification(asForeground: Boolean) {
        val notification = buildNotification()
        if (asForeground || !isForegroundStarted) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                ServiceCompat.startForeground(
                    this,
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
                )
            } else {
                startForeground(NOTIFICATION_ID, notification)
            }
            isForegroundStarted = true
        } else {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(NOTIFICATION_ID, notification)
        }
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val existing = manager.getNotificationChannel(CHANNEL_ID)
            if (existing == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Pomodoro Timer",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "Live progress notification for active Pomodoro sessions"
                    setShowBadge(false)
                    setSound(null, null)
                    enableVibration(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }
                manager.createNotificationChannel(channel)
            }
        }
    }

    private fun buildNotification(): Notification {
        val elapsedInSession = (state.totalDurationSeconds - state.timeLeftSeconds)
            .coerceIn(0, state.totalDurationSeconds)
        val formattedTime = formatDuration(state.timeLeftSeconds)
        val modeLabel = labelForMode(state.mode)
        val statusText = if (state.isRunning) formattedTime else "$formattedTime • Paused"
        val title = "$modeLabel • $statusText"
        val subtitle = "Session ${state.sessionIndex + 1} of ${state.totalSessions.coerceAtLeast(1)}"

        val contentIntent = PendingIntent.getActivity(
            this,
            REQ_CONTENT,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(EXTRA_POMODORO_ROUTE, "pomodoro")
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val toggleLabel = coloredActionLabel(
            text = if (state.isRunning) "Pause" else "Resume",
            color = if (state.isRunning) Color.parseColor("#6750A4") else Color.parseColor("#2E7D32"),
        )
        val skipLabel = coloredActionLabel("Skip", Color.parseColor("#00796B"))
        val stopLabel = coloredActionLabel("Stop", Color.parseColor("#C62828"))

        val toggleActionIntent = controlPendingIntent(REQ_TOGGLE, "toggle")
        val skipActionIntent = controlPendingIntent(REQ_SKIP, "skip")
        val stopActionIntent = controlPendingIntent(REQ_STOP, "stop")

        val deleteIntent = PendingIntent.getBroadcast(
            this,
            REQ_REPOST,
            Intent(this, PomodoroNotificationReceiver::class.java).apply {
                action = ACTION_REPOST
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        if (Build.VERSION.SDK_INT >= 36) {
            return buildApi36ProgressNotification(
                title = title,
                subtitle = subtitle,
                shortPillText = if (state.isRunning) null else "Paused",
                elapsedInSession = elapsedInSession,
                contentIntent = contentIntent,
                deleteIntent = deleteIntent,
                toggleLabel = toggleLabel,
                skipLabel = skipLabel,
                stopLabel = stopLabel,
                toggleActionIntent = toggleActionIntent,
                skipActionIntent = skipActionIntent,
                stopActionIntent = stopActionIntent,
            )
        }

        val (progressMax, progressValue) =
            if (state.progressMode == "queue" && state.queueDurations.isNotEmpty()) {
                val totalQueueSeconds = state.queueDurations.sum().coerceAtLeast(1)
                val completedBefore = state.queueDurations.take(state.sessionIndex).sum()
                totalQueueSeconds to (completedBefore + elapsedInSession).coerceIn(0, totalQueueSeconds)
            } else {
                state.totalDurationSeconds to elapsedInSession
            }

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_pomodoro)
            .setColor(segmentColorForMode(state.mode))
            .setContentTitle(title)
            .setContentText(subtitle)
            .setContentIntent(contentIntent)
            .setDeleteIntent(deleteIntent)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setProgress(progressMax, progressValue, false)
            .addAction(0, toggleLabel, toggleActionIntent)
            .addAction(0, skipLabel, skipActionIntent)

        if (!state.isRunning) {
            builder.addAction(0, stopLabel, stopActionIntent)
        }

        if (state.isRunning && state.targetEndEpochMs > 0L) {
            builder
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setWhen(state.targetEndEpochMs)
        } else {
            builder.setUsesChronometer(false)
        }

        return builder.build().apply {
            flags = flags or Notification.FLAG_ONGOING_EVENT or Notification.FLAG_NO_CLEAR
        }
    }

    @RequiresApi(36)
    private fun buildApi36ProgressNotification(
        title: String,
        subtitle: String,
        shortPillText: String?,
        elapsedInSession: Int,
        contentIntent: PendingIntent,
        deleteIntent: PendingIntent,
        toggleLabel: CharSequence,
        skipLabel: CharSequence,
        stopLabel: CharSequence,
        toggleActionIntent: PendingIntent,
        skipActionIntent: PendingIntent,
        stopActionIntent: PendingIntent,
    ): Notification {
        val progressStyle = Notification.ProgressStyle()
            .setStyledByProgress(true)

        if (state.progressMode == "queue" && state.queueDurations.isNotEmpty()) {
            val segments = state.queueDurations.mapIndexed { idx, duration ->
                val segMode = state.queueModes.getOrElse(idx) { state.mode }
                Notification.ProgressStyle.Segment(duration.coerceAtLeast(1))
                    .setColor(segmentColorForMode(segMode))
            }
            val completedBefore = state.queueDurations.take(state.sessionIndex).sum()
            val totalProgress = (completedBefore + elapsedInSession).coerceAtLeast(0)
            progressStyle
                .setProgressSegments(segments)
                .setProgress(totalProgress)
        } else {
            val segment = Notification.ProgressStyle.Segment(state.totalDurationSeconds.coerceAtLeast(1))
                .setColor(segmentColorForMode(state.mode))
            progressStyle
                .setProgressSegments(listOf(segment))
                .setProgress(elapsedInSession)
        }

        val extras = Bundle().apply {
            putBoolean("android.requestPromotedOngoing", true)
            if (shortPillText != null) {
                putCharSequence("android.shortCriticalText", shortPillText)
            }
        }

        val builder = Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_pomodoro)
            .setColor(segmentColorForMode(state.mode))
            .setContentTitle(title)
            .setContentText(subtitle)
            .setContentIntent(contentIntent)
            .setDeleteIntent(deleteIntent)
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setStyle(progressStyle)
            .addExtras(extras)
            .addAction(Notification.Action.Builder(null, toggleLabel, toggleActionIntent).build())
            .addAction(Notification.Action.Builder(null, skipLabel, skipActionIntent).build())

        if (!state.isRunning) {
            builder.addAction(Notification.Action.Builder(null, stopLabel, stopActionIntent).build())
        }

        applyPromotedOngoingAndPillText(builder, shortPillText)

        if (state.isRunning && state.targetEndEpochMs > 0L) {
            builder
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setWhen(state.targetEndEpochMs)
        } else {
            builder
                .setShowWhen(false)
                .setUsesChronometer(false)
        }

        return builder.build().apply {
            flags = flags or Notification.FLAG_ONGOING_EVENT or Notification.FLAG_NO_CLEAR
        }
    }

    private fun applyPromotedOngoingAndPillText(
        builder: Notification.Builder,
        shortPillText: String?,
    ) {
        try {
            Notification.Builder::class.java
                .getMethod("setRequestPromotedOngoing", Boolean::class.javaPrimitiveType)
                .invoke(builder, true)
        } catch (_: Exception) {}
        if (shortPillText != null) {
            try {
                Notification.Builder::class.java
                    .getMethod("setShortCriticalText", CharSequence::class.java)
                    .invoke(builder, shortPillText)
            } catch (_: Exception) {}
        }
    }

    private fun coloredActionLabel(text: String, color: Int): CharSequence {
        return SpannableString(text).apply {
            setSpan(ForegroundColorSpan(color), 0, length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        }
    }

    private fun controlPendingIntent(requestCode: Int, control: String): PendingIntent {
        val intent = Intent(this, PomodoroNotificationReceiver::class.java).apply {
            action = ACTION_CONTROL
            putExtra(EXTRA_CONTROL, control)
        }
        return PendingIntent.getBroadcast(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun persistQueueSettings() {
        val prefs = getSharedPreferences(PREFS_NATIVE_SYNC, MODE_PRIVATE)
        prefs.edit()
            .putString(EXTRA_QUEUE_MODES, JSONArray(state.queueModes).toString())
            .putString(EXTRA_QUEUE_DURATIONS, JSONArray(state.queueDurations).toString())
            .putInt(EXTRA_TOTAL_SESSIONS, state.totalSessions)
            .putString(EXTRA_PROGRESS_MODE, state.progressMode)
            .putBoolean(EXTRA_AUTO_START_BREAKS, state.autoStartBreaks)
            .putBoolean(EXTRA_AUTO_START_FOCUS, state.autoStartFocus)
            .putBoolean(EXTRA_SOUND_NOTIFICATION, state.soundNotification)
            .apply()
    }

    private fun persistNativeState(stopped: Boolean) {
        val prefs = getSharedPreferences(PREFS_NATIVE_SYNC, MODE_PRIVATE)
        prefs.edit()
            .putBoolean(KEY_HAS_PENDING_STATE, true)
            .putBoolean(KEY_STOPPED, stopped)
            .putBoolean(EXTRA_IS_RUNNING, state.isRunning)
            .putString(EXTRA_MODE, state.mode)
            .putString(EXTRA_MODE_LABEL, labelForMode(state.mode))
            .putInt(EXTRA_SESSION_INDEX, state.sessionIndex)
            .putInt(EXTRA_TIME_LEFT, state.timeLeftSeconds)
            .putInt(EXTRA_TOTAL_DURATION, state.totalDurationSeconds)
            .putLong(EXTRA_TARGET_END_MS, state.targetEndEpochMs)
            .apply()
    }

    private fun appendCompletedSession(mode: String, minutes: Int, completedAtMs: Long) {
        val prefs = getSharedPreferences(PREFS_NATIVE_SYNC, MODE_PRIVATE)
        val raw = prefs.getString(KEY_COMPLETED_SESSIONS, "[]") ?: "[]"
        val arr = try {
            JSONArray(raw)
        } catch (_: Exception) {
            JSONArray()
        }
        arr.put(
            JSONObject().apply {
                put("mode", mode)
                put("minutes", minutes)
                put("completedAt", completedAtMs)
            },
        )
        prefs.edit().putString(KEY_COMPLETED_SESSIONS, arr.toString()).apply()
    }

    private fun notifyDartStateChanged(stopped: Boolean = false) {
        val channel = MainActivity.activePomodoroNotificationChannel ?: return
        val completedSessions = if (MainActivity.isForeground) {
            consumeCompletedSessionsList(this)
        } else {
            emptyList()
        }
        val payload = mapOf(
            "stopped" to stopped,
            "isRunning" to state.isRunning,
            "mode" to state.mode,
            "modeLabel" to labelForMode(state.mode),
            "sessionIndex" to state.sessionIndex,
            "timeLeftSeconds" to state.timeLeftSeconds,
            "totalDurationSeconds" to state.totalDurationSeconds,
            "targetEndEpochMs" to state.targetEndEpochMs,
            "completedSessions" to completedSessions,
        )
        tickerHandler.post {
            channel.invokeMethod("onNativeStateChanged", payload)
        }
    }

    private fun syncWidgetFromState() {
        val prefs = getSharedPreferences(PomodoroWidgetContract.PREFERENCES, MODE_PRIVATE)
        val elapsed = (state.totalDurationSeconds - state.timeLeftSeconds)
            .coerceIn(0, state.totalDurationSeconds)
        prefs.edit()
            .putBoolean(PomodoroWidgetContract.KEY_IS_RUNNING, state.isRunning)
            .putInt(PomodoroWidgetContract.KEY_TIME_LEFT_SECONDS, state.timeLeftSeconds)
            .putInt(PomodoroWidgetContract.KEY_ELAPSED_SECONDS, elapsed)
            .putInt(PomodoroWidgetContract.KEY_TOTAL_DURATION_SECONDS, state.totalDurationSeconds)
            .putLong(PomodoroWidgetContract.KEY_TARGET_END_EPOCH_MS, state.targetEndEpochMs)
            .putString(PomodoroWidgetContract.KEY_MODE, state.mode)
            .putString(PomodoroWidgetContract.KEY_MODE_LABEL, labelForMode(state.mode))
            .apply()
        PomodoroWidgetProvider.updateAllWidgets(this)
    }

    private fun playCompletionChime() {
        try {
            val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            val ringtone = uri?.let { RingtoneManager.getRingtone(applicationContext, it) }
            if (ringtone != null) {
                ringtone.play()
                return
            }
        } catch (_: Exception) {}
        try {
            ToneGenerator(AudioManager.STREAM_NOTIFICATION, 85)
                .startTone(ToneGenerator.TONE_PROP_BEEP2, 350)
        } catch (_: Exception) {}
    }

    private fun segmentColorForMode(mode: String): Int {
        return when (mode) {
            "short_break", "shortBreak" -> Color.parseColor("#4CAF50")
            "long_break", "longBreak" -> Color.parseColor("#009688")
            else -> Color.parseColor("#6750A4")
        }
    }

    private fun labelForMode(mode: String): String {
        return when (mode) {
            "short_break", "shortBreak" -> "Short break"
            "long_break", "longBreak" -> "Long break"
            else -> "Focus"
        }
    }

    private fun formatDuration(totalSeconds: Int): String {
        val hours = totalSeconds / 3600
        val mins = (totalSeconds % 3600) / 60
        val secs = totalSeconds % 60
        return if (hours > 0) {
            String.format("%02d:%02d:%02d", hours, mins, secs)
        } else {
            String.format("%02d:%02d", mins, secs)
        }
    }

    companion object {
        const val CHANNEL_ID = "zeta_pomodoro_progress_v2"
        const val NOTIFICATION_ID = 4201
        const val ACTION_CANCEL = "com.abhishek.zeta.POMODORO_CANCEL"
        const val ACTION_REPOST = "com.abhishek.zeta.POMODORO_REPOST"
        const val ACTION_CONTROL = "com.abhishek.zeta.POMODORO_CONTROL_SERVICE"
        const val ACTION_POMODORO_CONTROL = "com.abhishek.zeta.POMODORO_CONTROL"
        const val EXTRA_CONTROL = "control"
        const val EXTRA_POMODORO_ROUTE = "extra_pomodoro_route"

        const val EXTRA_IS_RUNNING = "isRunning"
        const val EXTRA_MODE = "mode"
        const val EXTRA_MODE_LABEL = "modeLabel"
        const val EXTRA_TIME_LEFT = "timeLeftSeconds"
        const val EXTRA_TOTAL_DURATION = "totalDurationSeconds"
        const val EXTRA_TARGET_END_MS = "targetEndEpochMs"
        const val EXTRA_SESSION_INDEX = "sessionIndex"
        const val EXTRA_TOTAL_SESSIONS = "totalSessions"
        const val EXTRA_PROGRESS_MODE = "progressMode"
        const val EXTRA_QUEUE_MODES = "queueModes"
        const val EXTRA_QUEUE_DURATIONS = "queueDurations"
        const val EXTRA_AUTO_START_BREAKS = "autoStartBreaks"
        const val EXTRA_AUTO_START_FOCUS = "autoStartFocus"
        const val EXTRA_SOUND_NOTIFICATION = "soundNotification"

        const val PREFS_NATIVE_SYNC = "zeta_pomodoro_native_sync"
        const val KEY_HAS_PENDING_STATE = "hasPendingState"
        const val KEY_STOPPED = "stopped"
        const val KEY_COMPLETED_SESSIONS = "completedSessions"

        private const val REQ_CONTENT = 100
        private const val REQ_TOGGLE = 101
        private const val REQ_SKIP = 102
        private const val REQ_STOP = 103
        private const val REQ_REPOST = 104

        @Volatile
        internal var isServiceActive: Boolean = false

        fun getCompletedSessionsList(context: Context): List<Map<String, Any>> {
            val prefs = context.getSharedPreferences(PREFS_NATIVE_SYNC, MODE_PRIVATE)
            val raw = prefs.getString(KEY_COMPLETED_SESSIONS, "[]") ?: "[]"
            val list = mutableListOf<Map<String, Any>>()
            try {
                val arr = JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val obj = arr.getJSONObject(i)
                    list.add(
                        mapOf(
                            "mode" to obj.optString("mode", "focus"),
                            "minutes" to obj.optInt("minutes", 25),
                            "completedAt" to obj.optLong("completedAt", System.currentTimeMillis()),
                        ),
                    )
                }
            } catch (_: Exception) {}
            return list
        }

        fun clearCompletedSessionsBefore(context: Context, maxCompletedAtMs: Long) {
            val prefs = context.getSharedPreferences(PREFS_NATIVE_SYNC, MODE_PRIVATE)
            val raw = prefs.getString(KEY_COMPLETED_SESSIONS, "[]") ?: "[]"
            val remaining = JSONArray()
            try {
                val arr = JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    if (obj.optLong("completedAt", 0L) > maxCompletedAtMs) {
                        remaining.put(obj)
                    }
                }
            } catch (_: Exception) {}
            prefs.edit().putString(KEY_COMPLETED_SESSIONS, remaining.toString()).apply()
        }

        fun consumeCompletedSessionsList(context: Context): List<Map<String, Any>> {
            val list = getCompletedSessionsList(context)
            if (list.isNotEmpty()) {
                val maxCompletedAtMs = list.maxOf { (it["completedAt"] as? Number)?.toLong() ?: 0L }
                clearCompletedSessionsBefore(context, maxCompletedAtMs)
            }
            return list
        }

        fun consumePendingSync(context: Context): Map<String, Any>? {
            val prefs = context.getSharedPreferences(PREFS_NATIVE_SYNC, MODE_PRIVATE)
            val hasState = prefs.getBoolean(KEY_HAS_PENDING_STATE, false)
            val completed = consumeCompletedSessionsList(context)
            if (!hasState && completed.isEmpty()) return null
            val result = mapOf(
                "hasPendingState" to hasState,
                "stopped" to prefs.getBoolean(KEY_STOPPED, false),
                "isRunning" to prefs.getBoolean(EXTRA_IS_RUNNING, false),
                "mode" to (prefs.getString(EXTRA_MODE, "focus") ?: "focus"),
                "modeLabel" to (prefs.getString(EXTRA_MODE_LABEL, "Focus") ?: "Focus"),
                "sessionIndex" to prefs.getInt(EXTRA_SESSION_INDEX, 0),
                "timeLeftSeconds" to prefs.getInt(EXTRA_TIME_LEFT, 0),
                "totalDurationSeconds" to prefs.getInt(EXTRA_TOTAL_DURATION, 1500),
                "targetEndEpochMs" to prefs.getLong(EXTRA_TARGET_END_MS, 0L),
                "completedSessions" to completed,
            )
            prefs.edit().putBoolean(KEY_HAS_PENDING_STATE, false).apply()
            return result
        }

        internal fun syncWidgetStopped(context: Context) {
            val widgetPrefs = context.getSharedPreferences(PomodoroWidgetContract.PREFERENCES, MODE_PRIVATE)
            widgetPrefs.edit()
                .putBoolean(PomodoroWidgetContract.KEY_IS_RUNNING, false)
                .putLong(PomodoroWidgetContract.KEY_TARGET_END_EPOCH_MS, 0L)
                .apply()
            PomodoroWidgetProvider.updateAllWidgets(context)
        }

        internal fun handleStoppedWithoutService(context: Context) {
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.cancel(NOTIFICATION_ID)
            val nativePrefs = context.getSharedPreferences(PREFS_NATIVE_SYNC, MODE_PRIVATE)
            nativePrefs.edit()
                .putBoolean(KEY_HAS_PENDING_STATE, true)
                .putBoolean(KEY_STOPPED, true)
                .putBoolean(EXTRA_IS_RUNNING, false)
                .putLong(EXTRA_TARGET_END_MS, 0L)
                .apply()
            syncWidgetStopped(context)
        }

        fun dispatchWidgetControl(context: Context, widgetAction: String) {
            if (isServiceActive) {
                val control = when (widgetAction) {
                    PomodoroWidgetContract.ACTION_TOGGLE_PLAY_PAUSE -> "toggle"
                    PomodoroWidgetContract.ACTION_RESET -> "reset"
                    PomodoroWidgetContract.ACTION_SKIP_NEXT -> "skip"
                    else -> return
                }
                val intent = Intent(context, PomodoroNotificationService::class.java).apply {
                    action = ACTION_CONTROL
                    putExtra(EXTRA_CONTROL, control)
                }
                try {
                    ContextCompat.startForegroundService(context, intent)
                    return
                } catch (_: Exception) {
                    // Fall through to prefs-based update if Android 12+ blocks FGS start.
                }
            }

            val widgetPrefs = context.getSharedPreferences(
                PomodoroWidgetContract.PREFERENCES,
                MODE_PRIVATE,
            )
            val nativePrefs = context.getSharedPreferences(PREFS_NATIVE_SYNC, MODE_PRIVATE)

            var isRunning = widgetPrefs.getBoolean(PomodoroWidgetContract.KEY_IS_RUNNING, false)
            var totalDuration = widgetPrefs.getInt(PomodoroWidgetContract.KEY_TOTAL_DURATION_SECONDS, 1500)
                .coerceAtLeast(1)
            var timeLeft = widgetPrefs.getInt(PomodoroWidgetContract.KEY_TIME_LEFT_SECONDS, totalDuration)
                .coerceIn(0, totalDuration)
            var targetEnd = widgetPrefs.getLong(PomodoroWidgetContract.KEY_TARGET_END_EPOCH_MS, 0L)
            var mode = widgetPrefs.getString(PomodoroWidgetContract.KEY_MODE, "focus") ?: "focus"
            var modeLabel = widgetPrefs.getString(PomodoroWidgetContract.KEY_MODE_LABEL, "Focus") ?: "Focus"
            var sessionIndex = nativePrefs.getInt(EXTRA_SESSION_INDEX, 0)

            when (widgetAction) {
                PomodoroWidgetContract.ACTION_TOGGLE_PLAY_PAUSE -> {
                    if (isRunning) {
                        if (targetEnd > 0L) {
                            val remaining = ((targetEnd - System.currentTimeMillis() + 999L) / 1000L).toInt()
                            timeLeft = remaining.coerceIn(0, totalDuration)
                        }
                        isRunning = false
                        targetEnd = 0L
                    } else {
                        if (timeLeft <= 0) timeLeft = totalDuration
                        isRunning = true
                        targetEnd = System.currentTimeMillis() + timeLeft * 1000L
                    }
                }
                PomodoroWidgetContract.ACTION_RESET -> {
                    isRunning = false
                    timeLeft = totalDuration
                    targetEnd = 0L
                }
                PomodoroWidgetContract.ACTION_SKIP_NEXT -> {
                    isRunning = false
                    targetEnd = 0L
                    sessionIndex += 1
                    if (mode == "focus") {
                        mode = "short_break"
                        modeLabel = "Short break"
                        totalDuration = 5 * 60
                    } else {
                        mode = "focus"
                        modeLabel = "Focus"
                        totalDuration = 25 * 60
                    }
                    timeLeft = totalDuration
                }
                else -> return
            }

            val elapsed = (totalDuration - timeLeft).coerceIn(0, totalDuration)
            widgetPrefs.edit()
                .putBoolean(PomodoroWidgetContract.KEY_IS_RUNNING, isRunning)
                .putInt(PomodoroWidgetContract.KEY_TIME_LEFT_SECONDS, timeLeft)
                .putInt(PomodoroWidgetContract.KEY_ELAPSED_SECONDS, elapsed)
                .putInt(PomodoroWidgetContract.KEY_TOTAL_DURATION_SECONDS, totalDuration)
                .putLong(PomodoroWidgetContract.KEY_TARGET_END_EPOCH_MS, targetEnd)
                .putString(PomodoroWidgetContract.KEY_MODE, mode)
                .putString(PomodoroWidgetContract.KEY_MODE_LABEL, modeLabel)
                .apply()

            nativePrefs.edit()
                .putBoolean(KEY_HAS_PENDING_STATE, true)
                .putBoolean(KEY_STOPPED, false)
                .putBoolean(EXTRA_IS_RUNNING, isRunning)
                .putString(EXTRA_MODE, mode)
                .putString(EXTRA_MODE_LABEL, modeLabel)
                .putInt(EXTRA_SESSION_INDEX, sessionIndex)
                .putInt(EXTRA_TIME_LEFT, timeLeft)
                .putInt(EXTRA_TOTAL_DURATION, totalDuration)
                .putLong(EXTRA_TARGET_END_MS, targetEnd)
                .apply()

            PomodoroWidgetProvider.updateAllWidgets(context)

            if (isRunning) {
                val queueModes = ArrayList<String>().apply {
                    val rawModes = nativePrefs.getString(EXTRA_QUEUE_MODES, null)
                    if (rawModes != null) {
                        runCatching {
                            val arr = JSONArray(rawModes)
                            for (i in 0 until arr.length()) add(arr.getString(i))
                        }
                    }
                    if (isEmpty()) add(mode)
                }
                val queueDurations = ArrayList<Int>().apply {
                    val rawDurations = nativePrefs.getString(EXTRA_QUEUE_DURATIONS, null)
                    if (rawDurations != null) {
                        runCatching {
                            val arr = JSONArray(rawDurations)
                            for (i in 0 until arr.length()) add(arr.getInt(i))
                        }
                    }
                    if (isEmpty()) add(totalDuration)
                }
                val serviceIntent = Intent(context, PomodoroNotificationService::class.java).apply {
                    putExtra(EXTRA_IS_RUNNING, true)
                    putExtra(EXTRA_MODE, mode)
                    putExtra(EXTRA_TIME_LEFT, timeLeft)
                    putExtra(EXTRA_TOTAL_DURATION, totalDuration)
                    putExtra(EXTRA_TARGET_END_MS, targetEnd)
                    putExtra(EXTRA_SESSION_INDEX, sessionIndex)
                    putExtra(EXTRA_TOTAL_SESSIONS, nativePrefs.getInt(EXTRA_TOTAL_SESSIONS, 4))
                    putExtra(EXTRA_PROGRESS_MODE, nativePrefs.getString(EXTRA_PROGRESS_MODE, "session") ?: "session")
                    putStringArrayListExtra(EXTRA_QUEUE_MODES, queueModes)
                    putIntegerArrayListExtra(EXTRA_QUEUE_DURATIONS, queueDurations)
                    putExtra(EXTRA_AUTO_START_BREAKS, nativePrefs.getBoolean(EXTRA_AUTO_START_BREAKS, false))
                    putExtra(EXTRA_AUTO_START_FOCUS, nativePrefs.getBoolean(EXTRA_AUTO_START_FOCUS, false))
                    putExtra(EXTRA_SOUND_NOTIFICATION, nativePrefs.getBoolean(EXTRA_SOUND_NOTIFICATION, true))
                }
                try {
                    ContextCompat.startForegroundService(context, serviceIntent)
                } catch (_: Exception) {
                    // Android 12+ may block FGS start from a background BroadcastReceiver;
                    // widget prefs are already updated and will sync when app resumes.
                }
            }
        }
    }
}
