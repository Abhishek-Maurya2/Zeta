package com.abhishek.zeta.zeta

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Manifest-registered receiver for Pomodoro notification broadcasts:
 * - `ACTION_TIMER_COMPLETE` from `AlarmManager` (Doze-proof completion)
 * - `ACTION_REPOST` when a notification is swiped away
 * - `ACTION_CONTROL` / `ACTION_CANCEL` fallback handling
 *
 * Uses `goAsync()` + [Dispatchers.IO] so [PomodoroStateStore] `.commit()` calls
 * never block the main thread.
 */
class PomodoroNotificationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        val appContext = context.applicationContext
        val pendingResult = goAsync()

        receiverScope.launch {
            try {
                when (action) {
                    PomodoroNotificationService.ACTION_TIMER_COMPLETE -> {
                        handleTimerComplete(appContext)
                    }
                    PomodoroNotificationService.ACTION_REPOST -> {
                        val snapshot = PomodoroStateStore.loadSnapshot(appContext)
                        if (snapshot.isActive && snapshot.isRunning) {
                            val refreshed = PomodoroStateStore.refreshedTiming(snapshot)
                            PomodoroNotificationService.ensureNotificationChannel(appContext)
                            val nm = appContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                            nm.notify(
                                PomodoroNotificationService.NOTIFICATION_ID,
                                PomodoroNotificationService.buildProgressNotification(appContext, refreshed),
                            )
                        } else {
                            PomodoroNotificationService.handleStoppedWithoutService(appContext)
                        }
                    }
                    PomodoroNotificationService.ACTION_CANCEL -> {
                        PomodoroNotificationService.handleStoppedWithoutService(appContext)
                    }
                    PomodoroNotificationService.ACTION_CONTROL -> {
                        when (intent.getStringExtra(PomodoroNotificationService.EXTRA_CONTROL)) {
                            "stop" -> PomodoroNotificationService.handleStoppedWithoutService(appContext)
                            "toggle" -> PomodoroNotificationService.dispatchWidgetControl(
                                appContext,
                                PomodoroWidgetContract.ACTION_TOGGLE_PLAY_PAUSE,
                            )
                            "reset" -> PomodoroNotificationService.dispatchWidgetControl(
                                appContext,
                                PomodoroWidgetContract.ACTION_RESET,
                            )
                            "skip" -> PomodoroNotificationService.dispatchWidgetControl(
                                appContext,
                                PomodoroWidgetContract.ACTION_SKIP_NEXT,
                            )
                        }
                    }
                }
            } finally {
                pendingResult.finish()
            }
        }
    }

    private fun handleTimerComplete(appContext: Context) {
        val snapshot = PomodoroStateStore.loadSnapshot(appContext)
        if (!snapshot.isActive || !snapshot.isRunning) return

        if (PomodoroNotificationService.isServiceActive) {
            val serviceIntent = Intent(appContext, PomodoroNotificationService::class.java).apply {
                action = PomodoroNotificationService.ACTION_TIMER_COMPLETE
            }
            try {
                ContextCompat.startForegroundService(appContext, serviceIntent)
                return
            } catch (_: Exception) {
                // Fall through to direct completion if FGS start is blocked in Doze.
            }
        }

        // Complete directly in receiver when service is inactive or FGS start is restricted.
        val completedSessionId = PomodoroStateStore.ensureSessionId(snapshot.sessionId)
        val completedMinutes = (snapshot.totalDurationSeconds / 60).coerceAtLeast(1)
        val completedAtMs = System.currentTimeMillis()

        if (snapshot.soundNotification) {
            PomodoroNotificationService.playCompletionChime(appContext)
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

        val nextSnapshot = PomodoroStateStore.advanceQueueSnapshot(
            snapshot = snapshot,
            autoStart = shouldAutoStart,
        )
        PomodoroStateStore.appendCompletedSession(
            context = appContext,
            sessionId = completedSessionId,
            mode = snapshot.mode,
            minutes = completedMinutes,
            completedAtMs = completedAtMs,
        )
        PomodoroStateStore.saveSnapshot(
            context = appContext,
            snapshot = nextSnapshot,
            markPendingForDart = true,
            stopped = false,
        )
        PomodoroWidgetProvider.updateAllWidgets(appContext)

        PomodoroNotificationService.ensureNotificationChannel(appContext)
        val nm = appContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(
            PomodoroNotificationService.NOTIFICATION_ID,
            PomodoroNotificationService.buildProgressNotification(appContext, nextSnapshot),
        )
        if (nextSnapshot.isRunning && nextSnapshot.targetElapsedRealtimeMs > 0L) {
            PomodoroNotificationService.scheduleCompletionAlarm(
                appContext,
                nextSnapshot.targetElapsedRealtimeMs,
            )
        }
        if (!MainActivity.isForeground || MainActivity.activePomodoroNotificationChannel == null) {
            BackgroundSyncWorker.enqueue(appContext)
        }
    }

    companion object {
        private val receiverScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    }
}
