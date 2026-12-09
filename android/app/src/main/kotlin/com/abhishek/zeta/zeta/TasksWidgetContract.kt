package com.abhishek.zeta.zeta

import android.content.Context
import android.os.Build
import android.util.Log
import org.json.JSONObject

internal object TasksWidgetContract {
    const val PREFERENCES = "zeta_tasks_widget"
    const val KEY_TASKS = "tasks"
    const val KEY_PENDING_TOGGLES = "pending_toggles"
    const val KEY_PENDING_SUBTASK_TOGGLES = "pending_subtask_toggles"
    const val KEY_EXPANDED_TASK_PREFIX = "expanded_task_id_"
    const val KEY_SECONDARY_CONTAINER = "secondary_container"
    const val KEY_ON_SECONDARY_CONTAINER = "on_secondary_container"
    const val KEY_TERTIARY_CONTAINER = "tertiary_container"
    const val KEY_ON_TERTIARY_CONTAINER = "on_tertiary_container"
    const val KEY_SURFACE_CONTAINER = "surface_container"
    const val KEY_ROW_CARD = "row_card"
    const val KEY_PRIMARY = "primary"
    const val KEY_ON_PRIMARY = "on_primary"
    const val KEY_PRIMARY_CONTAINER = "primary_container"
    const val KEY_ON_PRIMARY_CONTAINER = "on_primary_container"
    const val KEY_ON_SURFACE = "on_surface"
    const val KEY_ON_SURFACE_VARIANT = "on_surface_variant"
    const val KEY_BG_COLOR = "bg_color"
    const val KEY_CARD_COLOR = "card_color"
    const val KEY_CARD_ON_COLOR = "card_on_color"
    const val KEY_CARD_META_COLOR = "card_meta_color"
    const val KEY_PENDING_CARD_COLOR = "pending_card_color"
    const val KEY_PENDING_CARD_ON_COLOR = "pending_card_on_color"
    const val KEY_PENDING_CARD_META_COLOR = "pending_card_meta_color"
    const val KEY_FAB_COLOR = "fab_color"
    const val KEY_FAB_ON_COLOR = "fab_on_color"
    const val KEY_THEME_MODE = "theme_mode"
    const val KEY_LIGHT_PALETTE_JSON = "light_palette_json"
    const val KEY_DARK_PALETTE_JSON = "dark_palette_json"
    const val KEY_TITLE_FONT_SIZE = "title_font_size"
    const val KEY_META_FONT_SIZE = "meta_font_size"
    const val KEY_LAST_DEVICE_ACCENT_COLOR = "last_device_accent_color"
    const val KEY_PALETTE_GENERATION = "palette_generation"
    const val KEY_LAST_SYSTEM_NIGHT_MODE = "last_system_night_mode"

    const val EXTRA_ACTION = "zeta_widget_action"
    const val EXTRA_TASK_ID = "zeta_widget_task_id"
    const val EXTRA_SUBTASK_ID = "zeta_widget_subtask_id"

    const val ACTION_CREATE = "create"
    const val ACTION_EDIT = "edit"
    const val ACTION_TOGGLE = "toggle"
    const val ACTION_OPEN_SUBTASKS = "openSubtasks"
    const val ACTION_CLOSE_SUBTASKS = "closeSubtasks"
    const val ACTION_TOGGLE_SUBTASK = "toggleSubtask"
    const val ACTION_CONFIGURE = "configure"
}

internal object WidgetPaletteStore {
    private const val TAG = "WidgetPaletteStore"

    fun encodePaletteMap(raw: Any?): String? {
        val map = raw as? Map<*, *> ?: return null
        val json = JSONObject()
        for ((k, v) in map) {
            val key = k?.toString() ?: continue
            val value = (v as? Number)?.toInt() ?: continue
            json.put(key, value)
        }
        return json.toString()
    }

    fun hasDeviceAccentChanged(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return false
        val current = TasksWidgetProvider.deviceAccentColor(context) ?: return false
        val prefs = TasksWidgetStateStore.prefs(context)
        return synchronized(TasksWidgetStateStore.lock) {
            if (!prefs.contains(TasksWidgetContract.KEY_LAST_DEVICE_ACCENT_COLOR)) return@synchronized true
            prefs.getInt(TasksWidgetContract.KEY_LAST_DEVICE_ACCENT_COLOR, 0) != current
        }
    }

    fun hasSystemNightModeChanged(context: Context): Boolean {
        val currentNight = TasksWidgetStateStore.isSystemNightMode(context)
        val tasksPrefs = TasksWidgetStateStore.prefs(context)
        val pomodoroPrefs = context.applicationContext.getSharedPreferences(
            PomodoroWidgetContract.PREFERENCES,
            Context.MODE_PRIVATE,
        )
        val tasksSystem = tasksPrefs.getString(TasksWidgetContract.KEY_THEME_MODE, "system") == "system"
        val pomodoroSystem = pomodoroPrefs.getString(PomodoroWidgetContract.KEY_THEME_MODE, "system") == "system"
        if (!tasksSystem && !pomodoroSystem) return false
        return synchronized(TasksWidgetStateStore.lock) {
            if (!tasksPrefs.contains(TasksWidgetContract.KEY_LAST_SYSTEM_NIGHT_MODE)) {
                return@synchronized true
            }
            tasksPrefs.getBoolean(TasksWidgetContract.KEY_LAST_SYSTEM_NIGHT_MODE, currentNight) != currentNight
        }
    }

