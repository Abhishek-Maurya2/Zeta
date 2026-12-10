package com.abhishek.zeta.zeta

import android.appwidget.AppWidgetManager
import android.content.SharedPreferences
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors

class TasksWidgetStateStoreTest {

    @Test
    fun setExpandedTaskId_persistsAndClearsSynchronously() {
        val prefs = InMemorySharedPreferences()
        assertTrue(TasksWidgetStateStore.setExpandedTaskId(prefs, 42, "task-1"))
        assertEquals("task-1", TasksWidgetStateStore.getExpandedTaskId(prefs, 42))

        assertTrue(TasksWidgetStateStore.setExpandedTaskId(prefs, 42, null))
        assertNull(TasksWidgetStateStore.getExpandedTaskId(prefs, 42))
    }

    @Test
    fun setExpandedTaskId_ignoresInvalidWidgetId() {
        val prefs = InMemorySharedPreferences()
        assertFalse(
            TasksWidgetStateStore.setExpandedTaskId(
                prefs,
                AppWidgetManager.INVALID_APPWIDGET_ID,
                "task-1",
            ),
        )
        assertNull(
            TasksWidgetStateStore.getExpandedTaskId(
                prefs,
                AppWidgetManager.INVALID_APPWIDGET_ID,
            ),
        )
    }

    @Test
    fun toggleTaskLocally_updatesTaskAndQueuesPendingToggle() {
        val prefs = InMemorySharedPreferences()
        TasksWidgetStateStore.setTasksJson(
            prefs,
            """[{"id":"t1","title":"Buy milk","completed":false,"subtaskItems":[]}]""",
        )

        assertTrue(TasksWidgetStateStore.toggleTaskLocally(prefs, "t1", nowMs = 12345L))

        val rows = TasksWidgetStateStore.getTaskRows(prefs)
        assertEquals(1, rows.size)
        assertTrue(rows[0].completed)

        val pending = JSONArray(prefs.getString(TasksWidgetContract.KEY_PENDING_TOGGLES, "[]"))
        assertEquals(1, pending.length())
        assertEquals("t1", pending.getJSONObject(0).getString("taskId"))
        assertTrue(pending.getJSONObject(0).getBoolean("completed"))
        assertEquals(12345L, pending.getJSONObject(0).getLong("updatedAtMs"))
    }

    @Test
    fun toggleSubtaskLocally_updatesSubtaskCountAndQueuesPendingToggle() {
        val prefs = InMemorySharedPreferences()
        TasksWidgetStateStore.setTasksJson(
            prefs,
            """[{"id":"t1","title":"Trip","completed":false,"subtasks":"0/2","subtaskItems":[{"id":"s1","title":"Book","completed":false},{"id":"s2","title":"Pack","completed":false}]}]""",
        )

        assertTrue(TasksWidgetStateStore.toggleSubtaskLocally(prefs, "t1", "s1", nowMs = 999L))

        val rows = TasksWidgetStateStore.getTaskRows(prefs)
        assertEquals("1/2", rows[0].subtasks)
        assertTrue(rows[0].subtaskItems[0].completed)
        assertFalse(rows[0].subtaskItems[1].completed)

        val pending = JSONArray(prefs.getString(TasksWidgetContract.KEY_PENDING_SUBTASK_TOGGLES, "[]"))
        assertEquals(1, pending.length())
        assertEquals("t1", pending.getJSONObject(0).getString("taskId"))
        assertEquals("s1", pending.getJSONObject(0).getString("subtaskId"))
        assertTrue(pending.getJSONObject(0).getBoolean("completed"))
    }

    @Test
    fun toggleSubtaskLocally_marksParentCompletedWhenAllSubtasksDone() {
        val prefs = InMemorySharedPreferences()
        TasksWidgetStateStore.setTasksJson(
            prefs,
            """[{"id":"t1","title":"Trip","completed":false,"subtasks":"1/2","subtaskItems":[{"id":"s1","title":"Book","completed":true},{"id":"s2","title":"Pack","completed":false}]}]""",
        )

        assertTrue(TasksWidgetStateStore.toggleSubtaskLocally(prefs, "t1", "s2", nowMs = 1000L))

        val rows = TasksWidgetStateStore.getTaskRows(prefs)
        assertEquals("2/2", rows[0].subtasks)
        assertTrue(rows[0].completed)
        assertTrue(rows[0].subtaskItems[0].completed)
        assertTrue(rows[0].subtaskItems[1].completed)
    }

    @Test
    fun malformedJson_doesNotOverwriteValidPrefs() {
        val prefs = InMemorySharedPreferences()
        prefs.edit().putString(TasksWidgetContract.KEY_TASKS, "not-valid-json").commit()

        assertFalse(TasksWidgetStateStore.toggleTaskLocally(prefs, "t1"))
        assertEquals("not-valid-json", prefs.getString(TasksWidgetContract.KEY_TASKS, null))

        prefs.edit().putString(TasksWidgetContract.KEY_PENDING_TOGGLES, "corrupt").commit()
        assertFalse(
            TasksWidgetStateStore.clearPendingToggles(
                prefs,
                TasksWidgetContract.KEY_PENDING_TOGGLES,
                Long.MAX_VALUE,
            ),
        )
        assertEquals("corrupt", prefs.getString(TasksWidgetContract.KEY_PENDING_TOGGLES, null))
    }

