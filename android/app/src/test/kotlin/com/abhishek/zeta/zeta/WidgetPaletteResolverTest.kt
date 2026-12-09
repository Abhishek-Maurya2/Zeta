package com.abhishek.zeta.zeta

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test

class WidgetPaletteResolverTest {

    @Test
    fun resolveTasksPalette_respectsThemeModeAndSystemNight() {
        val prefs = InMemorySharedPreferences()
        val lightJson = JSONObject().put("bgColor", 0xFFFAFAFA.toInt()).put("fabColor", 0xFFEADDFF.toInt()).toString()
        val darkJson = JSONObject().put("bgColor", 0xFF121212.toInt()).put("fabColor", 0xFF4F378B.toInt()).toString()

        prefs.edit()
            .putString(TasksWidgetContract.KEY_LIGHT_PALETTE_JSON, lightJson)
            .putString(TasksWidgetContract.KEY_DARK_PALETTE_JSON, darkJson)
            .putString(TasksWidgetContract.KEY_THEME_MODE, "system")
            .commit()

        val systemLight = WidgetPaletteResolver.resolveTasksPalette(prefs, isSystemNight = false)
        assertEquals(0xFFFAFAFA.toInt(), systemLight.bgColor)
        assertEquals(0xFFEADDFF.toInt(), systemLight.fabColor)

        val systemDark = WidgetPaletteResolver.resolveTasksPalette(prefs, isSystemNight = true)
        assertEquals(0xFF121212.toInt(), systemDark.bgColor)
        assertEquals(0xFF4F378B.toInt(), systemDark.fabColor)

        prefs.edit().putString(TasksWidgetContract.KEY_THEME_MODE, "dark").commit()
        val forcedDark = WidgetPaletteResolver.resolveTasksPalette(prefs, isSystemNight = false)
        assertEquals(0xFF121212.toInt(), forcedDark.bgColor)

        prefs.edit().putString(TasksWidgetContract.KEY_THEME_MODE, "light").commit()
        val forcedLight = WidgetPaletteResolver.resolveTasksPalette(prefs, isSystemNight = true)
        assertEquals(0xFFFAFAFA.toInt(), forcedLight.bgColor)
    }

    @Test
    fun resolvePomodoroPalette_respectsThemeModeAndSystemNight() {
        val prefs = InMemorySharedPreferences()
        val lightJson = JSONObject().put("surfaceContainer", 0xFFE9F1FA.toInt()).toString()
        val darkJson = JSONObject().put("surfaceContainer", 0xFF1E2530.toInt()).toString()

        prefs.edit()
            .putString(PomodoroWidgetContract.KEY_LIGHT_PALETTE_JSON, lightJson)
            .putString(PomodoroWidgetContract.KEY_DARK_PALETTE_JSON, darkJson)
            .putString(PomodoroWidgetContract.KEY_THEME_MODE, "system")
            .commit()

        assertEquals(
            0xFFE9F1FA.toInt(),
            WidgetPaletteResolver.resolvePomodoroPalette(prefs, isSystemNight = false).surfaceContainer,
        )
        assertEquals(
            0xFF1E2530.toInt(),
            WidgetPaletteResolver.resolvePomodoroPalette(prefs, isSystemNight = true).surfaceContainer,
        )
    }

    @Test
    fun computeItemId_changesAcrossPaletteGenerations() {
        val idGen1 = TasksWidgetIdHasher.computeItemId(1, "task-42")
        val idGen2 = TasksWidgetIdHasher.computeItemId(2, "task-42")
        val subtaskGen1 = TasksWidgetIdHasher.computeItemId(1, "task-42::sub-1")

        assertNotEquals(idGen1, idGen2)
        assertNotEquals(idGen1, subtaskGen1)
    }
}
