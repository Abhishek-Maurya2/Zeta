package com.abhishek.zeta.zeta

import android.content.SharedPreferences
import android.graphics.Color
import org.json.JSONObject

internal data class WidgetPalette(
    val secondaryContainer: Int,
    val onSecondaryContainer: Int,
    val tertiaryContainer: Int,
    val onTertiaryContainer: Int,
    val surfaceContainer: Int,
    val rowCard: Int,
    val primary: Int,
    val onPrimary: Int,
    val primaryContainer: Int,
    val onPrimaryContainer: Int,
    val onSurface: Int,
    val onSurfaceVariant: Int,
    val bgColor: Int,
    val cardColor: Int,
    val cardOnColor: Int,
    val cardMetaColor: Int,
    val pendingCardColor: Int,
    val pendingCardOnColor: Int,
    val pendingCardMetaColor: Int,
    val fabColor: Int,
    val fabOnColor: Int,
    val titleFontSizeSp: Float,
    val metaFontSizeSp: Float,
)

internal data class PomodoroPalette(
    val surfaceContainer: Int,
    val onSurface: Int,
    val primaryContainer: Int,
    val onPrimaryContainer: Int,
    val secondaryContainer: Int,
    val onSecondaryContainer: Int,
)

/**
 * Pure Kotlin palette resolver for Tasks and Pomodoro home-screen widgets.
 * Separated from `RemoteViews` so resolution logic can be unit-tested on the JVM.
 */
internal object WidgetPaletteResolver {
    fun shouldUseDark(themeMode: String?, isSystemNight: Boolean): Boolean = when (themeMode) {
        "dark" -> true
        "light" -> false
        else -> isSystemNight
    }

    fun resolveTasksPalette(
        prefs: SharedPreferences,
        isSystemNight: Boolean,
    ): WidgetPalette {
        val useDark = shouldUseDark(
            prefs.getString(TasksWidgetContract.KEY_THEME_MODE, "system"),
            isSystemNight,
        )
        val paletteJsonKey = if (useDark) {
            TasksWidgetContract.KEY_DARK_PALETTE_JSON
        } else {
            TasksWidgetContract.KEY_LIGHT_PALETTE_JSON
        }
        val paletteJson = prefs.getString(paletteJsonKey, null)?.let { raw ->
            runCatching { JSONObject(raw) }.getOrNull()
        }

        fun resolveColor(jsonKey: String, prefKey: String, defaultColor: Int): Int {
            if (paletteJson != null && paletteJson.has(jsonKey)) {
                return paletteJson.optInt(jsonKey, defaultColor)
            }
            return prefs.getInt(prefKey, defaultColor)
        }

        val secondaryContainer = resolveColor(
            "secondaryContainer",
            TasksWidgetContract.KEY_SECONDARY_CONTAINER,
            if (useDark) 0xFF4A4458.toInt() else 0xFFE8DEF8.toInt(),
        )
        val onSecondaryContainer = resolveColor(
            "onSecondaryContainer",
            TasksWidgetContract.KEY_ON_SECONDARY_CONTAINER,
            if (useDark) 0xFFE8DEF8.toInt() else 0xFF1D192B.toInt(),
        )
        val tertiaryContainer = resolveColor(
            "tertiaryContainer",
            TasksWidgetContract.KEY_TERTIARY_CONTAINER,
            if (useDark) 0xFF3B4D3B.toInt() else 0xFFDCEFD4.toInt(),
        )
        val onTertiaryContainer = resolveColor(
            "onTertiaryContainer",
            TasksWidgetContract.KEY_ON_TERTIARY_CONTAINER,
            if (useDark) 0xFFDCEFD4.toInt() else 0xFF131F12.toInt(),
        )
        val surfaceContainer = resolveColor(
            "surfaceContainer",
            TasksWidgetContract.KEY_SURFACE_CONTAINER,
            secondaryContainer,
        )
        val rowCard = resolveColor(
            "rowCardColor",
            TasksWidgetContract.KEY_ROW_CARD,
            if (useDark) 0xFF2B2930.toInt() else Color.WHITE,
        )
        val primary = resolveColor(
            "primary",
            TasksWidgetContract.KEY_PRIMARY,
            if (useDark) 0xFFD0BCFF.toInt() else 0xFF6750A4.toInt(),
        )
        val onPrimary = resolveColor(
            "onPrimary",
            TasksWidgetContract.KEY_ON_PRIMARY,
            if (useDark) 0xFF381E72.toInt() else Color.WHITE,
        )
        val primaryContainer = resolveColor(
            "primaryContainer",
            TasksWidgetContract.KEY_PRIMARY_CONTAINER,
            if (useDark) 0xFF4F378B.toInt() else 0xFFEADDFF.toInt(),
        )
        val onPrimaryContainer = resolveColor(
            "onPrimaryContainer",
            TasksWidgetContract.KEY_ON_PRIMARY_CONTAINER,
            if (useDark) 0xFFEADDFF.toInt() else 0xFF21005D.toInt(),
        )
        val onSurface = resolveColor(
            "onSurface",
            TasksWidgetContract.KEY_ON_SURFACE,
            if (useDark) 0xFFE6E0E9.toInt() else 0xFF1D1B20.toInt(),
        )
        val onSurfaceVariant = resolveColor(
            "onSurfaceVariant",
            TasksWidgetContract.KEY_ON_SURFACE_VARIANT,
            if (useDark) 0xFFCAC4D0.toInt() else 0xFF49454F.toInt(),
        )
        val bgColor = resolveColor(
            "bgColor",
            TasksWidgetContract.KEY_BG_COLOR,
            rowCard,
        )
        val cardColor = resolveColor(
            "cardColor",
            TasksWidgetContract.KEY_CARD_COLOR,
            surfaceContainer,
        )
        val cardOnColor = resolveColor(
            "cardOnColor",
            TasksWidgetContract.KEY_CARD_ON_COLOR,
            onSurface,
        )
        val cardMetaColor = resolveColor(
            "cardMetaColor",
            TasksWidgetContract.KEY_CARD_META_COLOR,
            onSurfaceVariant,
        )
        val pendingCardColor = resolveColor(
            "pendingCardColor",
            TasksWidgetContract.KEY_PENDING_CARD_COLOR,
            tertiaryContainer,
        )
        val pendingCardOnColor = resolveColor(
            "pendingCardOnColor",
            TasksWidgetContract.KEY_PENDING_CARD_ON_COLOR,
            onTertiaryContainer,
        )
        val pendingCardMetaColor = resolveColor(
            "pendingCardMetaColor",
            TasksWidgetContract.KEY_PENDING_CARD_META_COLOR,
            pendingCardOnColor,
        )
        val fabColor = resolveColor(
            "fabColor",
            TasksWidgetContract.KEY_FAB_COLOR,
            primaryContainer,
        )
        val fabOnColor = resolveColor(
            "fabOnColor",
            TasksWidgetContract.KEY_FAB_ON_COLOR,
            onPrimaryContainer,
        )
        val titleFontSizeSp = prefs.getFloat(TasksWidgetContract.KEY_TITLE_FONT_SIZE, 17f)
        val metaFontSizeSp = prefs.getFloat(TasksWidgetContract.KEY_META_FONT_SIZE, 15f)
        return WidgetPalette(
            secondaryContainer = secondaryContainer,
            onSecondaryContainer = onSecondaryContainer,
            tertiaryContainer = tertiaryContainer,
            onTertiaryContainer = onTertiaryContainer,
            surfaceContainer = surfaceContainer,
            rowCard = rowCard,
            primary = primary,
            onPrimary = onPrimary,
            primaryContainer = primaryContainer,
            onPrimaryContainer = onPrimaryContainer,
            onSurface = onSurface,
            onSurfaceVariant = onSurfaceVariant,
            bgColor = bgColor,
            cardColor = cardColor,
            cardOnColor = cardOnColor,
            cardMetaColor = cardMetaColor,
            pendingCardColor = pendingCardColor,
            pendingCardOnColor = pendingCardOnColor,
            pendingCardMetaColor = pendingCardMetaColor,
            fabColor = fabColor,
            fabOnColor = fabOnColor,
            titleFontSizeSp = titleFontSizeSp,
            metaFontSizeSp = metaFontSizeSp,
        )
    }