    @Test
    fun concurrentToggleMutations_preserveAllTasks() {
        val prefs = InMemorySharedPreferences()
        val initial = JSONArray().apply {
            for (i in 0 until 20) {
                put(
                    org.json.JSONObject().apply {
                        put("id", "task-$i")
                        put("title", "Task $i")
                        put("completed", false)
                    },
                )
            }
        }
        TasksWidgetStateStore.setTasksJson(prefs, initial.toString())

        val pool = Executors.newFixedThreadPool(4)
        val latch = CountDownLatch(20)
        for (i in 0 until 20) {
            pool.submit {
                try {
                    TasksWidgetStateStore.toggleTaskLocally(prefs, "task-$i", nowMs = 1000L + i)
                } finally {
                    latch.countDown()
                }
            }
        }
        latch.await()
        pool.shutdown()

        val rows = TasksWidgetStateStore.getTaskRows(prefs)
        assertEquals(20, rows.size)
        assertTrue(rows.all { it.completed })
        val pending = JSONArray(prefs.getString(TasksWidgetContract.KEY_PENDING_TOGGLES, "[]"))
        assertEquals(20, pending.length())
    }

    @Test
    fun updateLastSystemNightMode_incrementsPaletteGeneration() {
        val prefs = InMemorySharedPreferences()
        assertEquals(0, TasksWidgetStateStore.getPaletteGeneration(prefs))
        assertTrue(TasksWidgetStateStore.updateLastSystemNightMode(prefs, isNight = true))
        assertEquals(1, TasksWidgetStateStore.getPaletteGeneration(prefs))
        assertTrue(prefs.getBoolean(TasksWidgetContract.KEY_LAST_SYSTEM_NIGHT_MODE, false))
    }
}

internal class InMemorySharedPreferences : SharedPreferences {
    private val data = LinkedHashMap<String, Any?>()
    private val listeners = LinkedHashSet<SharedPreferences.OnSharedPreferenceChangeListener>()

    @Synchronized
    override fun getAll(): MutableMap<String, *> = HashMap(data)

    @Synchronized
    override fun getString(key: String?, defValue: String?): String? =
        (data[key] as? String) ?: defValue

    @Suppress("UNCHECKED_CAST")
    @Synchronized
    override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? =
        (data[key] as? Set<String>)?.toMutableSet() ?: defValues

    @Synchronized
    override fun getInt(key: String?, defValue: Int): Int = (data[key] as? Int) ?: defValue

    @Synchronized
    override fun getLong(key: String?, defValue: Long): Long = (data[key] as? Long) ?: defValue

    @Synchronized
    override fun getFloat(key: String?, defValue: Float): Float = (data[key] as? Float) ?: defValue

    @Synchronized
    override fun getBoolean(key: String?, defValue: Boolean): Boolean =
        (data[key] as? Boolean) ?: defValue

    @Synchronized
    override fun contains(key: String?): Boolean = data.containsKey(key)

    override fun edit(): SharedPreferences.Editor = EditorImpl()

    @Synchronized
    override fun registerOnSharedPreferenceChangeListener(
        listener: SharedPreferences.OnSharedPreferenceChangeListener?,
    ) {
        if (listener != null) listeners.add(listener)
    }

    @Synchronized
    override fun unregisterOnSharedPreferenceChangeListener(
        listener: SharedPreferences.OnSharedPreferenceChangeListener?,
    ) {
        listeners.remove(listener)
    }

    private inner class EditorImpl : SharedPreferences.Editor {
        private val pending = LinkedHashMap<String, Any?>()
        private var clearRequested = false

        override fun putString(key: String?, value: String?) = apply {
            if (key != null) pending[key] = value
        }

        override fun putStringSet(key: String?, values: MutableSet<String>?) = apply {
            if (key != null) pending[key] = values?.toSet()
        }

        override fun putInt(key: String?, value: Int) = apply {
            if (key != null) pending[key] = value
        }

        override fun putLong(key: String?, value: Long) = apply {
            if (key != null) pending[key] = value
        }

        override fun putFloat(key: String?, value: Float) = apply {
            if (key != null) pending[key] = value
        }

        override fun putBoolean(key: String?, value: Boolean) = apply {
            if (key != null) pending[key] = value
        }

        override fun remove(key: String?) = apply {
            if (key != null) pending[key] = REMOVE_SENTINEL
        }

        override fun clear() = apply {
            clearRequested = true
        }

        override fun commit(): Boolean {
            synchronized(this@InMemorySharedPreferences) {
                if (clearRequested) data.clear()
                for ((k, v) in pending) {
                    if (v === REMOVE_SENTINEL) {
                        data.remove(k)
                    } else {
                        data[k] = v
                    }
                }
            }
            return true
        }

        override fun apply() {
            commit()
        }
    }

    private companion object {
        val REMOVE_SENTINEL = Any()
    }
}
