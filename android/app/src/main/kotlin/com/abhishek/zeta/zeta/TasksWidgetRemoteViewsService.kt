package com.abhishek.zeta.zeta

import android.appwidget.AppWidgetManager
import android.content.Intent
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import android.view.View
import org.json.JSONArray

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

    override fun onCreate() = Unit

    override fun onDataSetChanged() {
        val allTasks = TasksWidgetProvider.taskRows(context)
        val expandedId = TasksWidgetProvider.expandedTaskId(context, appWidgetId)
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
            return bindSubtaskRow(parent, subtask)
        }
        val row = rows.getOrNull(position) ?: return null
        val views = RemoteViews(context.packageName, R.layout.tasks_widget_row)

        val isDue = row.isDue
        val cardBg = if (isDue) palette.pendingCardColor else palette.cardColor
        val titleColor = if (isDue) palette.pendingCardOnColor else palette.cardOnColor
        val metaColor = if (isDue) palette.pendingCardMetaColor else palette.cardMetaColor

        TasksWidgetProvider.tintBackground(views, R.id.widget_task_row, cardBg)
        views.setTextViewText(R.id.widget_task_title, row.title)
        views.setTextColor(R.id.widget_task_title, titleColor)
        views.setTextViewTextSize(R.id.widget_task_title, android.util.TypedValue.COMPLEX_UNIT_SP, palette.titleFontSizeSp)
        if (row.due.isBlank() && row.subtasks.isBlank()) {
            views.setViewVisibility(R.id.widget_meta_container, View.GONE)
        } else {
            views.setViewVisibility(R.id.widget_meta_container, View.VISIBLE)
            if (row.due.isBlank()) {
                views.setViewVisibility(R.id.widget_due_container, View.GONE)
            } else {
                views.setTextViewText(R.id.widget_task_due, row.due)
                views.setTextColor(R.id.widget_task_due, metaColor)
                views.setTextViewTextSize(R.id.widget_task_due, android.util.TypedValue.COMPLEX_UNIT_SP, palette.metaFontSizeSp)
                views.setInt(R.id.widget_due_icon, "setColorFilter", metaColor)
                views.setViewVisibility(R.id.widget_due_container, View.VISIBLE)
            }
            if (row.subtasks.isBlank()) {
                views.setViewVisibility(R.id.widget_subtasks_container, View.GONE)
            } else {
                views.setTextViewText(R.id.widget_task_subtasks, row.subtasks)
                views.setTextColor(R.id.widget_task_subtasks, metaColor)
                views.setTextViewTextSize(R.id.widget_task_subtasks, android.util.TypedValue.COMPLEX_UNIT_SP, palette.metaFontSizeSp)
                views.setInt(R.id.widget_subtasks_icon, "setColorFilter", metaColor)
                views.setViewVisibility(R.id.widget_subtasks_container, View.VISIBLE)
            }
        }

        bindCheckbox(views, row.completed, metaColor)

        // Checkbox: toggle action (handled as broadcast, no app launch)
        views.setOnClickFillInIntent(
            R.id.widget_checkbox_touch,
            TasksWidgetProvider.fillInIntent(TasksWidgetContract.ACTION_TOGGLE, row.id),
        )
        // Card area (outside checkbox): open subtasks if present, otherwise edit in app
        val rowAction = if (row.subtaskItems.isNotEmpty()) {
            TasksWidgetContract.ACTION_OPEN_SUBTASKS
        } else {
            TasksWidgetContract.ACTION_EDIT
        }
        views.setOnClickFillInIntent(
            R.id.widget_task_row,
            TasksWidgetProvider.fillInIntent(rowAction, row.id),
        )
        views.setOnClickFillInIntent(
            R.id.widget_title_touch,
            TasksWidgetProvider.fillInIntent(rowAction, row.id),
        )
        return views
    }

    private fun bindSubtaskRow(parent: WidgetTaskRow, subtask: WidgetSubtaskRow): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.tasks_widget_row)
        TasksWidgetProvider.tintBackground(views, R.id.widget_task_row, palette.cardColor)
        views.setTextViewText(R.id.widget_task_title, subtask.title)
        views.setTextColor(R.id.widget_task_title, palette.cardOnColor)
        views.setTextViewTextSize(R.id.widget_task_title, android.util.TypedValue.COMPLEX_UNIT_SP, palette.titleFontSizeSp)
        views.setViewVisibility(R.id.widget_meta_container, View.GONE)

        bindCheckbox(views, subtask.completed, palette.cardMetaColor)

        views.setOnClickFillInIntent(
            R.id.widget_checkbox_touch,
            TasksWidgetProvider.fillInIntent(TasksWidgetContract.ACTION_TOGGLE_SUBTASK, parent.id, subtask.id),
        )
        views.setOnClickFillInIntent(
            R.id.widget_task_row,
            TasksWidgetProvider.fillInIntent(TasksWidgetContract.ACTION_EDIT, parent.id),
        )
        views.setOnClickFillInIntent(
            R.id.widget_title_touch,
            TasksWidgetProvider.fillInIntent(TasksWidgetContract.ACTION_EDIT, parent.id),
        )
        return views
    }

    private fun bindCheckbox(views: RemoteViews, completed: Boolean, outlineColor: Int) {
        if (completed) {
            views.setImageViewResource(R.id.widget_checkbox, R.drawable.widget_checkbox_filled)
            views.setInt(R.id.widget_checkbox, "setColorFilter", palette.primary)
            views.setImageViewResource(R.id.widget_checkbox_check, R.drawable.widget_check_icon)
            views.setInt(R.id.widget_checkbox_check, "setColorFilter", palette.onPrimary)
            views.setViewVisibility(R.id.widget_checkbox_check, View.VISIBLE)
        } else {
            views.setImageViewResource(R.id.widget_checkbox, R.drawable.widget_checkbox_outline)
            views.setInt(R.id.widget_checkbox, "setColorFilter", outlineColor)
            views.setViewVisibility(R.id.widget_checkbox_check, View.GONE)
        }
    }

    override fun getLoadingView(): RemoteViews? = null
    override fun getViewTypeCount(): Int = 1
    override fun getItemId(position: Int): Long {
        val parent = activeParentTask
        return if (parent != null) {
            val subId = subtaskRows.getOrNull(position)?.id ?: return position.toLong()
            "${parent.id}::$subId".hashCode().toLong()
        } else {
            rows.getOrNull(position)?.id?.hashCode()?.toLong() ?: position.toLong()
        }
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
        }.getOrDefault(emptyList())
    }
}
