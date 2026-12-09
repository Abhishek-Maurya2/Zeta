package com.abhishek.zeta.zeta

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.util.Log
import androidx.core.content.ContextCompat

/**
 * Lightweight `Theme.NoDisplay` trampoline Activity for `PomodoroWidgetProvider`
 * control buttons (`togglePlayPause`, `reset`, `skipNext`).
 *
 * Using `PendingIntent.getActivity` grants Android 12+ (API 31+) Foreground Service
 * start exemption when the user taps Play/Resume/Skip/Reset on the home-screen widget
 * while Zeta is backgrounded, avoiding `ForegroundServiceStartNotAllowedException`.
 */
class PomodoroActionActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val widgetAction = intent?.getStringExtra(PomodoroWidgetContract.EXTRA_ACTION)
        if (widgetAction !in VALID_ACTIONS) {
            Log.w(TAG, "Ignoring invalid Pomodoro widget action: $widgetAction")
            finish()
            return
        }

        val appContext = applicationContext
        val channel = MainActivity.activePomodoroWidgetChannel
        if (MainActivity.isForeground && channel != null) {
            channel.invokeMethod(
                "onPomodoroWidgetAction",
                widgetAction,
                object : io.flutter.plugin.common.MethodChannel.Result {
                    override fun success(result: Any?) = Unit
                    override fun error(code: String, msg: String?, details: Any?) {
                        startServiceFromActivity(appContext, widgetAction!!)
                    }
                    override fun notImplemented() {
                        startServiceFromActivity(appContext, widgetAction!!)
                    }
                },
            )
        } else {
            startServiceFromActivity(appContext, widgetAction!!)
        }
        finish()
    }

    companion object {
        private const val TAG = "PomodoroActionActivity"
        private val VALID_ACTIONS = setOf(
            PomodoroWidgetContract.ACTION_TOGGLE_PLAY_PAUSE,
            PomodoroWidgetContract.ACTION_RESET,
            PomodoroWidgetContract.ACTION_SKIP_NEXT,
        )

        private fun startServiceFromActivity(context: Context, widgetAction: String) {
            val serviceIntent = Intent(context, PomodoroNotificationService::class.java).apply {
                action = PomodoroNotificationService.ACTION_WIDGET_CONTROL
                putExtra(PomodoroWidgetContract.EXTRA_ACTION, widgetAction)
            }
            try {
                ContextCompat.startForegroundService(context, serviceIntent)
            } catch (e: Exception) {
                Log.w(TAG, "FGS start failed from trampoline; falling back to prefs", e)
                PomodoroNotificationService.dispatchWidgetControl(context, widgetAction)
            }
        }
    }
}
