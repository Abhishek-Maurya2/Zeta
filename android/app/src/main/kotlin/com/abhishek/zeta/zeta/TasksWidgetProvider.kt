package com.abhishek.zeta.zeta

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

class TasksWidgetProvider : AppWidgetProvider() {
    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        BackgroundSyncWorker.scheduleWallpaperCheck(context)
        checkAndEnqueuePaletteRefreshIfNeeded(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        BackgroundSyncWorker.cancelWallpaperCheckIfNoWidgets(context)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        val appContext = context.applicationContext
        val pendingResult = goAsync()
        receiverScope.launch {
            try {
                for (appWidgetId in appWidgetIds) {
                    TasksWidgetStateStore.setExpandedTaskId(appContext, appWidgetId, null)
                }
            } finally {
                pendingResult.finish()
            }
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        checkAndEnqueuePaletteRefreshIfNeeded(context)
        refresh(context, appWidgetManager, appWidgetIds)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: android.os.Bundle,
    ) {
        checkAndEnqueuePaletteRefreshIfNeeded(context)
        refresh(context, appWidgetManager, intArrayOf(appWidgetId))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val action = intent.action ?: return
        when (action) {
            Intent.ACTION_WALLPAPER_CHANGED,
            Intent.ACTION_CONFIGURATION_CHANGED -> {
                val appContext = context.applicationContext
                val pendingResult = goAsync()
                receiverScope.launch {
                    try {
                        handleConfigurationOrWallpaperChange(appContext)
                    } finally {
                        pendingResult.finish()
                    }
                }
            }
            ACTION_WIDGET_CLICK -> {
                val validated = TasksWidgetActionActivity.validateActionIntent(intent) ?: return
                if (validated.action == TasksWidgetContract.ACTION_EDIT) {
                    val launchIntent = widgetActionIntent(context, TasksWidgetContract.ACTION_EDIT)
                        .putExtra(TasksWidgetContract.EXTRA_TASK_ID, validated.taskId)
                    context.startActivity(launchIntent)
                    return
                }
                val appContext = context.applicationContext
                val pendingResult = goAsync()
                receiverScope.launch {
                    try {
                        when (validated.action) {
                            TasksWidgetContract.ACTION_OPEN_SUBTASKS -> {
                                TasksWidgetStateStore.setExpandedTaskId(
                                    appContext,
                                    validated.appWidgetId,
                                    validated.taskId,
                                )
                                refreshWidgetIds(appContext, intArrayOf(validated.appWidgetId))
                            }
                            TasksWidgetContract.ACTION_CLOSE_SUBTASKS -> {
                                TasksWidgetStateStore.setExpandedTaskId(
                                    appContext,
                                    validated.appWidgetId,
                                    null,
                                )
                                refreshWidgetIds(appContext, intArrayOf(validated.appWidgetId))
                            }
                            TasksWidgetContract.ACTION_TOGGLE -> {
                                val taskId = validated.taskId ?: return@launch
                                TasksWidgetStateStore.toggleTaskLocally(appContext, taskId)
                                refreshAll(appContext)
                                notifyFlutterOrEnqueueSync(
                                    appContext,
                                    mapOf("action" to TasksWidgetContract.ACTION_TOGGLE, "taskId" to taskId),
                                )
                            }
                            TasksWidgetContract.ACTION_TOGGLE_SUBTASK -> {
                                val taskId = validated.taskId ?: return@launch
                                val subtaskId = validated.subtaskId ?: return@launch
                                TasksWidgetStateStore.toggleSubtaskLocally(appContext, taskId, subtaskId)
                                refreshAll(appContext)
                                notifyFlutterOrEnqueueSync(
                                    appContext,
                                    mapOf(
                                        "action" to TasksWidgetContract.ACTION_TOGGLE_SUBTASK,
                                        "taskId" to taskId,
                                        "subtaskId" to subtaskId,
                                    ),
                                )
                            }
                        }
                    } finally {
                        pendingResult.finish()
                    }
                }
            }
        }
    }

    companion object {
        internal const val ACTION_WIDGET_CLICK = "com.abhishek.zeta.WIDGET_CLICK"
        private val receiverScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

        internal fun handleConfigurationOrWallpaperChange(context: Context) {
            val isNight = TasksWidgetStateStore.isSystemNightMode(context)
            if (WidgetPaletteStore.hasSystemNightModeChanged(context)) {
                TasksWidgetStateStore.updateLastSystemNightMode(context, isNight)
            }
            checkAndEnqueuePaletteRefreshIfNeeded(context)
            refreshAll(context)
        }

        internal fun checkAndEnqueuePaletteRefreshIfNeeded(context: Context) {
            if (WidgetPaletteStore.hasDeviceAccentChanged(context)) {
                BackgroundSyncWorker.enqueuePaletteRefresh(context)
            }
        }

        internal fun notifyFlutterOrEnqueueSync(context: Context, payload: Map<String, String>) {
            val channel = MainActivity.activeWidgetChannel
            if (MainActivity.isForeground && channel != null) {
                CoroutineScope(Dispatchers.Main).launch {
                    channel.invokeMethod(
                        "onWidgetAction",
                        payload,
                        object : io.flutter.plugin.common.MethodChannel.Result {
                            override fun success(result: Any?) = Unit
                            override fun error(code: String, msg: String?, details: Any?) {
                                BackgroundSyncWorker.enqueue(context)
                            }
                            override fun notImplemented() {
                                BackgroundSyncWorker.enqueue(context)
                            }
                        },
                    )
                }
            } else {
                BackgroundSyncWorker.enqueue(context)
            }
        }

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, TasksWidgetProvider::class.java)
            refresh(context, manager, manager.getAppWidgetIds(component))
        }

