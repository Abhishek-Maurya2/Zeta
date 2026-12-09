package com.abhishek.zeta.zeta

import android.appwidget.AppWidgetManager
import android.content.Intent
import android.util.Log
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import org.json.JSONArray

internal object TasksWidgetIdHasher {
    private const val FNV_OFFSET_BASIS_32 = 0x811c9dc5.toInt()
    private const val FNV_PRIME_32 = 0x01000193

    fun stableHash32(key: String): Int {
        var hash = FNV_OFFSET_BASIS_32
        for (i in key.indices) {
            hash = hash xor key[i].code
            hash *= FNV_PRIME_32
        }
        return hash
    }

    /**
     * Mixes [paletteGeneration] into the upper 32 bits of the 64-bit item ID so
     * launcher RemoteViews caches never serve stale-colored rows across theme changes.
     */
    fun computeItemId(paletteGeneration: Int, key: String): Long =
        (paletteGeneration.toLong() shl 32) or (stableHash32(key).toLong() and 0xFFFFFFFFL)
}

class TasksWidgetRemoteViewsService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        val appWidgetId = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        )
        return TasksWidgetFactory(this, appWidgetId)
    }
}

private class TasksWidgetFactory(
    private val context: TasksWidgetRemoteViewsService,
    private val appWidgetId: Int,
) : RemoteViewsService.RemoteViewsFactory {
    private var rows: List<WidgetTaskRow> = emptyList()
    private var activeParentTask: WidgetTaskRow? = null
    private var subtaskRows: List<WidgetSubtaskRow> = emptyList()
    private var palette = TasksWidgetProvider.widgetPalette(context)
    private var paletteGeneration: Int = 0

    override fun onCreate() = Unit

    override fun onDataSetChanged() {
        val allTasks = TasksWidgetStateStore.getTaskRows(context)
        val expandedId = TasksWidgetStateStore.getExpandedTaskId(context, appWidgetId)
        val parent = if (expandedId != null) {
            allTasks.firstOrNull { it.id == expandedId && it.subtaskItems.isNotEmpty() }
        } else {
            null
        }
        if (parent != null) {
            activeParentTask = parent
            subtaskRows = parent.subtaskItems
            rows = emptyList()
        } else {
            activeParentTask = null
            subtaskRows = emptyList()
            rows = allTasks
        }
        palette = TasksWidgetProvider.widgetPalette(context)
        paletteGeneration = TasksWidgetStateStore.getPaletteGeneration(context)
    }

    override fun onDestroy() {
        rows = emptyList()
        activeParentTask = null
        subtaskRows = emptyList()
    }

    override fun getCount(): Int = if (activeParentTask != null) subtaskRows.size else rows.size

    override fun getViewAt(position: Int): RemoteViews? {
        val parent = activeParentTask
        if (parent != null) {
            val subtask = subtaskRows.getOrNull(position) ?: return null
            return TasksWidgetProvider.bindSubtaskRow(context, parent, subtask, palette)
        }
        val row = rows.getOrNull(position) ?: return null
        return TasksWidgetProvider.bindTaskRow(context, row, palette)
    }

    override fun getLoadingView(): RemoteViews? = null
    override fun getViewTypeCount(): Int = 1

    override fun getItemId(position: Int): Long {
        val parent = activeParentTask
        val key = if (parent != null) {
            val subId = subtaskRows.getOrNull(position)?.id ?: return position.toLong()
            "${parent.id}::$subId"
        } else {
            rows.getOrNull(position)?.id ?: return position.toLong()
        }
        return TasksWidgetIdHasher.computeItemId(paletteGeneration, key)
    }

    override fun hasStableIds(): Boolean = true
}

internal data class WidgetSubtaskRow(
    val id: String,
    val title: String,
    val completed: Boolean,
)

internal data class WidgetTaskRow(
    val id: String,
    val title: String,
    val due: String,
    val isDue: Boolean,
    val subtasks: String,
    val subtaskItems: List<WidgetSubtaskRow>,
    val completed: Boolean,
) {
    companion object {
        private const val TAG = "WidgetTaskRow"

        fun decode(json: String): List<WidgetTaskRow> = runCatching {
            val array = JSONArray(json)
            (0 until array.length()).mapNotNull { index ->
                val item = array.optJSONObject(index) ?: return@mapNotNull null
                val id = item.optString("id")
                if (id.isBlank()) return@mapNotNull null
                val rawSubtasks = item.optJSONArray("subtaskItems")
                val subtaskItems = if (rawSubtasks != null) {
                    (0 until rawSubtasks.length()).mapNotNull { subIndex ->
                        val sub = rawSubtasks.optJSONObject(subIndex) ?: return@mapNotNull null
                        val subId = sub.optString("id")
                        if (subId.isBlank()) return@mapNotNull null
                        WidgetSubtaskRow(
                            id = subId,
                            title = sub.optString("title", "Subtask"),
                            completed = sub.optBoolean("completed", false),
                        )
                    }
                } else {
                    emptyList()
                }
                WidgetTaskRow(
                    id = id,
                    title = item.optString("title", "Task"),
                    due = item.optString("due", ""),
                    isDue = item.optBoolean("isDue", false),
                    subtasks = item.optString("subtasks", ""),
                    subtaskItems = subtaskItems,
                    completed = item.optBoolean("completed", false),
                )
            }
        }.onFailure { error ->
            Log.e(TAG, "Failed to decode tasks widget JSON", error)
        }.getOrDefault(emptyList())
    }
}
