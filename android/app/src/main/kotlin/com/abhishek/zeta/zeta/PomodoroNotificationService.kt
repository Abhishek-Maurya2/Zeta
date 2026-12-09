package com.abhishek.zeta.zeta

import android.app.AlarmManager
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
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import androidx.annotation.RequiresApi
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

class PomodoroNotificationService : Service() {

    private var snapshot = PomodoroStateStore.Snapshot()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var completionRunnable: Runnable? = null
    private var isForegroundStarted = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
    }

    override fun onDestroy() {
        cancelCompletionTimers()
        serviceScope.cancel()
        isForegroundStarted = false
        isServiceActive = false
        super.onDestroy()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null) {
            // Sticky restart after OS process kill: restore persisted state.
            val restored = PomodoroStateStore.loadSnapshot(this)
            if (!restored.isActive || !restored.isRunning) {
                stopServiceAndClear(clearPending = false)
                return START_NOT_STICKY
            }
            snapshot = PomodoroStateStore.refreshedTiming(restored)
            isServiceActive = true
            if (snapshot.timeLeftSeconds <= 0) {
                postNotification(asForeground = true)
                onNativeSessionComplete()
            } else {
                postNotification(asForeground = true)
                val remainingMs = (snapshot.targetElapsedRealtimeMs - SystemClock.elapsedRealtime())
                    .coerceAtLeast(snapshot.timeLeftSeconds * 1000L)
                scheduleCompletionTimers(remainingMs)
            }
            return START_STICKY
        }

        when (intent.action) {
            ACTION_CANCEL -> {
                cancelCompletionTimers()
                stopServiceAndClear(clearPending = false)
                return START_NOT_STICKY
            }
            ACTION_CONTROL -> {
                val control = intent.getStringExtra(EXTRA_CONTROL)
                handleControlIntent(control, startedAsFgs = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                return if (snapshot.isActive && snapshot.isRunning) START_STICKY else START_NOT_STICKY
            }
            ACTION_WIDGET_CONTROL -> {
                val widgetAction = intent.getStringExtra(PomodoroWidgetContract.EXTRA_ACTION)
                val control = when (widgetAction) {
                    PomodoroWidgetContract.ACTION_TOGGLE_PLAY_PAUSE -> "toggle"
                    PomodoroWidgetContract.ACTION_RESET -> "reset"
                    PomodoroWidgetContract.ACTION_SKIP_NEXT -> "skip"
                    else -> null
                }
                handleControlIntent(control, startedAsFgs = true)
                return if (snapshot.isActive && snapshot.isRunning) START_STICKY else START_NOT_STICKY
            }
            ACTION_TIMER_COMPLETE -> {
                if (!snapshot.isActive) {
                    snapshot = PomodoroStateStore.loadSnapshot(this)
                }
                if (snapshot.isActive && snapshot.isRunning) {
                    postNotification(asForeground = !isForegroundStarted)
                    onNativeSessionComplete()
                } else {
                    stopServiceAndClear(clearPending = false)
                }
                return if (snapshot.isActive && snapshot.isRunning) START_STICKY else START_NOT_STICKY
            }
            ACTION_REPOST -> {
                if (!snapshot.isActive) {
                    snapshot = PomodoroStateStore.loadSnapshot(this)
                }
                if (snapshot.isActive && snapshot.isRunning) {
                    snapshot = PomodoroStateStore.refreshedTiming(snapshot)
                    postNotification(asForeground = !isForegroundStarted)
                } else {
                    stopServiceAndClear(clearPending = false)
                }
                return if (snapshot.isActive && snapshot.isRunning) START_STICKY else START_NOT_STICKY
            }
        }

        // Standard startOrUpdate from Dart
        val nowEpoch = System.currentTimeMillis()
        val nowElapsed = SystemClock.elapsedRealtime()
        val isRunning = intent.getBooleanExtra(EXTRA_IS_RUNNING, false)
        val mode = intent.getStringExtra(EXTRA_MODE) ?: "focus"
        val modeLabel = intent.getStringExtra(EXTRA_MODE_LABEL)
            ?.takeIf { it.isNotBlank() }
            ?: PomodoroStateStore.labelForMode(mode)
        val totalDuration = intent.getIntExtra(EXTRA_TOTAL_DURATION, 1).coerceAtLeast(1)
        val timeLeft = intent.getIntExtra(EXTRA_TIME_LEFT, 0).coerceIn(0, totalDuration)
        val elapsed = (totalDuration - timeLeft).coerceIn(0, totalDuration)
        val rawTargetEpoch = intent.getLongExtra(
            EXTRA_TARGET_END_MS,
            if (isRunning) nowEpoch + timeLeft * 1000L else 0L,
        )
        val remainingMs = if (isRunning) {
            if (rawTargetEpoch > nowEpoch) rawTargetEpoch - nowEpoch else timeLeft * 1000L
        } else {
            0L
        }
        val targetElapsedRealtime = if (isRunning) nowElapsed + remainingMs else 0L
        val sessionId = PomodoroStateStore.ensureSessionId(intent.getStringExtra(EXTRA_SESSION_ID))

        snapshot = PomodoroStateStore.Snapshot(
            sessionId = sessionId,
            isActive = true,
            isRunning = isRunning,
            isCountUp = intent.getBooleanExtra(EXTRA_IS_COUNT_UP, false),
            mode = mode,
            modeLabel = modeLabel,
            sessionTitle = intent.getStringExtra(EXTRA_SESSION_TITLE) ?: "",
            elapsedSeconds = elapsed,
            timeLeftSeconds = timeLeft,
            totalDurationSeconds = totalDuration,
            targetEndEpochMs = if (isRunning) rawTargetEpoch else 0L,
            targetElapsedRealtimeMs = targetElapsedRealtime,
            sessionIndex = intent.getIntExtra(EXTRA_SESSION_INDEX, 0).coerceAtLeast(0),
            totalSessions = intent.getIntExtra(EXTRA_TOTAL_SESSIONS, 1).coerceAtLeast(1),
            progressMode = intent.getStringExtra(EXTRA_PROGRESS_MODE) ?: "session",
            queueModes = intent.getStringArrayListExtra(EXTRA_QUEUE_MODES) ?: arrayListOf(mode),
            queueDurations = intent.getIntegerArrayListExtra(EXTRA_QUEUE_DURATIONS)
                ?: arrayListOf(totalDuration),
            autoStartBreaks = intent.getBooleanExtra(EXTRA_AUTO_START_BREAKS, false),
            autoStartFocus = intent.getBooleanExtra(EXTRA_AUTO_START_FOCUS, false),
            soundNotification = intent.getBooleanExtra(EXTRA_SOUND_NOTIFICATION, true),
        )
        isServiceActive = true

        val currentSnapshot = snapshot
        serviceScope.launch {
            PomodoroStateStore.saveSnapshot(
                context = applicationContext,
                snapshot = currentSnapshot,
                markPendingForDart = false,
                stopped = false,
            )
        }

        if (snapshot.isRunning) {
            postNotification(asForeground = true)
            scheduleCompletionTimers(remainingMs)
            return START_STICKY
        } else {
            cancelCompletionTimers()
            if (!isForegroundStarted) {
                // Satisfy startForegroundService() contract briefly, then detach so FGS isn't kept alive while paused.
                postNotification(asForeground = true)
            }
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_DETACH)
            isForegroundStarted = false
            postNotification(asForeground = false)
            return START_NOT_STICKY
        }
    }

    private fun handleControlIntent(control: String?, startedAsFgs: Boolean) {
        if (!snapshot.isActive) {
            snapshot = PomodoroStateStore.loadSnapshot(this)
        }
        if (control == "stop") {
            cancelCompletionTimers()
            val appContext = applicationContext
            serviceScope.launch {
                PomodoroStateStore.markStoppedWithoutService(appContext)
                PomodoroWidgetProvider.updateAllWidgets(appContext)
            }
            notifyDartStateChanged(stopped = true)
            if (startedAsFgs && !isForegroundStarted) {
                postNotification(asForeground = true)
            }
            stopServiceAndClear(clearPending = false)
            return
        }

        if (control == null) {
            if (startedAsFgs && !isForegroundStarted) {
                postNotification(asForeground = true)
            }
            stopServiceAndClear(clearPending = false)
            return
        }

        val widgetAction = when (control) {
            "toggle" -> PomodoroWidgetContract.ACTION_TOGGLE_PLAY_PAUSE
            "reset" -> PomodoroWidgetContract.ACTION_RESET
            "skip" -> PomodoroWidgetContract.ACTION_SKIP_NEXT
            else -> {
                if (startedAsFgs && !isForegroundStarted) {
                    postNotification(asForeground = true)
                }
                stopServiceAndClear(clearPending = false)
                return
            }
        }

        snapshot = PomodoroStateStore.applyControl(snapshot, widgetAction)
        isServiceActive = true

        if (snapshot.isRunning) {
            val remainingMs = (snapshot.targetElapsedRealtimeMs - SystemClock.elapsedRealtime())
                .coerceAtLeast(snapshot.timeLeftSeconds * 1000L)
            postNotification(asForeground = true)
            scheduleCompletionTimers(remainingMs)
        } else {
            cancelCompletionTimers()
            if (startedAsFgs && !isForegroundStarted) {
                postNotification(asForeground = true)
            }
            if (isForegroundStarted) {
                ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_DETACH)
                isForegroundStarted = false
            }
            postNotification(asForeground = false)
        }

        val currentSnapshot = snapshot
        val appContext = applicationContext
        serviceScope.launch {
            PomodoroStateStore.saveSnapshot(
                context = appContext,
                snapshot = currentSnapshot,
                markPendingForDart = true,
                stopped = false,
            )
            PomodoroWidgetProvider.updateAllWidgets(appContext)
        }
        notifyDartStateChanged(stopped = false)
    }

    private fun scheduleCompletionTimers(remainingMs: Long) {
        cancelCompletionTimers()
        val triggerAtElapsed = snapshot.targetElapsedRealtimeMs.takeIf { it > 0L }
            ?: (SystemClock.elapsedRealtime() + remainingMs.coerceAtLeast(50L))
        scheduleCompletionAlarm(this, triggerAtElapsed)

        val runnable = Runnable {
            if (!snapshot.isActive || !snapshot.isRunning) return@Runnable
            val nowElapsed = SystemClock.elapsedRealtime()
            if (snapshot.targetElapsedRealtimeMs > 0L && nowElapsed + 250L < snapshot.targetElapsedRealtimeMs) {
                val leftMs = (snapshot.targetElapsedRealtimeMs - nowElapsed).coerceAtLeast(50L)
                mainHandler.postDelayed(completionRunnable ?: return@Runnable, leftMs)
                return@Runnable
            }
            onNativeSessionComplete()
        }
        completionRunnable = runnable
        mainHandler.postDelayed(runnable, remainingMs.coerceAtLeast(50L))
    }

    private fun cancelCompletionTimers() {
        completionRunnable?.let { mainHandler.removeCallbacks(it) }
        completionRunnable = null
        cancelCompletionAlarm(this)
    }

    private fun onNativeSessionComplete() {
        if (!snapshot.isActive || !snapshot.isRunning) return
        cancelCompletionTimers()

        val completedSessionId = PomodoroStateStore.ensureSessionId(snapshot.sessionId)
        val completedMode = snapshot.mode
        val completedMinutes = (snapshot.totalDurationSeconds / 60).coerceAtLeast(1)
        val completedAtMs = System.currentTimeMillis()

        if (snapshot.soundNotification) {
            playCompletionChime(applicationContext, mainHandler)
        }

        val nextIndex = if (snapshot.queueModes.isNotEmpty()) {
            (snapshot.sessionIndex + 1) % snapshot.queueModes.size
        } else {
            0
        }
        val nextMode = snapshot.queueModes.getOrElse(nextIndex) { "focus" }
        val shouldAutoStart = if (nextMode == "focus") {
            snapshot.autoStartFocus
        } else {
            snapshot.autoStartBreaks
        }

        snapshot = PomodoroStateStore.advanceQueueSnapshot(
            snapshot = snapshot,
            autoStart = shouldAutoStart,
        )

        if (snapshot.isRunning) {
            val remainingMs = (snapshot.targetElapsedRealtimeMs - SystemClock.elapsedRealtime())
                .coerceAtLeast(snapshot.timeLeftSeconds * 1000L)
            postNotification(asForeground = !isForegroundStarted)
            scheduleCompletionTimers(remainingMs)
        } else {
            if (isForegroundStarted) {
                ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_DETACH)
                isForegroundStarted = false
            }
            postNotification(asForeground = false)
        }

        val currentSnapshot = snapshot
        val appContext = applicationContext
        serviceScope.launch {
            PomodoroStateStore.appendCompletedSession(
                context = appContext,
                sessionId = completedSessionId,
                mode = completedMode,
                minutes = completedMinutes,
                completedAtMs = completedAtMs,
            )
            PomodoroStateStore.saveSnapshot(
                context = appContext,
                snapshot = currentSnapshot,
                markPendingForDart = true,
                stopped = false,
            )
            PomodoroWidgetProvider.updateAllWidgets(appContext)
            if (!MainActivity.isForeground || MainActivity.activePomodoroNotificationChannel == null) {
                BackgroundSyncWorker.enqueue(appContext)
            }
        }
        notifyDartStateChanged(stopped = false)
    }

    private fun stopServiceAndClear(clearPending: Boolean) {
        cancelCompletionTimers()
        snapshot = snapshot.copy(isActive = false, isRunning = false)
        isForegroundStarted = false
        isServiceActive = false
        if (clearPending) {
            val appContext = applicationContext
            serviceScope.launch {
                PomodoroStateStore.nativePrefs(appContext).edit().clear().commit()
            }
        }
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.cancel(NOTIFICATION_ID)
        stopSelf()
    }

    private fun postNotification(asForeground: Boolean) {
        val notification = buildProgressNotification(this, snapshot)
        if (asForeground) {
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
        ensureNotificationChannel(this)
    }

    private fun notifyDartStateChanged(stopped: Boolean = false) {
        val channel = MainActivity.activePomodoroNotificationChannel ?: return
        if (!MainActivity.isForeground) return
        val currentSnapshot = snapshot
        serviceScope.launch {
            val completedSessions = PomodoroStateStore.getCompletedSessionsList(applicationContext)
            val payload = mapOf(
                "stopped" to stopped,
                "sessionId" to currentSnapshot.sessionId,
                "isRunning" to currentSnapshot.isRunning,
                "isCountUp" to currentSnapshot.isCountUp,
                "mode" to currentSnapshot.mode,
                "modeLabel" to currentSnapshot.modeLabel,
                "sessionTitle" to currentSnapshot.sessionTitle,
                "sessionIndex" to currentSnapshot.sessionIndex,
                "timeLeftSeconds" to currentSnapshot.timeLeftSeconds,
                "elapsedSeconds" to currentSnapshot.elapsedSeconds,
                "totalDurationSeconds" to currentSnapshot.totalDurationSeconds,
                "targetEndEpochMs" to currentSnapshot.targetEndEpochMs,
                "completedSessions" to completedSessions,
            )
            mainHandler.post {
                channel.invokeMethod("onNativeStateChanged", payload)
            }
        }
    }

    companion object {
        const val CHANNEL_ID = "zeta_pomodoro_progress_v2"
        const val NOTIFICATION_ID = 4201
        const val ACTION_CANCEL = "com.abhishek.zeta.POMODORO_CANCEL"
        const val ACTION_REPOST = "com.abhishek.zeta.POMODORO_REPOST"
        const val ACTION_CONTROL = "com.abhishek.zeta.POMODORO_CONTROL_SERVICE"
        const val ACTION_WIDGET_CONTROL = "com.abhishek.zeta.POMODORO_WIDGET_CONTROL_SERVICE"
        const val ACTION_TIMER_COMPLETE = "com.abhishek.zeta.POMODORO_TIMER_COMPLETE"
        const val ACTION_POMODORO_CONTROL = "com.abhishek.zeta.POMODORO_CONTROL"
        const val EXTRA_CONTROL = "control"
        const val EXTRA_POMODORO_ROUTE = "extra_pomodoro_route"

        const val EXTRA_SESSION_ID = "sessionId"
        const val EXTRA_IS_RUNNING = "isRunning"
        const val EXTRA_IS_COUNT_UP = "isCountUp"
        const val EXTRA_MODE = "mode"
        const val EXTRA_MODE_LABEL = "modeLabel"
        const val EXTRA_SESSION_TITLE = "sessionTitle"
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

        const val PREFS_NATIVE_SYNC = PomodoroStateStore.PREFS_NATIVE_SYNC
        const val KEY_HAS_PENDING_STATE = PomodoroStateStore.KEY_HAS_PENDING_STATE
        const val KEY_STOPPED = PomodoroStateStore.KEY_STOPPED
        const val KEY_COMPLETED_SESSIONS = PomodoroStateStore.KEY_COMPLETED_SESSIONS

        private const val REQ_CONTENT = 100
        private const val REQ_TOGGLE = 101
        private const val REQ_SKIP = 102
        private const val REQ_STOP = 103
        private const val REQ_REPOST = 104
        private const val REQ_ALARM_COMPLETE = 105

        @Volatile
        internal var isServiceActive: Boolean = false

        fun getCompletedSessionsList(context: Context): List<Map<String, Any>> =
            PomodoroStateStore.getCompletedSessionsList(context)

        fun ackCompletedSessions(context: Context, sessionIds: Collection<String>): Boolean =
            PomodoroStateStore.ackCompletedSessions(context, sessionIds)

        fun consumePendingSync(context: Context): Map<String, Any>? =
            PomodoroStateStore.consumePendingSync(context)

        internal fun ensureNotificationChannel(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                if (manager.getNotificationChannel(CHANNEL_ID) == null) {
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

        internal fun scheduleCompletionAlarm(context: Context, triggerAtElapsedRealtimeMs: Long) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val pendingIntent = alarmPendingIntent(context)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && !alarmManager.canScheduleExactAlarms()) {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    triggerAtElapsedRealtimeMs,
                    pendingIntent,
                )
            } else {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    triggerAtElapsedRealtimeMs,
                    pendingIntent,
                )
            }
        }

        internal fun cancelCompletionAlarm(context: Context) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            alarmManager.cancel(alarmPendingIntent(context))
        }

        private fun alarmPendingIntent(context: Context): PendingIntent {
            val intent = Intent(context, PomodoroNotificationReceiver::class.java).apply {
                action = ACTION_TIMER_COMPLETE
                data = Uri.parse("zeta://pomodoro-notif/alarm-complete")
            }
            return PendingIntent.getBroadcast(
                context,
                REQ_ALARM_COMPLETE,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        internal fun playCompletionChime(
            context: Context,
            handler: Handler = Handler(Looper.getMainLooper()),
        ) {
            try {
                val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
                    ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                val ringtone = uri?.let { RingtoneManager.getRingtone(context.applicationContext, it) }
                if (ringtone != null) {
                    ringtone.play()
                    return
                }
            } catch (_: Exception) {}
            var toneGen: ToneGenerator? = null
            try {
                toneGen = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 85)
                toneGen.startTone(ToneGenerator.TONE_PROP_BEEP2, 350)
            } catch (_: Exception) {
            } finally {
                if (toneGen != null) {
                    handler.postDelayed({ runCatching { toneGen.release() } }, 450L)
                }
            }
        }

        internal fun handleStoppedWithoutService(context: Context) {
            cancelCompletionAlarm(context)
            val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.cancel(NOTIFICATION_ID)
            PomodoroStateStore.markStoppedWithoutService(context)
            PomodoroWidgetProvider.updateAllWidgets(context)
        }

        /**
         * Updates Pomodoro state from widget or receiver when the service is not active
         * (or as fallback if FGS start is blocked).
         */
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
                    data = Uri.parse("zeta://pomodoro-notif/control/$control")
                }
                try {
                    ContextCompat.startForegroundService(context, intent)
                    return
                } catch (_: Exception) {
                    // Fall through to store-based update if Android 12+ blocks FGS start.
                }
            }

            val current = PomodoroStateStore.loadSnapshot(context)
            val updated = PomodoroStateStore.applyControl(current, widgetAction)
            PomodoroStateStore.saveSnapshot(
                context = context,
                snapshot = updated,
                markPendingForDart = true,
                stopped = false,
            )
            PomodoroWidgetProvider.updateAllWidgets(context)

            if (updated.isRunning) {
                val remainingMs = (updated.targetElapsedRealtimeMs - SystemClock.elapsedRealtime())
                    .coerceAtLeast(updated.timeLeftSeconds * 1000L)
                scheduleCompletionAlarm(context, SystemClock.elapsedRealtime() + remainingMs)
                val serviceIntent = Intent(context, PomodoroNotificationService::class.java).apply {
                    putExtra(EXTRA_SESSION_ID, updated.sessionId)
                    putExtra(EXTRA_IS_RUNNING, true)
                    putExtra(EXTRA_IS_COUNT_UP, updated.isCountUp)
                    putExtra(EXTRA_MODE, updated.mode)
                    putExtra(EXTRA_MODE_LABEL, updated.modeLabel)
                    putExtra(EXTRA_SESSION_TITLE, updated.sessionTitle)
                    putExtra(EXTRA_TIME_LEFT, updated.timeLeftSeconds)
                    putExtra(EXTRA_TOTAL_DURATION, updated.totalDurationSeconds)
                    putExtra(EXTRA_TARGET_END_MS, updated.targetEndEpochMs)
                    putExtra(EXTRA_SESSION_INDEX, updated.sessionIndex)
                    putExtra(EXTRA_TOTAL_SESSIONS, updated.totalSessions)
                    putExtra(EXTRA_PROGRESS_MODE, updated.progressMode)
                    putStringArrayListExtra(EXTRA_QUEUE_MODES, ArrayList(updated.queueModes))
                    putIntegerArrayListExtra(EXTRA_QUEUE_DURATIONS, ArrayList(updated.queueDurations))
                    putExtra(EXTRA_AUTO_START_BREAKS, updated.autoStartBreaks)
                    putExtra(EXTRA_AUTO_START_FOCUS, updated.autoStartFocus)
                    putExtra(EXTRA_SOUND_NOTIFICATION, updated.soundNotification)
                }
                try {
                    ContextCompat.startForegroundService(context, serviceIntent)
                } catch (_: Exception) {
                    // Post non-FGS notification fallback so user still sees updated timer.
                    ensureNotificationChannel(context)
                    val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    nm.notify(NOTIFICATION_ID, buildProgressNotification(context, updated))
                }
            } else {
                cancelCompletionAlarm(context)
                ensureNotificationChannel(context)
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                nm.notify(NOTIFICATION_ID, buildProgressNotification(context, updated))
            }
        }

        internal fun buildProgressNotification(
            context: Context,
            snapshot: PomodoroStateStore.Snapshot,
        ): Notification {
            val elapsedInSession = snapshot.elapsedSeconds.coerceIn(0, snapshot.totalDurationSeconds)
            val displaySeconds = if (snapshot.isCountUp) elapsedInSession else snapshot.timeLeftSeconds
            val formattedTime = formatDuration(displaySeconds)
            val modeLabel = snapshot.modeLabel.ifBlank { PomodoroStateStore.labelForMode(snapshot.mode) }
            val statusText = if (snapshot.isRunning) formattedTime else "$formattedTime • Paused"
            val title = "$modeLabel • $statusText"
            val sessionCounter = "Session ${snapshot.sessionIndex + 1} of ${snapshot.totalSessions.coerceAtLeast(1)}"
            val subtitle = if (snapshot.sessionTitle.isNotBlank()) {
                "${snapshot.sessionTitle} • $sessionCounter"
            } else {
                sessionCounter
            }

            val contentIntent = PendingIntent.getActivity(
                context,
                REQ_CONTENT,
                Intent(context, MainActivity::class.java).apply {
                    flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                    putExtra(EXTRA_POMODORO_ROUTE, "pomodoro")
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val toggleLabel = if (snapshot.isRunning) "Pause" else "Resume"
            val skipLabel = "Skip"
            val stopLabel = "Stop"

            val toggleActionIntent = serviceControlPendingIntent(context, REQ_TOGGLE, "toggle")
            val skipActionIntent = serviceControlPendingIntent(context, REQ_SKIP, "skip")
            val stopActionIntent = broadcastControlPendingIntent(context, REQ_STOP, "stop")

            val deleteIntent = PendingIntent.getBroadcast(
                context,
                REQ_REPOST,
                Intent(context, PomodoroNotificationReceiver::class.java).apply {
                    action = ACTION_REPOST
                    data = Uri.parse("zeta://pomodoro-notif/repost")
                },
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val nowEpoch = System.currentTimeMillis()
            val chronometerWhen = if (snapshot.isCountUp) {
                nowEpoch - elapsedInSession * 1000L
            } else {
                snapshot.targetEndEpochMs
            }

            if (Build.VERSION.SDK_INT >= 36) {
                return buildApi36ProgressNotification(
                    context = context,
                    snapshot = snapshot,
                    title = title,
                    subtitle = subtitle,
                    shortPillText = if (snapshot.isRunning) null else "Paused",
                    elapsedInSession = elapsedInSession,
                    chronometerWhen = chronometerWhen,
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
                if (snapshot.progressMode == "queue" && snapshot.queueDurations.isNotEmpty()) {
                    val totalQueueSeconds = snapshot.queueDurations.sum().coerceAtLeast(1)
                    val completedBefore = snapshot.queueDurations.take(snapshot.sessionIndex).sum()
                    totalQueueSeconds to (completedBefore + elapsedInSession).coerceIn(0, totalQueueSeconds)
                } else {
                    snapshot.totalDurationSeconds to elapsedInSession
                }

            val builder = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_pomodoro)
                .setColor(segmentColorForMode(snapshot.mode))
                .setContentTitle(title)
                .setContentText(subtitle)
                .setContentIntent(contentIntent)
                .setDeleteIntent(deleteIntent)
                .setOngoing(snapshot.isRunning)
                .setAutoCancel(false)
                .setOnlyAlertOnce(true)
                .setSilent(true)
                .setCategory(NotificationCompat.CATEGORY_PROGRESS)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setProgress(progressMax, progressValue, false)
                .addAction(0, toggleLabel, toggleActionIntent)
                .addAction(0, skipLabel, skipActionIntent)

            if (!snapshot.isRunning) {
                builder.addAction(0, stopLabel, stopActionIntent)
            }

            if (snapshot.isRunning && chronometerWhen > 0L) {
                builder
                    .setUsesChronometer(true)
                    .setChronometerCountDown(!snapshot.isCountUp)
                    .setWhen(chronometerWhen)
            } else {
                builder.setUsesChronometer(false)
            }

            return builder.build().apply {
                if (snapshot.isRunning) {
                    flags = flags or Notification.FLAG_ONGOING_EVENT or Notification.FLAG_NO_CLEAR
                }
            }
        }

        @RequiresApi(36)
        private fun buildApi36ProgressNotification(
            context: Context,
            snapshot: PomodoroStateStore.Snapshot,
            title: String,
            subtitle: String,
            shortPillText: String?,
            elapsedInSession: Int,
            chronometerWhen: Long,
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

            if (snapshot.progressMode == "queue" && snapshot.queueDurations.isNotEmpty()) {
                val segments = snapshot.queueDurations.mapIndexed { idx, duration ->
                    val segMode = snapshot.queueModes.getOrElse(idx) { snapshot.mode }
                    Notification.ProgressStyle.Segment(duration.coerceAtLeast(1))
                        .setColor(segmentColorForMode(segMode))
                }
                val completedBefore = snapshot.queueDurations.take(snapshot.sessionIndex).sum()
                val totalProgress = (completedBefore + elapsedInSession).coerceAtLeast(0)
                progressStyle
                    .setProgressSegments(segments)
                    .setProgress(totalProgress)
            } else {
                val segment = Notification.ProgressStyle.Segment(snapshot.totalDurationSeconds.coerceAtLeast(1))
                    .setColor(segmentColorForMode(snapshot.mode))
                progressStyle
                    .setProgressSegments(listOf(segment))
                    .setProgress(elapsedInSession)
            }

            val canPromote = canPostPromotedNotificationsCompat(context)
            val extras = Bundle().apply {
                if (canPromote) {
                    putBoolean("android.requestPromotedOngoing", true)
                }
                if (shortPillText != null) {
                    putCharSequence("android.shortCriticalText", shortPillText)
                }
            }

            val builder = Notification.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_pomodoro)
                .setColor(segmentColorForMode(snapshot.mode))
                .setContentTitle(title)
                .setContentText(subtitle)
                .setContentIntent(contentIntent)
                .setDeleteIntent(deleteIntent)
                .setOngoing(snapshot.isRunning)
                .setAutoCancel(false)
                .setOnlyAlertOnce(true)
                .setCategory(Notification.CATEGORY_PROGRESS)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setStyle(progressStyle)
                .addExtras(extras)
                .addAction(Notification.Action.Builder(null, toggleLabel, toggleActionIntent).build())
                .addAction(Notification.Action.Builder(null, skipLabel, skipActionIntent).build())

            if (!snapshot.isRunning) {
                builder.addAction(Notification.Action.Builder(null, stopLabel, stopActionIntent).build())
            }

            if (canPromote) {
                applyPromotedOngoingAndPillText(builder, shortPillText)
            }

            if (snapshot.isRunning && chronometerWhen > 0L) {
                builder
                    .setShowWhen(true)
                    .setUsesChronometer(true)
                    .setChronometerCountDown(!snapshot.isCountUp)
                    .setWhen(chronometerWhen)
            } else {
                builder
                    .setShowWhen(false)
                    .setUsesChronometer(false)
            }

            return builder.build().apply {
                if (snapshot.isRunning) {
                    flags = flags or Notification.FLAG_ONGOING_EVENT or Notification.FLAG_NO_CLEAR
                }
            }
        }

        private fun canPostPromotedNotificationsCompat(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < 36) return false
            return try {
                val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                NotificationManager::class.java
                    .getMethod("canPostPromotedNotifications")
                    .invoke(manager) as? Boolean ?: false
            } catch (_: Exception) {
                false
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

        private fun serviceControlPendingIntent(
            context: Context,
            requestCode: Int,
            control: String,
        ): PendingIntent {
            val intent = Intent(context, PomodoroNotificationService::class.java).apply {
                action = ACTION_CONTROL
                data = Uri.parse("zeta://pomodoro-notif/control/$control")
                putExtra(EXTRA_CONTROL, control)
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                PendingIntent.getForegroundService(context, requestCode, intent, flags)
            } else {
                PendingIntent.getService(context, requestCode, intent, flags)
            }
        }

        private fun broadcastControlPendingIntent(
            context: Context,
            requestCode: Int,
            control: String,
        ): PendingIntent {
            val intent = Intent(context, PomodoroNotificationReceiver::class.java).apply {
                action = ACTION_CONTROL
                data = Uri.parse("zeta://pomodoro-notif/control/$control")
                putExtra(EXTRA_CONTROL, control)
            }
            return PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun segmentColorForMode(mode: String): Int {
            return when (mode) {
                "short_break", "shortBreak" -> Color.parseColor("#4CAF50")
                "long_break", "longBreak" -> Color.parseColor("#009688")
                else -> Color.parseColor("#6750A4")
            }
        }

        private fun formatDuration(totalSeconds: Int): String {
            val clamped = totalSeconds.coerceAtLeast(0)
            val hours = clamped / 3600
            val mins = (clamped % 3600) / 60
            val secs = clamped % 60
            return if (hours > 0) {
                String.format("%02d:%02d:%02d", hours, mins, secs)
            } else {
                String.format("%02d:%02d", mins, secs)
            }
        }
    }
}