    fun resolvePomodoroPalette(
        prefs: SharedPreferences,
        isSystemNight: Boolean,
    ): PomodoroPalette {
        val useDark = shouldUseDark(
            prefs.getString(PomodoroWidgetContract.KEY_THEME_MODE, "system"),
            isSystemNight,
        )
        val paletteJsonKey = if (useDark) {
            PomodoroWidgetContract.KEY_DARK_PALETTE_JSON
        } else {
            PomodoroWidgetContract.KEY_LIGHT_PALETTE_JSON
        }
        val paletteJson = prefs.getString(paletteJsonKey, null)?.let { raw ->
            runCatching { JSONObject(raw) }.getOrNull()
        }

        fun resolveColor(jsonKey: String, prefKey: String, defaultColor: Int): Int {
            if (paletteJson != null && paletteJson.has(jsonKey)) {
                return paletteJson.optInt(jsonKey, defaultColor)
            }
            return prefs.getInt(prefKey, defaultColor)
        }

        return PomodoroPalette(
            surfaceContainer = resolveColor(
                "surfaceContainer",
                PomodoroWidgetContract.KEY_SURFACE_CONTAINER,
                if (useDark) 0xFF1E2530.toInt() else 0xFFE9F1FA.toInt(),
            ),
            onSurface = resolveColor(
                "onSurface",
                PomodoroWidgetContract.KEY_ON_SURFACE,
                if (useDark) 0xFFE2E8F0.toInt() else 0xFF1D3549.toInt(),
            ),
            primaryContainer = resolveColor(
                "primaryContainer",
                PomodoroWidgetContract.KEY_PRIMARY_CONTAINER,
                if (useDark) 0xFF2B4C7E.toInt() else 0xFFCDE5FF.toInt(),
            ),
            onPrimaryContainer = resolveColor(
                "onPrimaryContainer",
                PomodoroWidgetContract.KEY_ON_PRIMARY_CONTAINER,
                if (useDark) 0xFFD6E3FF.toInt() else 0xFF001D36.toInt(),
            ),
            secondaryContainer = resolveColor(
                "secondaryContainer",
                PomodoroWidgetContract.KEY_SECONDARY_CONTAINER,
                if (useDark) 0xFF383654.toInt() else 0xFFE6DFFF.toInt(),
            ),
            onSecondaryContainer = resolveColor(
                "onSecondaryContainer",
                PomodoroWidgetContract.KEY_ON_SECONDARY_CONTAINER,
                if (useDark) 0xFFE4DFFF.toInt() else 0xFF211842.toInt(),
            ),
        )
    }
}
