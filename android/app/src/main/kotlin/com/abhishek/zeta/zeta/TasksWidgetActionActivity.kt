package com.abhishek.zeta.zeta

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.util.Log
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Lightweight `Theme.NoDisplay` trampoline Activity for `TasksWidgetProvider` list item
 * `clickTemplate`s.
 *
 * Using `PendingIntent.getActivity` avoids Android 14+ Background Activity Launch (BAL)
 * restrictions when `ACTION_EDIT` launches `MainActivity` from a backgrounded app, while
 * silent actions (`ACTION_TOGGLE`, `ACTION_TOGGLE_SUBTASK`, `ACTION_OPEN_SUBTASKS`,
 * `ACTION_CLOSE_SUBTASKS`) execute off the main thread and finish immediately without UI.
 */
class TasksWidgetActionActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val validated = validateActionIntent(intent)
        if (validated == null) {
            Log.w(TAG, "Ignoring invalid widget fillInIntent: action=${intent?.getStringExtra(TasksWidgetContract.EXTRA_ACTION)}")
            finish()
            return
        }

        val appContext = applicationContext
        when (validated.action) {
            TasksWidgetContract.ACTION_EDIT -> {
                val launchIntent = TasksWidgetProvider.widgetActionIntent(
                    appContext,
                    TasksWidgetContract.ACTION_EDIT,
                ).putExtra(TasksWidgetContract.EXTRA_TASK_ID, validated.taskId)
                startActivity(launchIntent)
            }
            else -> {
                actionScope.launch {
                    handleSilentAction(appContext, validated)
                }
            }
        }
        finish()
    }

    internal data class ValidatedWidgetAction(
        val action: String,
        val appWidgetId: Int,
        val taskId: String?,
        val subtaskId: String?,
    )

    companion object {
        private const val TAG = "TasksWidgetActionAct"
        private val actionScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

        internal fun validateActionIntent(intent: Intent?): ValidatedWidgetAction? {
            if (intent == null) return null
            val action = intent.getStringExtra(TasksWidgetContract.EXTRA_ACTION) ?: return null
            val appWidgetId = intent.getIntExtra(
                AppWidgetManager.EXTRA_APPWIDGET_ID,
                AppWidgetManager.INVALID_APPWIDGET_ID,
            )
            val taskId = intent.getStringExtra(TasksWidgetContract.EXTRA_TASK_ID)?.takeIf { it.isNotBlank() }
            val subtaskId = intent.getStringExtra(TasksWidgetContract.EXTRA_SUBTASK_ID)?.takeIf { it.isNotBlank() }

            return when (action) {
                TasksWidgetContract.ACTION_EDIT,
                TasksWidgetContract.ACTION_TOGGLE,
                TasksWidgetContract.ACTION_OPEN_SUBTASKS -> {
                    if (taskId == null) return null
                    if (action == TasksWidgetContract.ACTION_OPEN_SUBTASKS &&
                        appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID
                    ) {
                        return null
                    }
                    ValidatedWidgetAction(action, appWidgetId, taskId, null)
                }
                TasksWidgetContract.ACTION_TOGGLE_SUBTASK -> {
                    if (taskId == null || subtaskId == null) return null
                    ValidatedWidgetAction(action, appWidgetId, taskId, subtaskId)
                }
                TasksWidgetContract.ACTION_CLOSE_SUBTASKS -> {
                    if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return null
                    ValidatedWidgetAction(action, appWidgetId, null, null)
                }
                else -> null
            }
        }

        private suspend fun handleSilentAction(
            appContext: Context,
            validated: ValidatedWidgetAction,
        ) {
            when (validated.action) {
                TasksWidgetContract.ACTION_OPEN_SUBTASKS -> {
                    TasksWidgetStateStore.setExpandedTaskId(
                        appContext,
                        validated.appWidgetId,
                        validated.taskId,
                    )
                    TasksWidgetProvider.refreshWidgetIds(appContext, intArrayOf(validated.appWidgetId))
                }
                TasksWidgetContract.ACTION_CLOSE_SUBTASKS -> {
                    TasksWidgetStateStore.setExpandedTaskId(
                        appContext,
                        validated.appWidgetId,
                        null,
                    )
                    TasksWidgetProvider.refreshWidgetIds(appContext, intArrayOf(validated.appWidgetId))
                }
                TasksWidgetContract.ACTION_TOGGLE -> {
                    val taskId = validated.taskId ?: return
                    TasksWidgetStateStore.toggleTaskLocally(appContext, taskId)
                    TasksWidgetProvider.refreshAll(appContext)
                    TasksWidgetProvider.notifyFlutterOrEnqueueSync(
                        appContext,
                        mapOf("action" to TasksWidgetContract.ACTION_TOGGLE, "taskId" to taskId),
                    )
                }
                TasksWidgetContract.ACTION_TOGGLE_SUBTASK -> {
                    val taskId = validated.taskId ?: return
                    val subtaskId = validated.subtaskId ?: return
                    TasksWidgetStateStore.toggleSubtaskLocally(appContext, taskId, subtaskId)
                    TasksWidgetProvider.refreshAll(appContext)
                    TasksWidgetProvider.notifyFlutterOrEnqueueSync(
                        appContext,
                        mapOf(
                            "action" to TasksWidgetContract.ACTION_TOGGLE_SUBTASK,
                            "taskId" to taskId,
                            "subtaskId" to subtaskId,
                        ),
                    )
                }
            }
        }
    }
}
