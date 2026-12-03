package com.abhishek.zeta.zeta

internal object PomodoroWidgetContract {
    const val PREFERENCES = "zeta_pomodoro_widget"

    // Timer state
    const val KEY_IS_RUNNING = "is_running"
    const val KEY_IS_COUNT_UP = "is_count_up"
    const val KEY_TIME_LEFT_SECONDS = "time_left_seconds"
    const val KEY_ELAPSED_SECONDS = "elapsed_seconds"
    const val KEY_TOTAL_DURATION_SECONDS = "total_duration_seconds"
    const val KEY_TARGET_END_EPOCH_MS = "target_end_epoch_ms"
    const val KEY_MODE = "mode"
    const val KEY_MODE_LABEL = "mode_label"
    const val KEY_SESSION_TITLE = "session_title"

    // Material 3 Expressive dynamic colors
    const val KEY_SURFACE_CONTAINER = "surface_container"
    const val KEY_ON_SURFACE = "on_surface"
    const val KEY_PRIMARY_CONTAINER = "primary_container"
    const val KEY_ON_PRIMARY_CONTAINER = "on_primary_container"
    const val KEY_SECONDARY_CONTAINER = "secondary_container"
    const val KEY_ON_SECONDARY_CONTAINER = "on_secondary_container"
    const val KEY_TERTIARY_CONTAINER = "tertiary_container"
    const val KEY_ON_TERTIARY_CONTAINER = "on_tertiary_container"
    const val KEY_THEME_MODE = "theme_mode"
    const val KEY_LIGHT_PALETTE_JSON = "light_palette_json"
    const val KEY_DARK_PALETTE_JSON = "dark_palette_json"

    // Intent extras & actions
    const val EXTRA_ACTION = "zeta_pomodoro_widget_action"
    const val ACTION_TOGGLE_PLAY_PAUSE = "togglePlayPause"
    const val ACTION_RESET = "reset"
    const val ACTION_SKIP_NEXT = "skipNext"
    const val ACTION_OPEN_POMODORO = "openPomodoro"
    const val BROADCAST_WIDGET_CLICK = "com.abhishek.zeta.POMODORO_WIDGET_CLICK"
}
