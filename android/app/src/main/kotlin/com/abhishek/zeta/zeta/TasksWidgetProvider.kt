package com.abhishek.zeta.zeta

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject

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
        for (appWidgetId in appWidgetIds) {
            setExpandedTaskId(context, appWidgetId, null)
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
        when (intent.action) {
            Intent.ACTION_WALLPAPER_CHANGED,
            Intent.ACTION_CONFIGURATION_CHANGED -> {
                checkAndEnqueuePaletteRefreshIfNeeded(context)
                refreshAll(context)
            }
            ACTION_WIDGET_CLICK -> {
                val widgetAction = intent.getStringExtra(TasksWidgetContract.EXTRA_ACTION) ?: return
                val appWidgetId = intent.getIntExtra(
                    AppWidgetManager.EXTRA_APPWIDGET_ID,
                    AppWidgetManager.INVALID_APPWIDGET_ID,
                )
                when (widgetAction) {
                    TasksWidgetContract.ACTION_OPEN_SUBTASKS -> {
                        val taskId = intent.getStringExtra(TasksWidgetContract.EXTRA_TASK_ID) ?: return
                        if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                            setExpandedTaskId(context, appWidgetId, taskId)
                            refresh(context, AppWidgetManager.getInstance(context), intArrayOf(appWidgetId))
                        }
                    }
                    TasksWidgetContract.ACTION_CLOSE_SUBTASKS -> {
                        if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
                            setExpandedTaskId(context, appWidgetId, null)
                            refresh(context, AppWidgetManager.getInstance(context), intArrayOf(appWidgetId))
                        }
                    }
                    TasksWidgetContract.ACTION_TOGGLE -> {
                        val taskId = intent.getStringExtra(TasksWidgetContract.EXTRA_TASK_ID) ?: return
                        toggleTaskLocally(context, taskId)
                        refreshAll(context)
                        val channel = MainActivity.activeWidgetChannel
                        if (MainActivity.isForeground && channel != null) {
                            channel.invokeMethod(
                                "onWidgetAction",
                                mapOf("action" to TasksWidgetContract.ACTION_TOGGLE, "taskId" to taskId),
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
                        } else {
                            BackgroundSyncWorker.enqueue(context)
                        }
                    }
                    TasksWidgetContract.ACTION_TOGGLE_SUBTASK -> {
                        val taskId = intent.getStringExtra(TasksWidgetContract.EXTRA_TASK_ID) ?: return
                        val subtaskId = intent.getStringExtra(TasksWidgetContract.EXTRA_SUBTASK_ID) ?: return
                        toggleSubtaskLocally(context, taskId, subtaskId)
                        refreshAll(context)
                        val channel = MainActivity.activeWidgetChannel
                        if (MainActivity.isForeground && channel != null) {
                            channel.invokeMethod(
                                "onWidgetAction",
                                mapOf(
                                    "action" to TasksWidgetContract.ACTION_TOGGLE_SUBTASK,
                                    "taskId" to taskId,
                                    "subtaskId" to subtaskId,
                                ),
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
                        } else {
                            BackgroundSyncWorker.enqueue(context)
                        }
                    }
                    TasksWidgetContract.ACTION_EDIT -> {
                        val taskId = intent.getStringExtra(TasksWidgetContract.EXTRA_TASK_ID) ?: return
                        // Launch the app with the edit action
                        val launchIntent = widgetActionIntent(context, TasksWidgetContract.ACTION_EDIT)
                            .putExtra(TasksWidgetContract.EXTRA_TASK_ID, taskId)
                        context.startActivity(launchIntent)
                    }
                }
            }
        }
    }

    companion object {
        internal const val ACTION_WIDGET_CLICK = "com.abhishek.zeta.WIDGET_CLICK"

        internal fun checkAndEnqueuePaletteRefreshIfNeeded(context: Context) {
            if (WidgetPaletteStore.hasDeviceAccentChanged(context)) {
                BackgroundSyncWorker.enqueuePaletteRefresh(context)
            }
        }

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, TasksWidgetProvider::class.java)
            refresh(context, manager, manager.getAppWidgetIds(component))
        }

        private fun refresh(
            context: Context,
            manager: AppWidgetManager,
            appWidgetIds: IntArray,
        ) {
            val allTasks = taskRows(context)
            val palette = widgetPalette(context)
            for (appWidgetId in appWidgetIds) {
                val views = RemoteViews(context.packageName, R.layout.tasks_widget)

                tintBackground(views, R.id.widget_root, palette.bgColor)
                views.setTextColor(R.id.widget_empty, palette.onSurfaceVariant)
                views.setTextViewTextSize(R.id.widget_empty, android.util.TypedValue.COMPLEX_UNIT_SP, palette.metaFontSizeSp)
                tintBackground(views, R.id.widget_add_bg, palette.fabColor)
                views.setInt(R.id.widget_add, "setColorFilter", palette.fabOnColor)

                val addIntent = widgetActionIntent(context, TasksWidgetContract.ACTION_CREATE)
                val addPendingIntent = PendingIntent.getActivity(
                    context,
                    appWidgetId * 4,
                    addIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                views.setOnClickPendingIntent(R.id.widget_add, addPendingIntent)

                val currentExpandedId = expandedTaskId(context, appWidgetId)
                val expandedTask = if (currentExpandedId != null) {
                    allTasks.firstOrNull { it.id == currentExpandedId && it.subtaskItems.isNotEmpty() }
                } else {
                    null
                }
                if (currentExpandedId != null && expandedTask == null) {
                    setExpandedTaskId(context, appWidgetId, null)
                }

                if (expandedTask != null) {
                    views.setViewVisibility(R.id.widget_subtask_header, View.VISIBLE)
                    views.setViewVisibility(R.id.widget_add_container, View.GONE)
                    views.setViewPadding(R.id.widget_task_list, 0, 0, 0, dpToPx(context, 8))

                    tintBackground(views, R.id.widget_back_bg, palette.fabColor)
                    views.setInt(R.id.widget_back, "setColorFilter", palette.fabOnColor)
                    views.setTextViewText(R.id.widget_subtask_header_title, expandedTask.title)
                    views.setTextColor(R.id.widget_subtask_header_title, palette.onSurface)
                    views.setTextViewTextSize(
                        R.id.widget_subtask_header_title,
                        android.util.TypedValue.COMPLEX_UNIT_SP,
                        palette.titleFontSizeSp,
                    )

                    val backIntent = Intent(context, TasksWidgetProvider::class.java)
                        .setAction(ACTION_WIDGET_CLICK)
                        .putExtra(TasksWidgetContract.EXTRA_ACTION, TasksWidgetContract.ACTION_CLOSE_SUBTASKS)
                        .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                    val backPendingIntent = PendingIntent.getBroadcast(
                        context,
                        appWidgetId * 4 + 1,
                        backIntent,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    )
                    views.setOnClickPendingIntent(R.id.widget_back, backPendingIntent)

                    val editHeaderIntent = widgetActionIntent(context, TasksWidgetContract.ACTION_EDIT)
                        .putExtra(TasksWidgetContract.EXTRA_TASK_ID, expandedTask.id)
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

                val adapterIntent = Intent(context, TasksWidgetRemoteViewsService::class.java)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                    .setData(Uri.parse("zeta://tasks-widget/$appWidgetId"))
                views.setRemoteAdapter(R.id.widget_task_list, adapterIntent)
                views.setEmptyView(R.id.widget_task_list, R.id.widget_empty)

                // --- Row interactions: broadcast-based (checkbox toggles silently, row opens subtasks or app) ---
                val clickTemplate = Intent(context, TasksWidgetProvider::class.java)
                    .setAction(ACTION_WIDGET_CLICK)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                val clickPendingIntent = PendingIntent.getBroadcast(
                    context,
                    appWidgetId * 4 + 2,
                    clickTemplate,
                    PendingIntent.FLAG_UPDATE_CURRENT or
                        (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0),
                )
                views.setPendingIntentTemplate(R.id.widget_task_list, clickPendingIntent)

                manager.updateAppWidget(appWidgetId, views)
            }

            if (appWidgetIds.isNotEmpty()) {
                manager.notifyAppWidgetViewDataChanged(appWidgetIds, R.id.widget_task_list)
            }
        }

        /** Toggle a task's completed state in SharedPreferences (widget-local) and queue it for durable DB/cloud sync. */
        private fun toggleTaskLocally(context: Context, taskId: String) {
            val prefs = context.getSharedPreferences(TasksWidgetContract.PREFERENCES, Context.MODE_PRIVATE)
            val raw = prefs.getString(TasksWidgetContract.KEY_TASKS, "[]") ?: "[]"
            var newCompleted: Boolean? = null
            try {
                val array = JSONArray(raw)
                for (i in 0 until array.length()) {
                    val obj = array.optJSONObject(i) ?: continue
                    if (obj.optString("id") == taskId) {
                        val toggled = !obj.optBoolean("completed", false)
                        obj.put("completed", toggled)
                        newCompleted = toggled
                        break
                    }
                }
                val editor = prefs.edit().putString(TasksWidgetContract.KEY_TASKS, array.toString())
                if (newCompleted != null) {
                    val pendingRaw = prefs.getString(TasksWidgetContract.KEY_PENDING_TOGGLES, "[]") ?: "[]"
                    val pendingArray = runCatching { JSONArray(pendingRaw) }.getOrElse { JSONArray() }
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
                            put("updatedAtMs", System.currentTimeMillis())
                        },
                    )
                    editor.putString(TasksWidgetContract.KEY_PENDING_TOGGLES, updatedPending.toString())
                }
                editor.apply()
            } catch (_: Exception) {
                // Malformed JSON — ignore, the next Flutter push will fix it.
            }
        }

        /** Toggle a subtask's completed state in SharedPreferences (widget-local) and queue it for durable DB/cloud sync. */
        private fun toggleSubtaskLocally(context: Context, taskId: String, subtaskId: String) {
            val prefs = context.getSharedPreferences(TasksWidgetContract.PREFERENCES, Context.MODE_PRIVATE)
            val raw = prefs.getString(TasksWidgetContract.KEY_TASKS, "[]") ?: "[]"
            var newCompleted: Boolean? = null
            try {
                val array = JSONArray(raw)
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
                    }
                    break
                }
                val editor = prefs.edit().putString(TasksWidgetContract.KEY_TASKS, array.toString())
                if (newCompleted != null) {
                    val pendingRaw = prefs.getString(TasksWidgetContract.KEY_PENDING_SUBTASK_TOGGLES, "[]") ?: "[]"
                    val pendingArray = runCatching { JSONArray(pendingRaw) }.getOrElse { JSONArray() }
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
                            put("updatedAtMs", System.currentTimeMillis())
                        },
                    )
                    editor.putString(TasksWidgetContract.KEY_PENDING_SUBTASK_TOGGLES, updatedPending.toString())
                }
                editor.apply()
            } catch (_: Exception) {
                // Malformed JSON — ignore, the next Flutter push will fix it.
            }
        }

        internal fun expandedTaskId(context: Context, appWidgetId: Int): String? {
            if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return null
            val prefs = context.getSharedPreferences(TasksWidgetContract.PREFERENCES, Context.MODE_PRIVATE)
            return prefs.getString("${TasksWidgetContract.KEY_EXPANDED_TASK_PREFIX}$appWidgetId", null)
                ?.takeIf { it.isNotBlank() }
        }

        internal fun setExpandedTaskId(context: Context, appWidgetId: Int, taskId: String?) {
            if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return
            val prefs = context.getSharedPreferences(TasksWidgetContract.PREFERENCES, Context.MODE_PRIVATE)
            val key = "${TasksWidgetContract.KEY_EXPANDED_TASK_PREFIX}$appWidgetId"
            prefs.edit().apply {
                if (taskId.isNullOrBlank()) remove(key) else putString(key, taskId)
            }.apply()
        }

        private fun dpToPx(context: Context, dp: Int): Int =
            (dp * context.resources.displayMetrics.density).toInt()

        internal fun taskRows(context: Context): List<WidgetTaskRow> {
            val raw = context.getSharedPreferences(
                TasksWidgetContract.PREFERENCES,
                Context.MODE_PRIVATE,
            ).getString(TasksWidgetContract.KEY_TASKS, "[]") ?: "[]"
            return WidgetTaskRow.decode(raw)
        }

        internal fun widgetPalette(context: Context): WidgetPalette {
            val prefs = context.getSharedPreferences(TasksWidgetContract.PREFERENCES, Context.MODE_PRIVATE)
            val isNight = (context.resources.configuration.uiMode and
                android.content.res.Configuration.UI_MODE_NIGHT_MASK) ==
                android.content.res.Configuration.UI_MODE_NIGHT_YES
            val useDark = when (prefs.getString(TasksWidgetContract.KEY_THEME_MODE, "system")) {
                "dark" -> true
                "light" -> false
                else -> isNight
            }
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

            val fallbackSecondaryContainer = resolveColor(
                "secondaryContainer",
                TasksWidgetContract.KEY_SECONDARY_CONTAINER,
                if (useDark) 0xFF4A4458.toInt() else 0xFFE8DEF8.toInt(),
            )
            val fallbackOnSecondaryContainer = resolveColor(
                "onSecondaryContainer",
                TasksWidgetContract.KEY_ON_SECONDARY_CONTAINER,
                if (useDark) 0xFFE8DEF8.toInt() else 0xFF1D192B.toInt(),
            )
            val fallbackTertiaryContainer = resolveColor(
                "tertiaryContainer",
                TasksWidgetContract.KEY_TERTIARY_CONTAINER,
                if (useDark) 0xFF3B4D3B.toInt() else 0xFFDCEFD4.toInt(),
            )
            val fallbackOnTertiaryContainer = resolveColor(
                "onTertiaryContainer",
                TasksWidgetContract.KEY_ON_TERTIARY_CONTAINER,
                if (useDark) 0xFFDCEFD4.toInt() else 0xFF131F12.toInt(),
            )
            val fallbackSurfaceContainer = resolveColor(
                "surfaceContainer",
                TasksWidgetContract.KEY_SURFACE_CONTAINER,
                fallbackSecondaryContainer,
            )
            val fallbackRowCard = resolveColor(
                "rowCardColor",
                TasksWidgetContract.KEY_ROW_CARD,
                if (useDark) 0xFF2B2930.toInt() else Color.WHITE,
            )
            val fallbackPrimary = resolveColor(
                "primary",
                TasksWidgetContract.KEY_PRIMARY,
                if (useDark) 0xFFD0BCFF.toInt() else 0xFF6750A4.toInt(),
            )
            val fallbackOnPrimary = resolveColor(
                "onPrimary",
                TasksWidgetContract.KEY_ON_PRIMARY,
                if (useDark) 0xFF381E72.toInt() else Color.WHITE,
            )
            val fallbackPrimaryContainer = resolveColor(
                "primaryContainer",
                TasksWidgetContract.KEY_PRIMARY_CONTAINER,
                if (useDark) 0xFF4F378B.toInt() else 0xFFEADDFF.toInt(),
            )
            val fallbackOnPrimaryContainer = resolveColor(
                "onPrimaryContainer",
                TasksWidgetContract.KEY_ON_PRIMARY_CONTAINER,
                if (useDark) 0xFFEADDFF.toInt() else 0xFF21005D.toInt(),
            )
            val fallbackOnSurface = resolveColor(
                "onSurface",
                TasksWidgetContract.KEY_ON_SURFACE,
                if (useDark) 0xFFE6E0E9.toInt() else 0xFF1D1B20.toInt(),
            )
            val fallbackOnSurfaceVariant = resolveColor(
                "onSurfaceVariant",
                TasksWidgetContract.KEY_ON_SURFACE_VARIANT,
                if (useDark) 0xFFCAC4D0.toInt() else 0xFF49454F.toInt(),
            )
            val fallbackBgColor = resolveColor(
                "bgColor",
                TasksWidgetContract.KEY_BG_COLOR,
                fallbackRowCard,
            )
            val fallbackCardColor = resolveColor(
                "cardColor",
                TasksWidgetContract.KEY_CARD_COLOR,
                fallbackSurfaceContainer,
            )
            val fallbackCardOnColor = resolveColor(
                "cardOnColor",
                TasksWidgetContract.KEY_CARD_ON_COLOR,
                fallbackOnSurface,
            )
            val fallbackCardMetaColor = resolveColor(
                "cardMetaColor",
                TasksWidgetContract.KEY_CARD_META_COLOR,
                fallbackOnSurfaceVariant,
            )
            val fallbackPendingCardColor = resolveColor(
                "pendingCardColor",
                TasksWidgetContract.KEY_PENDING_CARD_COLOR,
                fallbackTertiaryContainer,
            )
            val fallbackPendingCardOnColor = resolveColor(
                "pendingCardOnColor",
                TasksWidgetContract.KEY_PENDING_CARD_ON_COLOR,
                fallbackOnTertiaryContainer,
            )
            val fallbackPendingCardMetaColor = resolveColor(
                "pendingCardMetaColor",
                TasksWidgetContract.KEY_PENDING_CARD_META_COLOR,
                fallbackPendingCardOnColor,
            )
            val fallbackFabColor = resolveColor(
                "fabColor",
                TasksWidgetContract.KEY_FAB_COLOR,
                fallbackPrimaryContainer,
            )
            val fallbackFabOnColor = resolveColor(
                "fabOnColor",
                TasksWidgetContract.KEY_FAB_ON_COLOR,
                fallbackOnPrimaryContainer,
            )
            val titleFontSizeSp = prefs.getFloat(TasksWidgetContract.KEY_TITLE_FONT_SIZE, 17f)
            val metaFontSizeSp = prefs.getFloat(TasksWidgetContract.KEY_META_FONT_SIZE, 15f)
            return WidgetPalette(
                secondaryContainer = fallbackSecondaryContainer,
                onSecondaryContainer = fallbackOnSecondaryContainer,
                tertiaryContainer = fallbackTertiaryContainer,
                onTertiaryContainer = fallbackOnTertiaryContainer,
                surfaceContainer = fallbackSurfaceContainer,
                rowCard = fallbackRowCard,
                primary = fallbackPrimary,
                onPrimary = fallbackOnPrimary,
                primaryContainer = fallbackPrimaryContainer,
                onPrimaryContainer = fallbackOnPrimaryContainer,
                onSurface = fallbackOnSurface,
                onSurfaceVariant = fallbackOnSurfaceVariant,
                bgColor = fallbackBgColor,
                cardColor = fallbackCardColor,
                cardOnColor = fallbackCardOnColor,
                cardMetaColor = fallbackCardMetaColor,
                pendingCardColor = fallbackPendingCardColor,
                pendingCardOnColor = fallbackPendingCardOnColor,
                pendingCardMetaColor = fallbackPendingCardMetaColor,
                fabColor = fallbackFabColor,
                fabOnColor = fallbackFabOnColor,
                titleFontSizeSp = titleFontSizeSp,
                metaFontSizeSp = metaFontSizeSp,
            )
        }

        internal fun deviceAccentColor(context: Context): Int? {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return null
            return runCatching {
                context.getColor(android.R.color.system_accent1_500)
            }.getOrElse {
                val resourceId = context.resources.getIdentifier("system_accent1_500", "color", "android")
                if (resourceId != 0) context.resources.getColor(resourceId, context.theme) else null
            }
        }

        internal fun tintBackground(views: RemoteViews, viewId: Int, color: Int) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setColorStateList(viewId, "setBackgroundTintList", ColorStateList.valueOf(color))
            } else {
                views.setInt(viewId, "setBackgroundColor", color)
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
