package com.abhishek.zeta.zeta

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import androidx.core.content.ContextCompat

/**
 * Manifest-registered receiver so SystemUI notification action PendingIntents
 * reliably wake [PomodoroNotificationService] even when Zeta is backgrounded.
 */
class PomodoroNotificationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (PomodoroNotificationService.isServiceActive) {
            val serviceIntent = Intent(context, PomodoroNotificationService::class.java).apply {
                this.action = action
                putExtras(intent)
            }
            try {
                ContextCompat.startForegroundService(context, serviceIntent)
                return
            } catch (_: Exception) {
                // Fall through to non-FGS handling if Android 12+ blocks FGS start.
            }
        }

        when (action) {
            PomodoroNotificationService.ACTION_CANCEL -> {
                PomodoroNotificationService.handleStoppedWithoutService(context)
            }
            PomodoroNotificationService.ACTION_CONTROL -> {
                when (intent.getStringExtra(PomodoroNotificationService.EXTRA_CONTROL)) {
                    "stop" -> PomodoroNotificationService.handleStoppedWithoutService(context)
                    "toggle" -> PomodoroNotificationService.dispatchWidgetControl(
                        context,
                        PomodoroWidgetContract.ACTION_TOGGLE_PLAY_PAUSE,
                    )
                    "reset" -> PomodoroNotificationService.dispatchWidgetControl(
                        context,
                        PomodoroWidgetContract.ACTION_RESET,
                    )
                    "skip" -> PomodoroNotificationService.dispatchWidgetControl(
                        context,
                        PomodoroWidgetContract.ACTION_SKIP_NEXT,
                    )
                }
            }
        }
    }
}
