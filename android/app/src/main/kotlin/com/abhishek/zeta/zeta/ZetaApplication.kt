package com.abhishek.zeta.zeta

import android.app.Application
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.res.Configuration
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Application subclass that observes system configuration and wallpaper changes
 * dynamically so home-screen widgets update immediately whenever the app process is alive.
 */
class ZetaApplication : Application() {
    private val appScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private val systemWidgetRefreshReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            val action = intent.action ?: return
            if (action == Intent.ACTION_CONFIGURATION_CHANGED ||
                action == Intent.ACTION_WALLPAPER_CHANGED
            ) {
                val pendingResult = goAsync()
                appScope.launch {
                    try {
                        refreshWidgetsOnConfigOrWallpaperChange()
                    } finally {
                        pendingResult.finish()
                    }
                }
            }
        }
    }

    override fun onCreate() {
        super.onCreate()
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_CONFIGURATION_CHANGED)
            addAction(Intent.ACTION_WALLPAPER_CHANGED)
        }
        ContextCompat.registerReceiver(
            this,
            systemWidgetRefreshReceiver,
            filter,
            ContextCompat.RECEIVER_EXPORTED,
        )
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        appScope.launch {
            refreshWidgetsOnConfigOrWallpaperChange()
        }
    }

    private fun refreshWidgetsOnConfigOrWallpaperChange() {
        TasksWidgetProvider.handleConfigurationOrWallpaperChange(this)
        PomodoroWidgetProvider.updateAllWidgets(this)
    }
}
