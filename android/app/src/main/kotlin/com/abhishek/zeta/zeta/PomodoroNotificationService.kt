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
import android.os.Build
import android.os.IBinder
import androidx.annotation.RequiresApi
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat

class PomodoroNotificationService : Service() {

    private var lastIntent: Intent? = null
    private val timeoutHandler = android.os.Handler(android.os.Looper.getMainLooper())
    private var timeoutRunnable: Runnable? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
    }

    override fun onDestroy() {
        cancelTimeout()
        super.onDestroy()
    }

    private fun cancelTimeout() {
        timeoutRunnable?.let { timeoutHandler.removeCallbacks(it) }
        timeoutRunnable = null
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null || intent.action == ACTION_CANCEL) {
            cancelTimeout()
            lastIntent = null
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }

        if (intent.action == ACTION_CONTROL) {
            val control = intent.getStringExtra(EXTRA_CONTROL)
            if (control != null) {
                timeoutHandler.post {
                    MainActivity.activePomodoroNotificationChannel?.invokeMethod(
                        "onNotificationAction",
                        control,
                    )
                }
                if (control == "stop") {
                    cancelTimeout()
                    lastIntent = null
                    ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
                    stopSelf()
                }
            }
            return START_NOT_STICKY
        }

        val effectiveIntent = if (intent.action == ACTION_REPOST) {
            lastIntent ?: return START_NOT_STICKY
        } else {
            lastIntent = Intent(intent)
            intent
        }

        val isRunning = effectiveIntent.getBooleanExtra(EXTRA_IS_RUNNING, false)
        val mode = effectiveIntent.getStringExtra(EXTRA_MODE) ?: "focus"
        val modeLabel = effectiveIntent.getStringExtra(EXTRA_MODE_LABEL) ?: "Focus"
        val timeLeftSeconds = effectiveIntent.getIntExtra(EXTRA_TIME_LEFT, 0).coerceAtLeast(0)
        val totalDurationSeconds = effectiveIntent.getIntExtra(EXTRA_TOTAL_DURATION, 1).coerceAtLeast(1)
        val sessionIndex = effectiveIntent.getIntExtra(EXTRA_SESSION_INDEX, 0).coerceAtLeast(0)
        val totalSessions = effectiveIntent.getIntExtra(EXTRA_TOTAL_SESSIONS, 1).coerceAtLeast(1)
        val progressMode = effectiveIntent.getStringExtra(EXTRA_PROGRESS_MODE) ?: "session"
        val queueModes = effectiveIntent.getStringArrayListExtra(EXTRA_QUEUE_MODES) ?: arrayListOf(mode)
        val queueDurations = effectiveIntent.getIntegerArrayListExtra(EXTRA_QUEUE_DURATIONS)
            ?: arrayListOf(totalDurationSeconds)

        val notification = buildNotification(
            isRunning = isRunning,
            mode = mode,
            modeLabel = modeLabel,
            timeLeftSeconds = timeLeftSeconds,
            totalDurationSeconds = totalDurationSeconds,
            sessionIndex = sessionIndex,
            totalSessions = totalSessions,
            progressMode = progressMode,
            queueModes = queueModes,
            queueDurations = queueDurations,
        )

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

        cancelTimeout()
        if (isRunning && timeLeftSeconds > 0) {
            val runnable = Runnable {
                MainActivity.activePomodoroNotificationChannel?.invokeMethod(
                    "onSessionTimeout",
                    null,
                )
            }
            timeoutRunnable = runnable
            timeoutHandler.postDelayed(runnable, timeLeftSeconds * 1000L)
        }

        return START_NOT_STICKY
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

    private fun buildNotification(
        isRunning: Boolean,
        mode: String,
        modeLabel: String,
        timeLeftSeconds: Int,
        totalDurationSeconds: Int,
        sessionIndex: Int,
        totalSessions: Int,
        progressMode: String,
        queueModes: List<String>,
        queueDurations: List<Int>,
    ): Notification {
        val elapsedInSession = (totalDurationSeconds - timeLeftSeconds).coerceIn(0, totalDurationSeconds)
        val formattedTime = formatDuration(timeLeftSeconds)
        val statusText = if (isRunning) formattedTime else "$formattedTime • Paused"
        val title = "$modeLabel • $statusText"
        val subtitle = "Session ${sessionIndex + 1} of $totalSessions"

        val contentIntent = PendingIntent.getActivity(
            this,
            REQ_CONTENT,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(EXTRA_POMODORO_ROUTE, "pomodoro")
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val toggleLabel = if (isRunning) "Pause" else "Resume"
        val toggleActionIntent = controlPendingIntent(REQ_TOGGLE, "toggle")
        val skipActionIntent = controlPendingIntent(REQ_SKIP, "skip")
        val stopActionIntent = controlPendingIntent(REQ_STOP, "stop")
        val deleteIntent = PendingIntent.getService(
            this,
            REQ_REPOST,
            Intent(this, PomodoroNotificationService::class.java).apply {
                action = ACTION_REPOST
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        if (Build.VERSION.SDK_INT >= 36) {
            return buildApi36ProgressNotification(
                title = title,
                subtitle = subtitle,
                shortPillText = if (isRunning) null else "Paused",
                isRunning = isRunning,
                mode = mode,
                timeLeftSeconds = timeLeftSeconds,
                totalDurationSeconds = totalDurationSeconds,
                elapsedInSession = elapsedInSession,
                sessionIndex = sessionIndex,
                progressMode = progressMode,
                queueModes = queueModes,
                queueDurations = queueDurations,
                contentIntent = contentIntent,
                deleteIntent = deleteIntent,
                toggleLabel = toggleLabel,
                toggleActionIntent = toggleActionIntent,
                skipActionIntent = skipActionIntent,
                stopActionIntent = stopActionIntent,
            )
        }

        val (progressMax, progressValue) = if (progressMode == "queue" && queueDurations.isNotEmpty()) {
            val totalQueueSeconds = queueDurations.sum().coerceAtLeast(1)
            val completedBefore = queueDurations.take(sessionIndex).sum()
            totalQueueSeconds to (completedBefore + elapsedInSession).coerceIn(0, totalQueueSeconds)
        } else {
            totalDurationSeconds to elapsedInSession
        }

        val toggleIcon = if (isRunning) {
            android.R.drawable.ic_media_pause
        } else {
            android.R.drawable.ic_media_play
        }

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_pomodoro)
            .setColor(segmentColorForMode(mode))
            .setColorized(true)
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
            .addAction(toggleIcon, toggleLabel, toggleActionIntent)
            .addAction(android.R.drawable.ic_media_next, "Skip", skipActionIntent)

        if (!isRunning) {
            builder.addAction(android.R.drawable.ic_menu_close_clear_cancel, "Stop", stopActionIntent)
        }

        if (isRunning && timeLeftSeconds > 0) {
            builder
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setWhen(System.currentTimeMillis() + timeLeftSeconds * 1000L)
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
        isRunning: Boolean,
        mode: String,
        timeLeftSeconds: Int,
        totalDurationSeconds: Int,
        elapsedInSession: Int,
        sessionIndex: Int,
        progressMode: String,
        queueModes: List<String>,
        queueDurations: List<Int>,
        contentIntent: PendingIntent,
        deleteIntent: PendingIntent,
        toggleLabel: String,
        toggleActionIntent: PendingIntent,
        skipActionIntent: PendingIntent,
        stopActionIntent: PendingIntent,
    ): Notification {
        val progressStyle = Notification.ProgressStyle()
            .setStyledByProgress(true)

        if (progressMode == "queue" && queueDurations.isNotEmpty()) {
            val segments = queueDurations.mapIndexed { idx, duration ->
                val segMode = queueModes.getOrElse(idx) { mode }
                Notification.ProgressStyle.Segment(duration.coerceAtLeast(1))
                    .setColor(segmentColorForMode(segMode))
            }
            val completedBefore = queueDurations.take(sessionIndex).sum()
            val totalProgress = (completedBefore + elapsedInSession).coerceAtLeast(0)
            progressStyle
                .setProgressSegments(segments)
                .setProgress(totalProgress)
        } else {
            val segment = Notification.ProgressStyle.Segment(totalDurationSeconds.coerceAtLeast(1))
                .setColor(segmentColorForMode(mode))
            progressStyle
                .setProgressSegments(listOf(segment))
                .setProgress(elapsedInSession)
        }

        val extras = android.os.Bundle().apply {
            putBoolean("android.requestPromotedOngoing", true)
            if (shortPillText != null) {
                putCharSequence("android.shortCriticalText", shortPillText)
            }
        }

        val toggleIcon = android.graphics.drawable.Icon.createWithResource(
            this,
            if (isRunning) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
        )
        val skipIcon = android.graphics.drawable.Icon.createWithResource(
            this,
            android.R.drawable.ic_media_next,
        )
        val stopIcon = android.graphics.drawable.Icon.createWithResource(
            this,
            android.R.drawable.ic_menu_close_clear_cancel,
        )

        val builder = Notification.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_pomodoro)
            .setColor(segmentColorForMode(mode))
            .setColorized(true)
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
            .addAction(Notification.Action.Builder(toggleIcon, toggleLabel, toggleActionIntent).build())
            .addAction(Notification.Action.Builder(skipIcon, "Skip", skipActionIntent).build())

        if (!isRunning) {
            builder.addAction(Notification.Action.Builder(stopIcon, "Stop", stopActionIntent).build())
        }

        applyPromotedOngoingAndPillText(builder, shortPillText)

        if (isRunning && timeLeftSeconds > 0) {
            builder
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setWhen(System.currentTimeMillis() + timeLeftSeconds * 1000L)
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

    private fun segmentColorForMode(mode: String): Int {
        return when (mode) {
            "short_break", "shortBreak" -> Color.parseColor("#4CAF50")
            "long_break", "longBreak" -> Color.parseColor("#009688")
            else -> Color.parseColor("#6750A4")
        }
    }

    private fun controlPendingIntent(requestCode: Int, control: String): PendingIntent {
        val intent = Intent(this, PomodoroNotificationService::class.java).apply {
            action = ACTION_CONTROL
            putExtra(EXTRA_CONTROL, control)
        }
        return PendingIntent.getService(
            this,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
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
        const val EXTRA_SESSION_INDEX = "sessionIndex"
        const val EXTRA_TOTAL_SESSIONS = "totalSessions"
        const val EXTRA_PROGRESS_MODE = "progressMode"
        const val EXTRA_QUEUE_MODES = "queueModes"
        const val EXTRA_QUEUE_DURATIONS = "queueDurations"

        private const val REQ_CONTENT = 100
        private const val REQ_TOGGLE = 101
        private const val REQ_SKIP = 102
        private const val REQ_STOP = 103
        private const val REQ_REPOST = 104
    }
}