        internal fun refreshWidgetIds(context: Context, appWidgetIds: IntArray) {
            if (appWidgetIds.isEmpty()) return
            val manager = AppWidgetManager.getInstance(context)
            refresh(context, manager, appWidgetIds)
        }

        private fun refresh(
            context: Context,
            manager: AppWidgetManager,
            appWidgetIds: IntArray,
        ) {
            if (appWidgetIds.isEmpty()) return
            val allTasks = TasksWidgetStateStore.getTaskRows(context)
            val palette = widgetPalette(context)
            val paletteGeneration = TasksWidgetStateStore.getPaletteGeneration(context)

            for (appWidgetId in appWidgetIds) {
                val views = RemoteViews(context.packageName, R.layout.tasks_widget)

                views.setInt(R.id.widget_root_bg, "setColorFilter", palette.bgColor)
                views.setTextColor(R.id.widget_empty, palette.onSurfaceVariant)
                views.setTextViewTextSize(R.id.widget_empty, TypedValue.COMPLEX_UNIT_SP, palette.metaFontSizeSp)
                views.setInt(R.id.widget_add_bg, "setColorFilter", palette.fabColor)
                views.setInt(R.id.widget_add, "setColorFilter", palette.fabOnColor)

                val addIntent = createAddIntent(context, appWidgetId)
                val addPendingIntent = PendingIntent.getActivity(
                    context,
                    appWidgetId * 4,
                    addIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                views.setOnClickPendingIntent(R.id.widget_add, addPendingIntent)

                val currentExpandedId = TasksWidgetStateStore.getExpandedTaskId(context, appWidgetId)
                val expandedTask = if (currentExpandedId != null) {
                    allTasks.firstOrNull { it.id == currentExpandedId && it.subtaskItems.isNotEmpty() }
                } else {
                    null
                }
                if (currentExpandedId != null && expandedTask == null) {
                    TasksWidgetStateStore.setExpandedTaskId(context, appWidgetId, null)
                }

                if (expandedTask != null) {
                    views.setViewVisibility(R.id.widget_subtask_header, View.VISIBLE)
                    views.setViewVisibility(R.id.widget_add_container, View.GONE)
                    views.setViewPadding(R.id.widget_task_list, 0, 0, 0, dpToPx(context, 8))

                    views.setInt(R.id.widget_back_bg, "setColorFilter", palette.fabColor)
                    views.setInt(R.id.widget_back, "setColorFilter", palette.fabOnColor)
                    views.setTextViewText(R.id.widget_subtask_header_title, expandedTask.title)
                    views.setTextColor(R.id.widget_subtask_header_title, palette.onSurface)
                    views.setTextViewTextSize(
                        R.id.widget_subtask_header_title,
                        TypedValue.COMPLEX_UNIT_SP,
                        palette.titleFontSizeSp,
                    )

                    val backIntent = createBackIntent(context, appWidgetId)
                    val backPendingIntent = PendingIntent.getBroadcast(
                        context,
                        appWidgetId * 4 + 1,
                        backIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    )
                    views.setOnClickPendingIntent(R.id.widget_back, backPendingIntent)

                    val editHeaderIntent = createEditHeaderIntent(context, appWidgetId, expandedTask.id)
                    val editHeaderPendingIntent = PendingIntent.getActivity(
                        context,
                        appWidgetId * 4 + 3,
                        editHeaderIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    )
                    views.setOnClickPendingIntent(R.id.widget_subtask_header_title, editHeaderPendingIntent)
                } else {
                    views.setViewVisibility(R.id.widget_subtask_header, View.GONE)
                    views.setViewVisibility(R.id.widget_add_container, View.VISIBLE)
                    views.setViewPadding(R.id.widget_task_list, 0, dpToPx(context, 8), 0, dpToPx(context, 76))
                }

                val clickTemplate = createClickTemplateIntent(context, appWidgetId)
                val clickPendingIntent = PendingIntent.getActivity(
                    context,
                    appWidgetId * 4 + 2,
                    clickTemplate,
                    PendingIntent.FLAG_UPDATE_CURRENT or
                        (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0),
                )
                views.setPendingIntentTemplate(R.id.widget_task_list, clickPendingIntent)
                views.setEmptyView(R.id.widget_task_list, R.id.widget_empty)

                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val builder = RemoteViews.RemoteCollectionItems.Builder()
                        .setHasStableIds(true)
                        .setViewTypeCount(1)
                    if (expandedTask != null) {
                        for (subtask in expandedTask.subtaskItems) {
                            val itemId = TasksWidgetIdHasher.computeItemId(
                                paletteGeneration,
                                "${expandedTask.id}::${subtask.id}",
                            )
                            builder.addItem(itemId, bindSubtaskRow(context, expandedTask, subtask, palette))
                        }
                    } else {
                        for (task in allTasks) {
                            val itemId = TasksWidgetIdHasher.computeItemId(paletteGeneration, task.id)
                            builder.addItem(itemId, bindTaskRow(context, task, palette))
                        }
                    }
                    views.setRemoteAdapter(R.id.widget_task_list, builder.build())
                } else {
                    val adapterIntent = Intent(context, TasksWidgetRemoteViewsService::class.java)
                        .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                        .setData(Uri.parse("zeta://tasks-widget/$appWidgetId/adapter"))
                    views.setRemoteAdapter(R.id.widget_task_list, adapterIntent)
                }

                manager.updateAppWidget(appWidgetId, views)
            }

            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                manager.notifyAppWidgetViewDataChanged(appWidgetIds, R.id.widget_task_list)
            }
        }

        internal fun bindTaskRow(
            context: Context,
            row: WidgetTaskRow,
            palette: WidgetPalette,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.tasks_widget_row)

            val isDue = row.isDue
            val cardBg = if (isDue) palette.pendingCardColor else palette.cardColor
            val titleColor = if (isDue) palette.pendingCardOnColor else palette.cardOnColor
            val metaColor = if (isDue) palette.pendingCardMetaColor else palette.cardMetaColor

            views.setInt(R.id.widget_task_row_bg, "setColorFilter", cardBg)
            views.setTextViewText(R.id.widget_task_title, row.title)
            views.setTextColor(R.id.widget_task_title, titleColor)
            views.setTextViewTextSize(R.id.widget_task_title, TypedValue.COMPLEX_UNIT_SP, palette.titleFontSizeSp)
            if (row.due.isBlank() && row.subtasks.isBlank()) {
                views.setViewVisibility(R.id.widget_meta_container, View.GONE)
            } else {
                views.setViewVisibility(R.id.widget_meta_container, View.VISIBLE)
                if (row.due.isBlank()) {
                    views.setViewVisibility(R.id.widget_due_container, View.GONE)
                } else {
                    views.setTextViewText(R.id.widget_task_due, row.due)
                    views.setTextColor(R.id.widget_task_due, metaColor)
                    views.setTextViewTextSize(R.id.widget_task_due, TypedValue.COMPLEX_UNIT_SP, palette.metaFontSizeSp)
                    views.setInt(R.id.widget_due_icon, "setColorFilter", metaColor)
                    views.setViewVisibility(R.id.widget_due_container, View.VISIBLE)
                }
                if (row.subtasks.isBlank()) {
                    views.setViewVisibility(R.id.widget_subtasks_container, View.GONE)
                } else {
                    views.setTextViewText(R.id.widget_task_subtasks, row.subtasks)
                    views.setTextColor(R.id.widget_task_subtasks, metaColor)
                    views.setTextViewTextSize(R.id.widget_task_subtasks, TypedValue.COMPLEX_UNIT_SP, palette.metaFontSizeSp)
                    views.setInt(R.id.widget_subtasks_icon, "setColorFilter", metaColor)
                    views.setViewVisibility(R.id.widget_subtasks_container, View.VISIBLE)
                }
            }

            bindCheckbox(views, row.completed, metaColor, palette)

            views.setOnClickFillInIntent(
                R.id.widget_checkbox_touch,
                fillInIntent(TasksWidgetContract.ACTION_TOGGLE, row.id),
            )
            val rowAction = if (row.subtaskItems.isNotEmpty()) {
                TasksWidgetContract.ACTION_OPEN_SUBTASKS
            } else {
                TasksWidgetContract.ACTION_EDIT
            }
            views.setOnClickFillInIntent(
                R.id.widget_task_row,
                fillInIntent(rowAction, row.id),
            )
            return views
        }

        internal fun bindSubtaskRow(
            context: Context,
            parent: WidgetTaskRow,
            subtask: WidgetSubtaskRow,
            palette: WidgetPalette,
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.tasks_widget_row)
            views.setInt(R.id.widget_task_row_bg, "setColorFilter", palette.cardColor)
            views.setTextViewText(R.id.widget_task_title, subtask.title)
            views.setTextColor(R.id.widget_task_title, palette.cardOnColor)
            views.setTextViewTextSize(R.id.widget_task_title, TypedValue.COMPLEX_UNIT_SP, palette.titleFontSizeSp)
            views.setViewVisibility(R.id.widget_meta_container, View.GONE)

            bindCheckbox(views, subtask.completed, palette.cardMetaColor, palette)

            views.setOnClickFillInIntent(
                R.id.widget_checkbox_touch,
                fillInIntent(TasksWidgetContract.ACTION_TOGGLE_SUBTASK, parent.id, subtask.id),
            )
            views.setOnClickFillInIntent(
                R.id.widget_task_row,
                fillInIntent(TasksWidgetContract.ACTION_EDIT, parent.id),
            )
            return views
        }

        private fun bindCheckbox(
            views: RemoteViews,
            completed: Boolean,
            outlineColor: Int,
            palette: WidgetPalette,
        ) {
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

        internal fun createAddIntent(context: Context, appWidgetId: Int): Intent =
            widgetActionIntent(context, TasksWidgetContract.ACTION_CREATE)
                .setData(Uri.parse("zeta://tasks-widget/$appWidgetId/create"))

        internal fun createBackIntent(context: Context, appWidgetId: Int): Intent =
            Intent(context, TasksWidgetProvider::class.java)
                .setAction(ACTION_WIDGET_CLICK)
                .setData(Uri.parse("zeta://tasks-widget/$appWidgetId/close-subtasks"))
                .putExtra(TasksWidgetContract.EXTRA_ACTION, TasksWidgetContract.ACTION_CLOSE_SUBTASKS)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)

        internal fun createClickTemplateIntent(context: Context, appWidgetId: Int): Intent =
            Intent(context, TasksWidgetActionActivity::class.java)
                .setAction(ACTION_WIDGET_CLICK)
                .setData(Uri.parse("zeta://tasks-widget/$appWidgetId/click-template"))
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)

        internal fun createEditHeaderIntent(
            context: Context,
            appWidgetId: Int,
            taskId: String,
        ): Intent =
            widgetActionIntent(context, TasksWidgetContract.ACTION_EDIT)
                .setData(Uri.parse("zeta://tasks-widget/$appWidgetId/edit/${Uri.encode(taskId)}"))
                .putExtra(TasksWidgetContract.EXTRA_TASK_ID, taskId)

        private fun dpToPx(context: Context, dp: Int): Int =
            (dp * context.resources.displayMetrics.density).toInt()

        internal fun widgetPalette(context: Context): WidgetPalette =
            WidgetPaletteResolver.resolveTasksPalette(
                TasksWidgetStateStore.prefs(context),
                TasksWidgetStateStore.isSystemNightMode(context),
            )

        internal fun deviceAccentColor(context: Context): Int? {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return null
            return runCatching {
                context.getColor(android.R.color.system_accent1_500)
            }.getOrElse {
                val resourceId = context.resources.getIdentifier("system_accent1_500", "color", "android")
                if (resourceId != 0) context.resources.getColor(resourceId, context.theme) else null
            }
        }

        internal fun widgetActionIntent(context: Context, action: String): Intent =
            Intent(context, MainActivity::class.java)
                .setAction("com.abhishek.zeta.WIDGET.$action")
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP,
                )
                .also { if (action.isNotEmpty()) it.putExtra(TasksWidgetContract.EXTRA_ACTION, action) }

        internal fun fillInIntent(action: String, taskId: String, subtaskId: String? = null): Intent =
            Intent().putExtra(TasksWidgetContract.EXTRA_ACTION, action)
                .putExtra(TasksWidgetContract.EXTRA_TASK_ID, taskId)
                .also { if (subtaskId != null) it.putExtra(TasksWidgetContract.EXTRA_SUBTASK_ID, subtaskId) }
    }
}
