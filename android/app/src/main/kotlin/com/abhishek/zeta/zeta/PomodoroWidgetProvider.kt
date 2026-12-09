package com.abhishek.zeta.zeta

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

class PomodoroWidgetProvider : AppWidgetProvider() {

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        BackgroundSyncWorker.scheduleWallpaperCheck(context)
        TasksWidgetProvider.checkAndEnqueuePaletteRefreshIfNeeded(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        BackgroundSyncWorker.cancelWallpaperCheckIfNoWidgets(context)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        TasksWidgetProvider.checkAndEnqueuePaletteRefreshIfNeeded(context)
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        TasksWidgetProvider.checkAndEnqueuePaletteRefreshIfNeeded(context)
        updateWidget(context, appWidgetManager, appWidgetId)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action ?: return
        if (action == Intent.ACTION_WALLPAPER_CHANGED ||
            action == Intent.ACTION_CONFIGURATION_CHANGED
        ) {
            val appContext = context.applicationContext
            val pendingResult = goAsync()
            receiverScope.launch {
                try {
                    TasksWidgetProvider.checkAndEnqueuePaletteRefreshIfNeeded(appContext)
                    updateAllWidgets(appContext)
                } finally {
                    pendingResult.finish()
                }
            }
        } else if (action == PomodoroWidgetContract.BROADCAST_WIDGET_CLICK) {
            val widgetAction = intent.getStringExtra(PomodoroWidgetContract.EXTRA_ACTION) ?: return
            if (widgetAction == PomodoroWidgetContract.ACTION_OPEN_POMODORO) return
            val appContext = context.applicationContext
            val channel = MainActivity.activePomodoroWidgetChannel
            if (MainActivity.isForeground && channel != null) {
                channel.invokeMethod(
                    "onPomodoroWidgetAction",
                    widgetAction,
                    object : io.flutter.plugin.common.MethodChannel.Result {
                        override fun success(result: Any?) = Unit
                        override fun error(code: String, msg: String?, details: Any?) {
                            dispatchAsync(appContext, widgetAction)
                        }
                        override fun notImplemented() {
                            dispatchAsync(appContext, widgetAction)
                        }
                    },
                )
            } else {
                dispatchAsync(appContext, widgetAction)
            }
        }
    }

    private fun dispatchAsync(appContext: Context, widgetAction: String) {
        val pendingResult = goAsync()
        receiverScope.launch {
            try {
                PomodoroNotificationService.dispatchWidgetControl(appContext, widgetAction)
            } finally {
                pendingResult.finish()
            }
        }
    }

    companion object {
        private val receiverScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, PomodoroWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            for (id in ids) {
                updateWidget(context, manager, id)
            }
        }

