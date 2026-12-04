package com.abhishek.zeta.zeta

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.hardware.input.InputManager
import android.media.AudioManager
import android.media.RingtoneManager
import android.media.ToneGenerator
import android.os.Build
import android.os.Bundle
import android.view.InputDevice
import android.view.View
import android.view.ViewGroup
import androidx.activity.enableEdgeToEdge
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.graphics.Insets
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import org.json.JSONObject
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.WeakHashMap

class MainActivity : FlutterFragmentActivity() {
    private val CHANNEL = "zeta/android_shortcuts"
    private val WIDGET_CHANNEL = "zeta/tasks_widget"
    private val POMODORO_WIDGET_CHANNEL = "zeta/pomodoro_widget"
    private val POMODORO_SOUND_CHANNEL = "zeta/pomodoro_sound"
    private val POMODORO_NOTIFICATION_CHANNEL = "zeta/pomodoro_notification"
    private val WINDOW_MODE_CHANNEL = "zeta/window_mode"
    private val hookedInsetViews = WeakHashMap<View, Boolean>()
    private val hookedHierarchyGroups = WeakHashMap<ViewGroup, Boolean>()
    private var initialShortcut: String? = null
    private var initialWidgetAction: Map<String, String>? = null
    private var initialPomodoroWidgetAction: String? = null
    private var initialPomodoroRoute: String? = null
    private var channel: MethodChannel? = null
    private var widgetChannel: MethodChannel? = null
    private var pomodoroWidgetChannel: MethodChannel? = null
    private var pomodoroNotificationChannel: MethodChannel? = null
    private var pomodoroControlReceiver: BroadcastReceiver? = null
    private var windowModeChannel: MethodChannel? = null
    private var lastReportedTopSafeAreaDp: Double? = null
    private var hasReportedTopSafeArea = false

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        extractShortcut(intent)
        extractWidgetAction(intent)
        extractPomodoroWidgetAction(intent)
        extractPomodoroRoute(intent)
        super.onCreate(savedInstanceState)
        configureDesktopWindowInsets()
        window.decorView.post { refreshDesktopWindowInsets() }
    }

    override fun onResume() {
        super.onResume()
        isForeground = true
        refreshDesktopWindowInsets()
    }

    override fun onPause() {
        isForeground = false
        super.onPause()
    }

    override fun onPostResume() {
        super.onPostResume()
        refreshDesktopWindowInsets()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        refreshDesktopWindowInsets()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            refreshDesktopWindowInsets()
        }
    }

    private fun hasDesktopPointingDevice(): Boolean {
        val inputManager = getSystemService(Context.INPUT_SERVICE) as? InputManager ?: return false
        for (deviceId in inputManager.inputDeviceIds) {
            val device = inputManager.getInputDevice(deviceId) ?: continue
            if (device.isVirtual) continue
            val sources = device.sources
            val isMouse = (sources and InputDevice.SOURCE_MOUSE) == InputDevice.SOURCE_MOUSE
            val isTouchpad = (sources and InputDevice.SOURCE_TOUCHPAD) == InputDevice.SOURCE_TOUCHPAD
            val isTrackball =
                (sources and InputDevice.SOURCE_TRACKBALL) == InputDevice.SOURCE_TRACKBALL
            if (isMouse || isTouchpad || isTrackball) {
                return true
            }
        }
        return false
    }

    private fun isDesktopEnvironment(insets: WindowInsetsCompat?): Boolean {
        val isPcOrChromeOs =
            packageManager.hasSystemFeature("org.chromium.arc") ||
                packageManager.hasSystemFeature("org.chromium.arc.device_management") ||
                (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1 &&
                    packageManager.hasSystemFeature(PackageManager.FEATURE_PC))
        val isDeskUiMode =
            (resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK) ==
                Configuration.UI_MODE_TYPE_DESK
        val hasCaptionBar = insets != null && (
            insets.getInsets(WindowInsetsCompat.Type.captionBar()).top > 0 ||
                insets.getInsetsIgnoringVisibility(WindowInsetsCompat.Type.captionBar()).top > 0
            )
        val config = resources.configuration
        val isLargeScreen = config.smallestScreenWidthDp >= 600
        val hasPhysicalKeyboard =
            config.keyboard == Configuration.KEYBOARD_QWERTY &&
                config.hardKeyboardHidden == Configuration.HARDKEYBOARDHIDDEN_NO
        val isLaptopHardware = isLargeScreen && hasPhysicalKeyboard && hasDesktopPointingDevice()
        return isPcOrChromeOs || isDeskUiMode || hasCaptionBar || isLaptopHardware
    }

    private fun isWindowedMode(): Boolean {
        val inMultiWindow =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && isInMultiWindowMode
        val configSummary = resources.configuration.toString()
        val isFreeformConfig =
            configSummary.contains("freeform", ignoreCase = true) ||
                configSummary.contains("windowingMode=5")
        val isWindowedBounds = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val currentBounds = windowManager.currentWindowMetrics.bounds
            val maxBounds = windowManager.maximumWindowMetrics.bounds
            currentBounds.width() < maxBounds.width() ||
                currentBounds.height() < maxBounds.height()
        } else {
            false
        }
        return inMultiWindow || isFreeformConfig || isWindowedBounds
    }

    private fun rootWindowInsetsCompat(): WindowInsetsCompat? {
        val rootView = window?.decorView ?: findViewById(android.R.id.content)
        return rootView?.let { ViewCompat.getRootWindowInsets(it) }
    }

    private fun shouldRemoveTopSafeArea(insets: WindowInsetsCompat?): Boolean {
        return isDesktopEnvironment(insets) || isWindowedMode()
    }

    private fun resolveTopSafeAreaOverrideDp(insets: WindowInsetsCompat?): Double? {
        if (!shouldRemoveTopSafeArea(insets)) {
            return null
        }
        val captionTopPx = insets?.getInsets(WindowInsetsCompat.Type.captionBar())?.top ?: 0
        if (captionTopPx <= 0) {
            return 0.0
        }
        val density = resources.displayMetrics.density
        if (density <= 0f) {
            return 0.0
        }
        return captionTopPx.toDouble() / density.toDouble()
    }

    private fun notifyWindowModeIfChanged(topSafeAreaDp: Double?) {
        val channel = windowModeChannel ?: return
        if (hasReportedTopSafeArea && lastReportedTopSafeAreaDp == topSafeAreaDp) return
        hasReportedTopSafeArea = true
        lastReportedTopSafeAreaDp = topSafeAreaDp
        channel.invokeMethod("onWindowModeChanged", topSafeAreaDp)
    }

    private fun stripTopDesktopInsets(insets: WindowInsetsCompat): WindowInsetsCompat {
        val isDesktop = isDesktopEnvironment(insets)
        val isDesktopOrWindowed = isDesktop || isWindowedMode()
        notifyWindowModeIfChanged(resolveTopSafeAreaOverrideDp(insets))
        if (!isDesktopOrWindowed) {
            return insets
        }

        val preservedCaptionTop = insets.getInsets(WindowInsetsCompat.Type.captionBar()).top
        val clearCutout =
            (isDesktop || resources.configuration.smallestScreenWidthDp >= 600) &&
                insets.displayCutout != null

        var needsAdjustment = clearCutout
        if (!needsAdjustment) {
            for (typeMask in STRIP_TOP_INSET_TYPES) {
                if (insets.getInsets(typeMask).top > 0 ||
                    insets.getInsetsIgnoringVisibility(typeMask).top > 0
                ) {
                    needsAdjustment = true
                    break
                }
            }
        }
        if (!needsAdjustment) {
            for (typeMask in CAP_TOP_INSET_TYPES) {
                if (insets.getInsets(typeMask).top > preservedCaptionTop ||
                    insets.getInsetsIgnoringVisibility(typeMask).top > preservedCaptionTop
                ) {
                    needsAdjustment = true
                    break
                }
            }
        }
        @Suppress("DEPRECATION")
        val hasLegacyExcess = Build.VERSION.SDK_INT < Build.VERSION_CODES.R &&
            (insets.systemWindowInsetTop > preservedCaptionTop ||
                insets.stableInsetTop > preservedCaptionTop)

        if (!needsAdjustment && !hasLegacyExcess) {
            return insets
        }

        val builder = WindowInsetsCompat.Builder(insets)
        for (typeMask in STRIP_TOP_INSET_TYPES) {
            val visible = insets.getInsets(typeMask)
            builder.setInsets(
                typeMask,
                Insets.of(visible.left, 0, visible.right, visible.bottom),
            )
            val ignoringVisibility = insets.getInsetsIgnoringVisibility(typeMask)
            builder.setInsetsIgnoringVisibility(
                typeMask,
                Insets.of(
                    ignoringVisibility.left,
                    0,
                    ignoringVisibility.right,
                    ignoringVisibility.bottom,
                ),
            )
        }

        for (typeMask in CAP_TOP_INSET_TYPES) {
            val visible = insets.getInsets(typeMask)
            builder.setInsets(
                typeMask,
                Insets.of(
                    visible.left,
                    minOf(visible.top, preservedCaptionTop),
                    visible.right,
                    visible.bottom,
                ),
            )
            val ignoringVisibility = insets.getInsetsIgnoringVisibility(typeMask)
            builder.setInsetsIgnoringVisibility(
                typeMask,
                Insets.of(
                    ignoringVisibility.left,
                    minOf(ignoringVisibility.top, preservedCaptionTop),
                    ignoringVisibility.right,
                    ignoringVisibility.bottom,
                ),
            )
        }

        if (clearCutout) {
            builder.setDisplayCutout(null)
        }

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            @Suppress("DEPRECATION")
            val sysWin = insets.systemWindowInsets
            @Suppress("DEPRECATION")
            builder.setSystemWindowInsets(
                Insets.of(
                    sysWin.left,
                    minOf(sysWin.top, preservedCaptionTop),
                    sysWin.right,
                    sysWin.bottom,
                ),
            )
            @Suppress("DEPRECATION")
            val stable = insets.stableInsets
            @Suppress("DEPRECATION")
            builder.setStableInsets(
                Insets.of(
                    stable.left,
                    minOf(stable.top, preservedCaptionTop),
                    stable.right,
                    stable.bottom,
                ),
            )
        }

        return builder.build()
    }

    private fun installDesktopInsetsListener(view: View) {
        if (hookedInsetViews.containsKey(view)) return
        hookedInsetViews[view] = true
        ViewCompat.setOnApplyWindowInsetsListener(view) { target, insets ->
            val adjusted = stripTopDesktopInsets(insets)
            ViewCompat.onApplyWindowInsets(target, adjusted)
        }
    }

    private fun registerInsetHooks(view: View) {
        if (view is FlutterView) {
            installDesktopInsetsListener(view)
            ViewCompat.requestApplyInsets(view)
            return
        }
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) {
                registerInsetHooks(view.getChildAt(i))
            }
            if (!hookedHierarchyGroups.containsKey(view)) {
                hookedHierarchyGroups[view] = true
                view.setOnHierarchyChangeListener(object : ViewGroup.OnHierarchyChangeListener {
                    override fun onChildViewAdded(parent: View?, child: View?) {
                        if (child != null) {
                            registerInsetHooks(child)
                        }
                    }

                    override fun onChildViewRemoved(parent: View?, child: View?) = Unit
                })
            }
        }
    }

    private fun configureDesktopWindowInsets() {
        val decorView = window?.decorView
        if (decorView != null) {
            installDesktopInsetsListener(decorView)
        }
        val contentView = findViewById<View>(android.R.id.content) ?: return
        installDesktopInsetsListener(contentView)
        registerInsetHooks(contentView)
        ViewCompat.requestApplyInsets(contentView)
    }

    private fun refreshDesktopWindowInsets() {
        notifyWindowModeIfChanged(resolveTopSafeAreaOverrideDp(rootWindowInsetsCompat()))
        val decorView = window?.decorView
        if (decorView != null) {
            installDesktopInsetsListener(decorView)
        }
        val contentView = findViewById<View>(android.R.id.content) ?: return
        installDesktopInsetsListener(contentView)
        registerInsetHooks(contentView)
        ViewCompat.requestApplyInsets(contentView)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        extractShortcut(intent)
        extractWidgetAction(intent)
        extractPomodoroWidgetAction(intent)
        val route = intent.getStringExtra(PomodoroNotificationService.EXTRA_POMODORO_ROUTE)
        if (route != null) {
            pomodoroNotificationChannel?.invokeMethod("onOpenPomodoro", route)
        }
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
        val pomodoroAction = initialPomodoroWidgetAction
        if (pomodoroAction != null && pomodoroWidgetChannel != null) {
            pomodoroWidgetChannel?.invokeMethod("onPomodoroWidgetAction", pomodoroAction, object : MethodChannel.Result {
                override fun success(result: Any?) {
                    if (initialPomodoroWidgetAction == pomodoroAction) initialPomodoroWidgetAction = null
                }

                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) = Unit
                override fun notImplemented() = Unit
            })
        }
    }

    private fun extractPomodoroWidgetAction(intent: Intent?) {
        val action = intent?.getStringExtra(PomodoroWidgetContract.EXTRA_ACTION) ?: return
        if (action.isNotBlank()) {
            initialPomodoroWidgetAction = action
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
        if (intent?.action == android.appwidget.AppWidgetManager.ACTION_APPWIDGET_CONFIGURE) {
            val appWidgetId = intent.getIntExtra(
                android.appwidget.AppWidgetManager.EXTRA_APPWIDGET_ID,
                android.appwidget.AppWidgetManager.INVALID_APPWIDGET_ID,
            )
            initialWidgetAction = mapOf(
                "action" to TasksWidgetContract.ACTION_CONFIGURE,
                "appWidgetId" to appWidgetId.toString(),
            )
            setResult(
                RESULT_CANCELED,
                Intent().putExtra(
                    android.appwidget.AppWidgetManager.EXTRA_APPWIDGET_ID,
                    appWidgetId,
                ),
            )
            return
        }
        val action = intent?.getStringExtra(TasksWidgetContract.EXTRA_ACTION) ?: return
        initialWidgetAction = mapOf(
            "action" to action,
            "taskId" to (intent.getStringExtra(TasksWidgetContract.EXTRA_TASK_ID) ?: ""),
        )
    }

    private fun extractPomodoroRoute(intent: Intent?) {
        val route = intent?.getStringExtra(PomodoroNotificationService.EXTRA_POMODORO_ROUTE) ?: return
        initialPomodoroRoute = route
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
                "getPendingTaskToggles" -> {
                    val prefs = getSharedPreferences(TasksWidgetContract.PREFERENCES, MODE_PRIVATE)
                    result.success(prefs.getString(TasksWidgetContract.KEY_PENDING_TOGGLES, "[]") ?: "[]")
                }
                "clearPendingTaskToggles" -> {
                    val maxTimestampMs = (call.arguments as? Number)?.toLong() ?: Long.MAX_VALUE
                    BackgroundSyncWorker.clearPendingTaskToggles(this, maxTimestampMs)
                    result.success(null)
                }
                "consumePendingTaskToggles" -> {
                    val prefs = getSharedPreferences(TasksWidgetContract.PREFERENCES, MODE_PRIVATE)
                    val raw = prefs.getString(TasksWidgetContract.KEY_PENDING_TOGGLES, "[]") ?: "[]"
                    val maxTimestampMs = (call.arguments as? Number)?.toLong() ?: Long.MAX_VALUE
                    BackgroundSyncWorker.clearPendingTaskToggles(this, maxTimestampMs)
                    result.success(raw)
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
                        val pendingCardColor = (args["pendingCardColor"] as? Number)?.toInt()
                            ?: (args["tertiaryContainer"] as? Number)?.toInt()
                            ?: 0xFFE8F5E9.toInt()
                        val pendingCardOnColor = (args["pendingCardOnColor"] as? Number)?.toInt()
                            ?: (args["onTertiaryContainer"] as? Number)?.toInt()
                            ?: 0xFF1B1B1F.toInt()
                        val pendingCardMetaColor = (args["pendingCardMetaColor"] as? Number)?.toInt()
                            ?: pendingCardOnColor
                        val fabColor = (args["fabColor"] as? Number)?.toInt()
                            ?: (args["primaryContainer"] as? Number)?.toInt()
                            ?: 0xFFEADDFF.toInt()
                        val fabOnColor = (args["fabOnColor"] as? Number)?.toInt()
                            ?: (args["onPrimaryContainer"] as? Number)?.toInt()
                            ?: 0xFF21005D.toInt()
                        val editor = prefs.edit()
                            .putString(TasksWidgetContract.KEY_TASKS, tasks)
                            .putString(TasksWidgetContract.KEY_THEME_MODE, args["themeMode"]?.toString() ?: "system")
                            .putInt(TasksWidgetContract.KEY_SECONDARY_CONTAINER, secContainer)
                            .putInt(TasksWidgetContract.KEY_ON_SECONDARY_CONTAINER, onSecContainer)
                            .putInt(TasksWidgetContract.KEY_TERTIARY_CONTAINER, (args["tertiaryContainer"] as? Number)?.toInt() ?: 0xFFE8F5E9.toInt())
                            .putInt(TasksWidgetContract.KEY_ON_TERTIARY_CONTAINER, (args["onTertiaryContainer"] as? Number)?.toInt() ?: 0xFF1B1B1F.toInt())
                            .putInt(TasksWidgetContract.KEY_SURFACE_CONTAINER, (args["surfaceContainer"] as? Number)?.toInt() ?: secContainer)
                            .putInt(TasksWidgetContract.KEY_ROW_CARD, (args["rowCardColor"] as? Number)?.toInt() ?: 0xFFFFFFFF.toInt())
                            .putInt(TasksWidgetContract.KEY_PRIMARY, (args["primary"] as? Number)?.toInt() ?: 0xFF6750A4.toInt())
                            .putInt(TasksWidgetContract.KEY_ON_PRIMARY, (args["onPrimary"] as? Number)?.toInt() ?: 0xFFFFFFFF.toInt())
                            .putInt(TasksWidgetContract.KEY_PRIMARY_CONTAINER, (args["primaryContainer"] as? Number)?.toInt() ?: 0xFFEADDFF.toInt())
                            .putInt(TasksWidgetContract.KEY_ON_PRIMARY_CONTAINER, (args["onPrimaryContainer"] as? Number)?.toInt() ?: 0xFF21005D.toInt())
                            .putInt(TasksWidgetContract.KEY_ON_SURFACE, (args["onSurface"] as? Number)?.toInt() ?: 0xFF1D1B20.toInt())
                            .putInt(TasksWidgetContract.KEY_ON_SURFACE_VARIANT, (args["onSurfaceVariant"] as? Number)?.toInt() ?: 0xFF49454F.toInt())
                            .putInt(TasksWidgetContract.KEY_BG_COLOR, (args["bgColor"] as? Number)?.toInt() ?: (args["rowCardColor"] as? Number)?.toInt() ?: 0xFFFFFFFF.toInt())
                            .putInt(TasksWidgetContract.KEY_CARD_COLOR, (args["cardColor"] as? Number)?.toInt() ?: (args["surfaceContainer"] as? Number)?.toInt() ?: secContainer)
                            .putInt(TasksWidgetContract.KEY_CARD_ON_COLOR, (args["cardOnColor"] as? Number)?.toInt() ?: (args["onSurface"] as? Number)?.toInt() ?: 0xFF1D1B20.toInt())
                            .putInt(TasksWidgetContract.KEY_CARD_META_COLOR, (args["cardMetaColor"] as? Number)?.toInt() ?: (args["onSurfaceVariant"] as? Number)?.toInt() ?: 0xFF49454F.toInt())
                            .putInt(TasksWidgetContract.KEY_PENDING_CARD_COLOR, pendingCardColor)
                            .putInt(TasksWidgetContract.KEY_PENDING_CARD_ON_COLOR, pendingCardOnColor)
                            .putInt(TasksWidgetContract.KEY_PENDING_CARD_META_COLOR, pendingCardMetaColor)
                            .putInt(TasksWidgetContract.KEY_FAB_COLOR, fabColor)
                            .putInt(TasksWidgetContract.KEY_FAB_ON_COLOR, fabOnColor)
                            .putFloat(TasksWidgetContract.KEY_TITLE_FONT_SIZE, (args["titleFontSizeSp"] as? Number)?.toFloat() ?: 17f)
                            .putFloat(TasksWidgetContract.KEY_META_FONT_SIZE, (args["metaFontSizeSp"] as? Number)?.toFloat() ?: 15f)
                        encodePaletteMap(args["light"])?.let {
                            editor.putString(TasksWidgetContract.KEY_LIGHT_PALETTE_JSON, it)
                        }
                        encodePaletteMap(args["dark"])?.let {
                            editor.putString(TasksWidgetContract.KEY_DARK_PALETTE_JSON, it)
                        }
                        editor.apply()
                        TasksWidgetProvider.refreshAll(this)
                        result.success(null)
                    }
                }
                "finishConfigureWidget" -> {
                    val args = call.arguments as? Map<*, *>
                    val appWidgetId = (args?.get("appWidgetId") as? Number)?.toInt()
                        ?: intent?.getIntExtra(
                            android.appwidget.AppWidgetManager.EXTRA_APPWIDGET_ID,
                            android.appwidget.AppWidgetManager.INVALID_APPWIDGET_ID,
                        )
                        ?: android.appwidget.AppWidgetManager.INVALID_APPWIDGET_ID
                    val confirmed = args?.get("confirmed") as? Boolean ?: true
                    val resultIntent = Intent().putExtra(
                        android.appwidget.AppWidgetManager.EXTRA_APPWIDGET_ID,
                        appWidgetId,
                    )
                    setResult(if (confirmed) RESULT_OK else RESULT_CANCELED, resultIntent)
                    result.success(null)
                    finish()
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

        pomodoroWidgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, POMODORO_WIDGET_CHANNEL)
        activePomodoroWidgetChannel = pomodoroWidgetChannel
        pomodoroWidgetChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialPomodoroWidgetAction" -> {
                    result.success(initialPomodoroWidgetAction)
                    initialPomodoroWidgetAction = null
                }
                "updatePomodoroWidget" -> {
                    val args = call.arguments as? Map<*, *>
                    if (args == null) {
                        result.error("invalid_arguments", "Pomodoro widget data is missing", null)
                    } else {
                        val prefs = getSharedPreferences(PomodoroWidgetContract.PREFERENCES, MODE_PRIVATE)
                        val editor = prefs.edit()
                            .putBoolean(PomodoroWidgetContract.KEY_IS_RUNNING, args["isRunning"] as? Boolean ?: false)
                            .putBoolean(PomodoroWidgetContract.KEY_IS_COUNT_UP, args["isCountUp"] as? Boolean ?: false)
                            .putInt(PomodoroWidgetContract.KEY_TIME_LEFT_SECONDS, (args["timeLeftSeconds"] as? Number)?.toInt() ?: 1500)
                            .putInt(PomodoroWidgetContract.KEY_ELAPSED_SECONDS, (args["elapsedSeconds"] as? Number)?.toInt() ?: 0)
                            .putInt(PomodoroWidgetContract.KEY_TOTAL_DURATION_SECONDS, (args["totalDurationSeconds"] as? Number)?.toInt() ?: 1500)
                            .putLong(PomodoroWidgetContract.KEY_TARGET_END_EPOCH_MS, (args["targetEndEpochMs"] as? Number)?.toLong() ?: 0L)
                            .putString(PomodoroWidgetContract.KEY_MODE, args["mode"]?.toString() ?: "focus")
                            .putString(PomodoroWidgetContract.KEY_MODE_LABEL, args["modeLabel"]?.toString() ?: "Focus")
                            .putString(PomodoroWidgetContract.KEY_SESSION_TITLE, args["sessionTitle"]?.toString() ?: "")
                            .putString(PomodoroWidgetContract.KEY_THEME_MODE, args["themeMode"]?.toString() ?: "system")
                            .putInt(PomodoroWidgetContract.KEY_SURFACE_CONTAINER, (args["surfaceContainer"] as? Number)?.toInt() ?: 0xFFE9F1FA.toInt())
                            .putInt(PomodoroWidgetContract.KEY_ON_SURFACE, (args["onSurface"] as? Number)?.toInt() ?: 0xFF1D3549.toInt())
                            .putInt(PomodoroWidgetContract.KEY_PRIMARY_CONTAINER, (args["primaryContainer"] as? Number)?.toInt() ?: 0xFFCDE5FF.toInt())
                            .putInt(PomodoroWidgetContract.KEY_ON_PRIMARY_CONTAINER, (args["onPrimaryContainer"] as? Number)?.toInt() ?: 0xFF001D36.toInt())
                            .putInt(PomodoroWidgetContract.KEY_SECONDARY_CONTAINER, (args["secondaryContainer"] as? Number)?.toInt() ?: 0xFFE6DFFF.toInt())
                            .putInt(PomodoroWidgetContract.KEY_ON_SECONDARY_CONTAINER, (args["onSecondaryContainer"] as? Number)?.toInt() ?: 0xFF211842.toInt())
                        encodePaletteMap(args["light"])?.let {
                            editor.putString(PomodoroWidgetContract.KEY_LIGHT_PALETTE_JSON, it)
                        }
                        encodePaletteMap(args["dark"])?.let {
                            editor.putString(PomodoroWidgetContract.KEY_DARK_PALETTE_JSON, it)
                        }
                        editor.apply()
                        PomodoroWidgetProvider.updateAllWidgets(this)
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        pomodoroNotificationChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            POMODORO_NOTIFICATION_CHANNEL,
        )
        activePomodoroNotificationChannel = pomodoroNotificationChannel
        pomodoroNotificationChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "startOrUpdate" -> {
                    val args = call.arguments as? Map<*, *>
                    if (args == null) {
                        result.error("invalid_arguments", "Pomodoro notification data is missing", null)
                    } else {
                        val serviceIntent = Intent(this, PomodoroNotificationService::class.java).apply {
                            putExtra(PomodoroNotificationService.EXTRA_IS_RUNNING, args["isRunning"] as? Boolean ?: false)
                            putExtra(PomodoroNotificationService.EXTRA_MODE, args["mode"]?.toString() ?: "focus")
                            putExtra(PomodoroNotificationService.EXTRA_MODE_LABEL, args["modeLabel"]?.toString() ?: "Focus")
                            putExtra(PomodoroNotificationService.EXTRA_TIME_LEFT, (args["timeLeftSeconds"] as? Number)?.toInt() ?: 0)
                            putExtra(PomodoroNotificationService.EXTRA_TOTAL_DURATION, (args["totalDurationSeconds"] as? Number)?.toInt() ?: 1)
                            putExtra(PomodoroNotificationService.EXTRA_TARGET_END_MS, (args["targetEndEpochMs"] as? Number)?.toLong() ?: 0L)
                            putExtra(PomodoroNotificationService.EXTRA_SESSION_INDEX, (args["sessionIndex"] as? Number)?.toInt() ?: 0)
                            putExtra(PomodoroNotificationService.EXTRA_TOTAL_SESSIONS, (args["totalSessions"] as? Number)?.toInt() ?: 1)
                            putExtra(PomodoroNotificationService.EXTRA_PROGRESS_MODE, args["progressMode"]?.toString() ?: "session")
                            putExtra(PomodoroNotificationService.EXTRA_AUTO_START_BREAKS, args["autoStartBreaks"] as? Boolean ?: false)
                            putExtra(PomodoroNotificationService.EXTRA_AUTO_START_FOCUS, args["autoStartFocus"] as? Boolean ?: false)
                            putExtra(PomodoroNotificationService.EXTRA_SOUND_NOTIFICATION, args["soundNotification"] as? Boolean ?: true)
                            val qModes = (args["queueModes"] as? List<*>)?.map { it.toString() } ?: listOf("focus")
                            val qDurations = (args["queueDurations"] as? List<*>)?.map { (it as? Number)?.toInt() ?: 1 } ?: listOf(1)
                            putStringArrayListExtra(PomodoroNotificationService.EXTRA_QUEUE_MODES, ArrayList(qModes))
                            putIntegerArrayListExtra(PomodoroNotificationService.EXTRA_QUEUE_DURATIONS, ArrayList(qDurations))
                        }
                        ContextCompat.startForegroundService(this, serviceIntent)
                        result.success(null)
                    }
                }
                "consumePendingSync" -> {
                    result.success(PomodoroNotificationService.consumePendingSync(this))
                }
                "cancel" -> {
                    val cancelIntent = Intent(this, PomodoroNotificationService::class.java).apply {
                        action = PomodoroNotificationService.ACTION_CANCEL
                    }
                    startService(cancelIntent)
                    result.success(null)
                }
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.POST_NOTIFICATIONS,
                        ) == PackageManager.PERMISSION_GRANTED
                        if (!granted) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                4202,
                            )
                        }
                        result.success(granted)
                    } else {
                        result.success(true)
                    }
                }
                "getInitialPomodoroRoute" -> {
                    val r = initialPomodoroRoute
                    initialPomodoroRoute = null
                    result.success(r)
                }
                else -> result.notImplemented()
            }
        }

        if (pomodoroControlReceiver == null) {
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    val control = intent?.getStringExtra(PomodoroNotificationService.EXTRA_CONTROL) ?: return
                    pomodoroNotificationChannel?.invokeMethod("onNotificationAction", control)
                }
            }
            pomodoroControlReceiver = receiver
            ContextCompat.registerReceiver(
                this,
                receiver,
                IntentFilter(PomodoroNotificationService.ACTION_POMODORO_CONTROL),
                ContextCompat.RECEIVER_NOT_EXPORTED,
            )
        }

        windowModeChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WINDOW_MODE_CHANNEL)
        windowModeChannel?.setMethodCallHandler { call, result ->
            if (call.method == "getTopSafeAreaOverrideDp") {
                result.success(resolveTopSafeAreaOverrideDp(rootWindowInsetsCompat()))
            } else {
                result.notImplemented()
            }
        }
        window.decorView.post { refreshDesktopWindowInsets() }

        // If a shortcut was captured during cold start before engine attached, dispatch it
        if (initialShortcut != null) {
            channel?.invokeMethod("onShortcut", initialShortcut)
        }
    }

    override fun onDestroy() {
        if (activeWidgetChannel == widgetChannel) {
            activeWidgetChannel = null
        }
        if (activePomodoroWidgetChannel == pomodoroWidgetChannel) {
            activePomodoroWidgetChannel = null
        }
        if (activePomodoroNotificationChannel == pomodoroNotificationChannel) {
            activePomodoroNotificationChannel = null
        }
        pomodoroControlReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {}
            pomodoroControlReceiver = null
        }
        super.onDestroy()
    }

    private fun encodePaletteMap(raw: Any?): String? {
        val map = raw as? Map<*, *> ?: return null
        val json = JSONObject()
        for ((k, v) in map) {
            val key = k?.toString() ?: continue
            val value = (v as? Number)?.toInt() ?: continue
            json.put(key, value)
        }
        return json.toString()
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
        private val STRIP_TOP_INSET_TYPES = intArrayOf(
            WindowInsetsCompat.Type.statusBars(),
            WindowInsetsCompat.Type.navigationBars(),
        )

        private val CAP_TOP_INSET_TYPES = intArrayOf(
            WindowInsetsCompat.Type.systemGestures(),
            WindowInsetsCompat.Type.mandatorySystemGestures(),
            WindowInsetsCompat.Type.tappableElement(),
        )

        @Volatile
        internal var isForeground: Boolean = false

        /** Accessible from [TasksWidgetProvider] to forward toggle actions to Flutter when the engine is live. */
        @Volatile
        internal var activeWidgetChannel: MethodChannel? = null

        @Volatile
        internal var activePomodoroWidgetChannel: MethodChannel? = null

        @Volatile
        internal var activePomodoroNotificationChannel: MethodChannel? = null
    }
}