    fun hasCachedLightAndDarkPalettes(context: Context): Boolean {
        val tasksPrefs = TasksWidgetStateStore.prefs(context)
        val hasTasksCached = !tasksPrefs.getString(TasksWidgetContract.KEY_LIGHT_PALETTE_JSON, null).isNullOrBlank() &&
            !tasksPrefs.getString(TasksWidgetContract.KEY_DARK_PALETTE_JSON, null).isNullOrBlank()
        val pomodoroPrefs = context.applicationContext.getSharedPreferences(
            PomodoroWidgetContract.PREFERENCES,
            Context.MODE_PRIVATE,
        )
        val hasPomodoroCached = !pomodoroPrefs.getString(PomodoroWidgetContract.KEY_LIGHT_PALETTE_JSON, null).isNullOrBlank() &&
            !pomodoroPrefs.getString(PomodoroWidgetContract.KEY_DARK_PALETTE_JSON, null).isNullOrBlank()
        return hasTasksCached || hasPomodoroCached
    }

    fun updateTasksWidgetPreferences(
        context: Context,
        args: Map<*, *>,
        includeTasks: Boolean,
        deviceAccentColor: Int? = TasksWidgetProvider.deviceAccentColor(context),
    ) {
        val prefs = TasksWidgetStateStore.prefs(context)
        val isNight = TasksWidgetStateStore.isSystemNightMode(context)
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

        synchronized(TasksWidgetStateStore.lock) {
            val nextGen = prefs.getInt(TasksWidgetContract.KEY_PALETTE_GENERATION, 0) + 1
            val editor = prefs.edit()
            if (includeTasks) {
                editor.putString(TasksWidgetContract.KEY_TASKS, args["tasks"]?.toString() ?: "[]")
            }
            editor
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
                .putInt(TasksWidgetContract.KEY_PALETTE_GENERATION, nextGen)
                .putBoolean(TasksWidgetContract.KEY_LAST_SYSTEM_NIGHT_MODE, isNight)
            encodePaletteMap(args["light"])?.let {
                editor.putString(TasksWidgetContract.KEY_LIGHT_PALETTE_JSON, it)
            }
            encodePaletteMap(args["dark"])?.let {
                editor.putString(TasksWidgetContract.KEY_DARK_PALETTE_JSON, it)
            }
            if (deviceAccentColor != null) {
                editor.putInt(TasksWidgetContract.KEY_LAST_DEVICE_ACCENT_COLOR, deviceAccentColor)
            }
            if (!editor.commit()) {
                Log.w(TAG, "Failed to commit Tasks widget preferences")
            }
        }
    }

    fun updatePomodoroWidgetPreferences(
        context: Context,
        args: Map<*, *>,
        includeTimerState: Boolean,
        deviceAccentColor: Int? = TasksWidgetProvider.deviceAccentColor(context),
    ) {
        val prefs = context.applicationContext.getSharedPreferences(
            PomodoroWidgetContract.PREFERENCES,
            Context.MODE_PRIVATE,
        )
        val tasksPrefs = TasksWidgetStateStore.prefs(context)
        val isNight = TasksWidgetStateStore.isSystemNightMode(context)

        synchronized(TasksWidgetStateStore.lock) {
            val editor = prefs.edit()
            if (includeTimerState) {
                editor
                    .putBoolean(PomodoroWidgetContract.KEY_IS_RUNNING, args["isRunning"] as? Boolean ?: false)
                    .putBoolean(PomodoroWidgetContract.KEY_IS_COUNT_UP, args["isCountUp"] as? Boolean ?: false)
                    .putInt(PomodoroWidgetContract.KEY_TIME_LEFT_SECONDS, (args["timeLeftSeconds"] as? Number)?.toInt() ?: 1500)
                    .putInt(PomodoroWidgetContract.KEY_ELAPSED_SECONDS, (args["elapsedSeconds"] as? Number)?.toInt() ?: 0)
                    .putInt(PomodoroWidgetContract.KEY_TOTAL_DURATION_SECONDS, (args["totalDurationSeconds"] as? Number)?.toInt() ?: 1500)
                    .putLong(PomodoroWidgetContract.KEY_TARGET_END_EPOCH_MS, (args["targetEndEpochMs"] as? Number)?.toLong() ?: 0L)
                    .putString(PomodoroWidgetContract.KEY_MODE, args["mode"]?.toString() ?: "focus")
                    .putString(PomodoroWidgetContract.KEY_MODE_LABEL, args["modeLabel"]?.toString() ?: "Focus")
                    .putString(PomodoroWidgetContract.KEY_SESSION_TITLE, args["sessionTitle"]?.toString() ?: "")
            }
            editor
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
            if (!editor.commit()) {
                Log.w(TAG, "Failed to commit Pomodoro widget preferences")
            }

            // Keep shared accent/night-mode tracking in sync even if only Pomodoro widget is active.
            val trackingEditor = tasksPrefs.edit()
                .putBoolean(TasksWidgetContract.KEY_LAST_SYSTEM_NIGHT_MODE, isNight)
            if (deviceAccentColor != null) {
                trackingEditor.putInt(TasksWidgetContract.KEY_LAST_DEVICE_ACCENT_COLOR, deviceAccentColor)
            }
            if (!trackingEditor.commit()) {
                Log.w(TAG, "Failed to commit shared accent/night-mode tracking")
            }
        }
    }
}