        private fun updateWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val compact = buildRemoteViews(context, R.layout.pomodoro_widget_compact, appWidgetId)
                val circle = buildRemoteViews(context, R.layout.pomodoro_widget_circle, appWidgetId)
                val expanded = buildRemoteViews(context, R.layout.pomodoro_widget_expanded, appWidgetId)
                val sizeMap = mapOf(
                    SizeF(110f, 40f) to compact,
                    SizeF(110f, 110f) to circle,
                    SizeF(220f, 110f) to expanded,
                )
                appWidgetManager.updateAppWidget(appWidgetId, RemoteViews(sizeMap))
            } else {
                val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
                val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 110)
                val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
                val layoutId = when {
                    minHeight < 110 -> R.layout.pomodoro_widget_compact
                    minWidth >= 220 -> R.layout.pomodoro_widget_expanded
                    else -> R.layout.pomodoro_widget_circle
                }
                val views = buildRemoteViews(context, layoutId, appWidgetId)
                appWidgetManager.updateAppWidget(appWidgetId, views)
            }
        }

        private fun buildRemoteViews(
            context: Context,
            layoutId: Int,
            appWidgetId: Int,
        ): RemoteViews {
            val prefs = PomodoroStateStore.widgetPrefs(context)

            var isRunning = false
            var isCountUp = false
            var timeLeftSeconds = 25 * 60
            var elapsedSeconds = 0
            var totalDurationSeconds = 25 * 60
            var targetEndEpochMs = 0L
            var modeLabel = "Focus"
            var sessionTitle = ""
            synchronized(PomodoroStateStore.lock) {
                isRunning = prefs.getBoolean(PomodoroWidgetContract.KEY_IS_RUNNING, false)
                isCountUp = prefs.getBoolean(PomodoroWidgetContract.KEY_IS_COUNT_UP, false)
                totalDurationSeconds = prefs.getInt(PomodoroWidgetContract.KEY_TOTAL_DURATION_SECONDS, 25 * 60)
                    .coerceAtLeast(1)
                timeLeftSeconds = prefs.getInt(PomodoroWidgetContract.KEY_TIME_LEFT_SECONDS, totalDurationSeconds)
                    .coerceIn(0, totalDurationSeconds)
                elapsedSeconds = prefs.getInt(PomodoroWidgetContract.KEY_ELAPSED_SECONDS, 0)
                    .coerceIn(0, totalDurationSeconds)
                targetEndEpochMs = prefs.getLong(PomodoroWidgetContract.KEY_TARGET_END_EPOCH_MS, 0L)
                modeLabel = prefs.getString(PomodoroWidgetContract.KEY_MODE_LABEL, "Focus") ?: "Focus"
                sessionTitle = prefs.getString(PomodoroWidgetContract.KEY_SESSION_TITLE, "") ?: ""
            }

            val palette = WidgetPaletteResolver.resolvePomodoroPalette(
                prefs,
                TasksWidgetStateStore.isSystemNightMode(context),
            )
            val surfaceContainer = palette.surfaceContainer
            val onSurface = palette.onSurface
            val primaryContainer = palette.primaryContainer
            val onPrimaryContainer = palette.onPrimaryContainer
            val secondaryContainer = palette.secondaryContainer
            val onSecondaryContainer = palette.onSecondaryContainer

            val views = RemoteViews(context.packageName, layoutId)

            // Apply M3 Expressive colors
            views.setInt(R.id.pomodoro_circle_bg, "setColorFilter", surfaceContainer)
            views.setInt(R.id.pomodoro_fab_bg, "setColorFilter", primaryContainer)
            views.setInt(R.id.pomodoro_btn_play_pause, "setColorFilter", onPrimaryContainer)
            views.setInt(R.id.pomodoro_btn_reset, "setColorFilter", onSecondaryContainer)
            views.setTextColor(R.id.pomodoro_time_text, onSurface)
            views.setTextColor(R.id.pomodoro_chronometer, onSurface)

            if (layoutId != R.layout.pomodoro_widget_compact) {
                views.setInt(R.id.pomodoro_pill_bg, "setColorFilter", secondaryContainer)
                views.setInt(R.id.pomodoro_btn_skip, "setColorFilter", onSecondaryContainer)
            } else {
                // In compact layout, reset sits directly on surfaceContainer
                views.setInt(R.id.pomodoro_btn_reset, "setColorFilter", onSurface)
            }

            if (layoutId == R.layout.pomodoro_widget_compact || layoutId == R.layout.pomodoro_widget_expanded) {
                views.setTextViewText(R.id.pomodoro_mode_label, modeLabel)
                val labelColor = if (layoutId == R.layout.pomodoro_widget_compact) {
                    onSurface
                } else {
                    onSecondaryContainer
                }
                views.setTextColor(R.id.pomodoro_mode_label, labelColor)
            }
            if (layoutId == R.layout.pomodoro_widget_expanded) {
                views.setInt(R.id.pomodoro_mode_pill_bg, "setColorFilter", secondaryContainer)
                val subtitle = sessionTitle.ifBlank { "Pomodoro Session" }
                views.setTextViewText(R.id.pomodoro_session_title, subtitle)
                views.setTextColor(R.id.pomodoro_session_title, onSurface)
            }

            // Play/Pause icon
            views.setImageViewResource(
                R.id.pomodoro_btn_play_pause,
                if (isRunning) R.drawable.ic_pomodoro_pause else R.drawable.ic_pomodoro_play,
            )

            // Live Chronometer when running, static TextView when paused
            val displaySeconds = if (isCountUp) elapsedSeconds else timeLeftSeconds
            if (isRunning) {
                val nowEpoch = System.currentTimeMillis()
                val remainingMs = if (targetEndEpochMs > nowEpoch) {
                    targetEndEpochMs - nowEpoch
                } else {
                    timeLeftSeconds * 1000L
                }
                val currentElapsedMs = (totalDurationSeconds * 1000L - remainingMs)
                    .coerceIn(0L, totalDurationSeconds * 1000L)
                val base = if (isCountUp) {
                    SystemClock.elapsedRealtime() - currentElapsedMs
                } else {
                    SystemClock.elapsedRealtime() + remainingMs
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    views.setChronometerCountDown(R.id.pomodoro_chronometer, !isCountUp)
                }
                views.setChronometer(R.id.pomodoro_chronometer, base, null, true)
                views.setViewVisibility(R.id.pomodoro_chronometer, View.VISIBLE)
                views.setViewVisibility(R.id.pomodoro_time_text, View.GONE)
            } else {
                views.setChronometer(R.id.pomodoro_chronometer, SystemClock.elapsedRealtime(), null, false)
                views.setViewVisibility(R.id.pomodoro_chronometer, View.GONE)
                views.setViewVisibility(R.id.pomodoro_time_text, View.VISIBLE)
                views.setTextViewText(R.id.pomodoro_time_text, formatSeconds(displaySeconds))
            }

            // Click handlers
            val openIntent = Intent(context, MainActivity::class.java).apply {
                action = "com.abhishek.zeta.POMODORO.OPEN"
                data = Uri.parse("zeta://pomodoro-widget/$appWidgetId/open")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra(PomodoroWidgetContract.EXTRA_ACTION, PomodoroWidgetContract.ACTION_OPEN_POMODORO)
            }
            val openPendingIntent = PendingIntent.getActivity(
                context,
                appWidgetId * 10 + 1,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.pomodoro_circle_container, openPendingIntent)
            views.setOnClickPendingIntent(
                R.id.pomodoro_btn_play_pause,
                createActionPendingIntent(context, appWidgetId, 2, PomodoroWidgetContract.ACTION_TOGGLE_PLAY_PAUSE),
            )
            views.setOnClickPendingIntent(
                R.id.pomodoro_btn_reset,
                createActionPendingIntent(context, appWidgetId, 3, PomodoroWidgetContract.ACTION_RESET),
            )
            if (layoutId != R.layout.pomodoro_widget_compact) {
                views.setOnClickPendingIntent(
                    R.id.pomodoro_btn_skip,
                    createActionPendingIntent(context, appWidgetId, 4, PomodoroWidgetContract.ACTION_SKIP_NEXT),
                )
            }

            return views
        }

        private fun createActionPendingIntent(
            context: Context,
            appWidgetId: Int,
            requestCodeOffset: Int,
            action: String,
        ): PendingIntent {
            val intent = Intent(context, PomodoroActionActivity::class.java).apply {
                this.action = PomodoroWidgetContract.BROADCAST_WIDGET_CLICK
                data = Uri.parse("zeta://pomodoro-widget/$appWidgetId/$action")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                putExtra(PomodoroWidgetContract.EXTRA_ACTION, action)
            }
            val requestCode = appWidgetId * 10 + requestCodeOffset
            return PendingIntent.getActivity(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun formatSeconds(totalSeconds: Int): String {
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
