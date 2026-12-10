package com.abhishek.zeta.zeta

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.content.res.Configuration
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject

/**
 * Thread-safe, synchronous state store for Tasks widget SharedPreferences.
 *
 * All mutations acquire [lock] and persist via [SharedPreferences.Editor.commit]
 * so `RemoteViews` and `RemoteViewsService` always observe committed state.
 * Callers on the main thread should dispatch mutations off the main thread
 * (e.g., `goAsync()` in `BroadcastReceiver` or `Dispatchers.IO` in coroutines).
 */
internal object TasksWidgetStateStore {
    private const val TAG = "TasksWidgetStateStore"
    internal val lock = Any()

    fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(
            TasksWidgetContract.PREFERENCES,
            Context.MODE_PRIVATE,
        )

    fun isSystemNightMode(context: Context): Boolean =
        (context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES

    fun getTasksJson(context: Context): String = getTasksJson(prefs(context))

    fun getTasksJson(prefs: SharedPreferences): String = synchronized(lock) {
        prefs.getString(TasksWidgetContract.KEY_TASKS, "[]") ?: "[]"
    }

    fun getTaskRows(context: Context): List<WidgetTaskRow> = getTaskRows(prefs(context))

    fun getTaskRows(prefs: SharedPreferences): List<WidgetTaskRow> =
        WidgetTaskRow.decode(getTasksJson(prefs))

    fun setTasksJson(context: Context, tasksJson: String): Boolean =
        setTasksJson(prefs(context), tasksJson)

    fun setTasksJson(prefs: SharedPreferences, tasksJson: String): Boolean = synchronized(lock) {
        val committed = prefs.edit()
            .putString(TasksWidgetContract.KEY_TASKS, tasksJson)
            .commit()
        if (!committed) {
            Log.w(TAG, "Failed to commit tasks JSON update")
        }
        committed
    }

    fun getExpandedTaskId(context: Context, appWidgetId: Int): String? =
        getExpandedTaskId(prefs(context), appWidgetId)

    fun getExpandedTaskId(prefs: SharedPreferences, appWidgetId: Int): String? {
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return null
        return synchronized(lock) {
            prefs.getString("${TasksWidgetContract.KEY_EXPANDED_TASK_PREFIX}$appWidgetId", null)
                ?.takeIf { it.isNotBlank() }
        }
    }

    fun setExpandedTaskId(context: Context, appWidgetId: Int, taskId: String?): Boolean =
        setExpandedTaskId(prefs(context), appWidgetId, taskId)

    fun setExpandedTaskId(
        prefs: SharedPreferences,
        appWidgetId: Int,
        taskId: String?,
    ): Boolean {
        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return false
        return synchronized(lock) {
            val key = "${TasksWidgetContract.KEY_EXPANDED_TASK_PREFIX}$appWidgetId"
            val editor = prefs.edit()
            if (taskId.isNullOrBlank()) {
                editor.remove(key)
            } else {
                editor.putString(key, taskId)
            }
            val committed = editor.commit()
            if (!committed) {
                Log.w(TAG, "Failed to commit expandedTaskId for widget $appWidgetId")
            }
            committed
        }
    }

    fun getPaletteGeneration(context: Context): Int = getPaletteGeneration(prefs(context))

    fun getPaletteGeneration(prefs: SharedPreferences): Int = synchronized(lock) {
        prefs.getInt(TasksWidgetContract.KEY_PALETTE_GENERATION, 0)
    }

    fun incrementPaletteGeneration(context: Context): Int =
        incrementPaletteGeneration(prefs(context))

    fun incrementPaletteGeneration(prefs: SharedPreferences): Int = synchronized(lock) {
        val next = prefs.getInt(TasksWidgetContract.KEY_PALETTE_GENERATION, 0) + 1
        val committed = prefs.edit()
            .putInt(TasksWidgetContract.KEY_PALETTE_GENERATION, next)
            .commit()
        if (!committed) {
            Log.w(TAG, "Failed to commit paletteGeneration=$next")
        }
        next
    }

    fun updateLastSystemNightMode(context: Context, isNight: Boolean): Boolean =
        updateLastSystemNightMode(prefs(context), isNight)

    fun updateLastSystemNightMode(prefs: SharedPreferences, isNight: Boolean): Boolean =
        synchronized(lock) {
            val nextGen = prefs.getInt(TasksWidgetContract.KEY_PALETTE_GENERATION, 0) + 1
            val committed = prefs.edit()
                .putBoolean(TasksWidgetContract.KEY_LAST_SYSTEM_NIGHT_MODE, isNight)
                .putInt(TasksWidgetContract.KEY_PALETTE_GENERATION, nextGen)
                .commit()
            if (!committed) {
                Log.w(TAG, "Failed to commit lastSystemNightMode=$isNight")
            }
            committed
        }

    fun toggleTaskLocally(
        context: Context,
        taskId: String,
        nowMs: Long = System.currentTimeMillis(),
    ): Boolean = toggleTaskLocally(prefs(context), taskId, nowMs)

    fun toggleTaskLocally(
        prefs: SharedPreferences,
        taskId: String,
        nowMs: Long = System.currentTimeMillis(),
    ): Boolean = synchronized(lock) {
        val raw = prefs.getString(TasksWidgetContract.KEY_TASKS, "[]") ?: "[]"
        val array = try {
            JSONArray(raw)
        } catch (e: Exception) {
            Log.e(TAG, "Malformed tasks JSON in toggleTaskLocally; preserving existing prefs", e)
            return@synchronized false
        }

        var newCompleted: Boolean? = null
        for (i in 0 until array.length()) {
            val obj = array.optJSONObject(i) ?: continue
            if (obj.optString("id") == taskId) {
                val toggled = !obj.optBoolean("completed", false)
                obj.put("completed", toggled)
                newCompleted = toggled
                break
            }
        }
        if (newCompleted == null) {
            Log.w(TAG, "Task $taskId not found in widget cache during toggle")
            return@synchronized false
        }

        val pendingRaw = prefs.getString(TasksWidgetContract.KEY_PENDING_TOGGLES, "[]") ?: "[]"
        val pendingArray = try {
            JSONArray(pendingRaw)
        } catch (e: Exception) {
            Log.w(TAG, "Malformed pending_toggles JSON; resetting queue for new toggle", e)
            JSONArray()
        }
        val updatedPending = JSONArray()
        for (i in 0 until pendingArray.length()) {
            val item = pendingArray.optJSONObject(i) ?: continue
            if (item.optString("taskId") != taskId) {
                updatedPending.put(item)
            }
        }
        updatedPending.put(
            JSONObject().apply {
                put("taskId", taskId)
                put("completed", newCompleted)
                put("updatedAtMs", nowMs)
            },
        )

        val committed = prefs.edit()
            .putString(TasksWidgetContract.KEY_TASKS, array.toString())
            .putString(TasksWidgetContract.KEY_PENDING_TOGGLES, updatedPending.toString())
            .commit()
        if (!committed) {
            Log.w(TAG, "Failed to commit toggleTaskLocally for taskId=$taskId")
        }
        committed
    }

    fun toggleSubtaskLocally(
        context: Context,
        taskId: String,
        subtaskId: String,
        nowMs: Long = System.currentTimeMillis(),
    ): Boolean = toggleSubtaskLocally(prefs(context), taskId, subtaskId, nowMs)

    fun toggleSubtaskLocally(
        prefs: SharedPreferences,
        taskId: String,
        subtaskId: String,
        nowMs: Long = System.currentTimeMillis(),
    ): Boolean = synchronized(lock) {
        val raw = prefs.getString(TasksWidgetContract.KEY_TASKS, "[]") ?: "[]"
        val array = try {
            JSONArray(raw)
        } catch (e: Exception) {
            Log.e(TAG, "Malformed tasks JSON in toggleSubtaskLocally; preserving existing prefs", e)
            return@synchronized false
        }

        var newCompleted: Boolean? = null
        for (i in 0 until array.length()) {
            val obj = array.optJSONObject(i) ?: continue
            if (obj.optString("id") != taskId) continue
            val subtaskItems = obj.optJSONArray("subtaskItems") ?: break
            var completedCount = 0
            for (j in 0 until subtaskItems.length()) {
                val sub = subtaskItems.optJSONObject(j) ?: continue
                val subCompleted = if (sub.optString("id") == subtaskId) {
                    val toggled = !sub.optBoolean("completed", false)
                    sub.put("completed", toggled)
                    newCompleted = toggled
                    toggled
                } else {
                    sub.optBoolean("completed", false)
                }
                if (subCompleted) completedCount++
            }
            if (subtaskItems.length() > 0) {
                obj.put("subtasks", "$completedCount/${subtaskItems.length()}")
                if (completedCount == subtaskItems.length()) {
                    obj.put("completed", true)
                }
            }
            break
        }
        if (newCompleted == null) {
            Log.w(TAG, "Subtask $subtaskId on task $taskId not found in widget cache during toggle")
            return@synchronized false
        }

        val pendingRaw = prefs.getString(TasksWidgetContract.KEY_PENDING_SUBTASK_TOGGLES, "[]") ?: "[]"
        val pendingArray = try {
            JSONArray(pendingRaw)
        } catch (e: Exception) {
            Log.w(TAG, "Malformed pending_subtask_toggles JSON; resetting queue for new toggle", e)
            JSONArray()
        }
        val updatedPending = JSONArray()
        for (i in 0 until pendingArray.length()) {
            val item = pendingArray.optJSONObject(i) ?: continue
            if (!(item.optString("taskId") == taskId && item.optString("subtaskId") == subtaskId)) {
                updatedPending.put(item)
            }
        }
        updatedPending.put(
            JSONObject().apply {
                put("taskId", taskId)
                put("subtaskId", subtaskId)
                put("completed", newCompleted)
                put("updatedAtMs", nowMs)
            },
        )

        val committed = prefs.edit()
            .putString(TasksWidgetContract.KEY_TASKS, array.toString())
            .putString(TasksWidgetContract.KEY_PENDING_SUBTASK_TOGGLES, updatedPending.toString())
            .commit()
        if (!committed) {
            Log.w(TAG, "Failed to commit toggleSubtaskLocally for taskId=$taskId subtaskId=$subtaskId")
        }
        committed
    }

    fun getPendingTaskToggles(context: Context): String = synchronized(lock) {
        prefs(context).getString(TasksWidgetContract.KEY_PENDING_TOGGLES, "[]") ?: "[]"
    }

    fun getPendingSubtaskToggles(context: Context): String = synchronized(lock) {
        prefs(context).getString(TasksWidgetContract.KEY_PENDING_SUBTASK_TOGGLES, "[]") ?: "[]"
    }

    fun hasPendingToggles(context: Context): Boolean = synchronized(lock) {
        val p = prefs(context)
        val pendingToggles = p.getString(TasksWidgetContract.KEY_PENDING_TOGGLES, "[]") ?: "[]"
        val pendingSubtasks = p.getString(TasksWidgetContract.KEY_PENDING_SUBTASK_TOGGLES, "[]") ?: "[]"
        (pendingToggles.isNotBlank() && pendingToggles != "[]") ||
            (pendingSubtasks.isNotBlank() && pendingSubtasks != "[]")
    }

    fun clearPendingToggles(context: Context, key: String, maxTimestampMs: Long): Boolean =
        clearPendingToggles(prefs(context), key, maxTimestampMs)

    fun clearPendingToggles(
        prefs: SharedPreferences,
        key: String,
        maxTimestampMs: Long,
    ): Boolean = synchronized(lock) {
        val raw = prefs.getString(key, "[]") ?: "[]"
        val arr = try {
            JSONArray(raw)
        } catch (e: Exception) {
            Log.e(TAG, "Malformed JSON for $key in clearPendingToggles; preserving existing prefs", e)
            return@synchronized false
        }
        val remaining = JSONArray()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            if (obj.optLong("updatedAtMs", 0L) > maxTimestampMs) {
                remaining.put(obj)
            }
        }
        val committed = prefs.edit()
            .putString(key, remaining.toString())
            .commit()
        if (!committed) {
            Log.w(TAG, "Failed to commit clearPendingToggles for key=$key")
        }
        committed
    }
}
