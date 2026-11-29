package com.abhishek.zeta.zeta

import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioManager
import android.media.RingtoneManager
import android.media.ToneGenerator
import android.os.Build
import android.os.Bundle
import android.view.View
import androidx.activity.enableEdgeToEdge
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private val CHANNEL = "zeta/android_shortcuts"
    private val WIDGET_CHANNEL = "zeta/tasks_widget"
    private val POMODORO_SOUND_CHANNEL = "zeta/pomodoro_sound"
    private var initialShortcut: String? = null
    private var initialWidgetAction: Map<String, String>? = null
    private var channel: MethodChannel? = null
    private var widgetChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        extractShortcut(intent)
        extractWidgetAction(intent)
        super.onCreate(savedInstanceState)
        configureDesktopWindowInsets()
    }

    private fun isDesktopOrWindowedMode(insets: WindowInsetsCompat): Boolean {
        val inMultiWindow =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && isInMultiWindowMode
        val isPcOrChromeOs =
            packageManager.hasSystemFeature("org.chromium.arc") ||
                packageManager.hasSystemFeature("org.chromium.arc.device_management") ||
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1 &&
                    packageManager.hasSystemFeature(PackageManager.FEATURE_PC))
        val hasCaptionBar =
            insets.getInsets(WindowInsetsCompat.Type.captionBar()).top > 0
        return inMultiWindow || isPcOrChromeOs || hasCaptionBar
    }

    private fun configureDesktopWindowInsets() {
        val contentView = findViewById<View>(android.R.id.content) ?: return
        ViewCompat.setOnApplyWindowInsetsListener(contentView) { view, insets ->
            if (!isDesktopOrWindowedMode(insets)) {
                return@setOnApplyWindowInsetsListener ViewCompat.onApplyWindowInsets(view, insets)
            }

            val statusBars = insets.getInsets(WindowInsetsCompat.Type.statusBars())
            val captionBar = insets.getInsets(WindowInsetsCompat.Type.captionBar())
            val adjusted = WindowInsetsCompat.Builder(insets)
                .setInsets(
                    WindowInsetsCompat.Type.statusBars(),
                    Insets.of(statusBars.left, 0, statusBars.right, statusBars.bottom),
                )
                .setInsets(
                    WindowInsetsCompat.Type.captionBar(),
                    Insets.of(captionBar.left, 0, captionBar.right, captionBar.bottom),
                )
                .build()
            ViewCompat.onApplyWindowInsets(view, adjusted)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        extractShortcut(intent)
        extractWidgetAction(intent)
        val s = initialShortcut
        if (s != null) {
            channel?.invokeMethod("onShortcut", s)
        }
        val widgetAction = initialWidgetAction
        if (widgetAction != null && widgetChannel != null) {
            widgetChannel?.invokeMethod("onWidgetAction", widgetAction, object : MethodChannel.Result {
                override fun success(result: Any?) {
                    if (initialWidgetAction == widgetAction) initialWidgetAction = null
                }

                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) = Unit
                override fun notImplemented() = Unit
            })
        }
    }

    private fun extractShortcut(intent: Intent?) {
        if (intent == null) return
        val shortcut = intent.getStringExtra("route")
            ?: intent.getStringExtra("some unique action key")
            ?: intent.getStringExtra("shortcut_type")
            ?: intent.data?.getQueryParameter("route")

        if (shortcut != null) {
            initialShortcut = shortcut
            // Ensure the intent contains the extra key expected by the quick_actions plugin
            intent.putExtra("some unique action key", shortcut)
        }
    }

    private fun extractWidgetAction(intent: Intent?) {
        val action = intent?.getStringExtra(TasksWidgetContract.EXTRA_ACTION) ?: return
        initialWidgetAction = mapOf(
            "action" to action,
            "taskId" to (intent.getStringExtra(TasksWidgetContract.EXTRA_TASK_ID) ?: ""),
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        channel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialShortcut") {
                val s = initialShortcut
                initialShortcut = null
                result.success(s)
            } else {
                result.notImplemented()
            }
        }

        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WIDGET_CHANNEL)
        activeWidgetChannel = widgetChannel
        widgetChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getDeviceAccentColor" -> result.success(TasksWidgetProvider.deviceAccentColor(this))
                "getInitialWidgetAction" -> {
                    result.success(initialWidgetAction)
                    initialWidgetAction = null
                }
                "updateWidget" -> {
                    val args = call.arguments as? Map<*, *>
                    if (args == null) {
                        result.error("invalid_arguments", "Widget data is missing", null)
                    } else {
                        val tasks = args["tasks"]?.toString() ?: "[]"
                        val prefs = getSharedPreferences(TasksWidgetContract.PREFERENCES, MODE_PRIVATE)
                        val secContainer = (args["secondaryContainer"] as? Number)?.toInt()
                            ?: (args["tertiaryContainer"] as? Number)?.toInt()
                            ?: 0xFF7D5260.toInt()
                        val onSecContainer = (args["onSecondaryContainer"] as? Number)?.toInt()
                            ?: (args["onTertiaryContainer"] as? Number)?.toInt()
                            ?: 0xFFFFFFFF.toInt()
                        prefs.edit()
                            .putString(TasksWidgetContract.KEY_TASKS, tasks)
                            .putInt(TasksWidgetContract.KEY_SECONDARY_CONTAINER, secContainer)
                            .putInt(TasksWidgetContract.KEY_ON_SECONDARY_CONTAINER, onSecContainer)
                            .putInt(TasksWidgetContract.KEY_PRIMARY, (args["primary"] as? Number)?.toInt() ?: 0xFF6750A4.toInt())
                            .putInt(TasksWidgetContract.KEY_ON_PRIMARY, (args["onPrimary"] as? Number)?.toInt() ?: 0xFFFFFFFF.toInt())
                            .putInt(TasksWidgetContract.KEY_ON_SURFACE, (args["onSurface"] as? Number)?.toInt() ?: 0xFF1D1B20.toInt())
                            .apply()
                        TasksWidgetProvider.refreshAll(this)
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, POMODORO_SOUND_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "playCompletionChime") {
                    playCompletionChime()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }

        // If a shortcut was captured during cold start before engine attached, dispatch it
        if (initialShortcut != null) {
            channel?.invokeMethod("onShortcut", initialShortcut)
        }
    }

    override fun onDestroy() {
        if (activeWidgetChannel == widgetChannel) {
            activeWidgetChannel = null
        }
        super.onDestroy()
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
        } catch (_: Exception) {
            // Fall through to ToneGenerator fallback.
        }

        try {
            val toneGen = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 85)
            toneGen.startTone(ToneGenerator.TONE_PROP_BEEP2, 350)
        } catch (_: Exception) {
            // Ignore if audio hardware is unavailable.
        }
    }

    companion object {
        /** Accessible from [TasksWidgetProvider] to forward toggle actions to Flutter when the engine is live. */
        @Volatile
        internal var activeWidgetChannel: MethodChannel? = null
    }
}
