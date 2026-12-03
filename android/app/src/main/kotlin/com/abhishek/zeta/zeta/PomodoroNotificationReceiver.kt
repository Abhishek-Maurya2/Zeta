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
        val serviceIntent = Intent(context, PomodoroNotificationService::class.java).apply {
            this.action = action
            putExtras(intent)
        }
        ContextCompat.startForegroundService(context, serviceIntent)
    }
}
