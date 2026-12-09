package com.abhishek.zeta.zeta

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class TasksWidgetIntentTest {

    @Test
    fun widgetIntents_areNeverFilterEqual() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val add = TasksWidgetProvider.createAddIntent(context, 10)
        val back = TasksWidgetProvider.createBackIntent(context, 10)
        val template = TasksWidgetProvider.createClickTemplateIntent(context, 10)
        val editHeader = TasksWidgetProvider.createEditHeaderIntent(context, 10, "task-1")

        val intents = listOf(add, back, template, editHeader)
        for (i in intents.indices) {
            for (j in i + 1 until intents.size) {
                assertFalse(
                    "Expected intent $i and $j to have filterEquals == false",
                    intents[i].filterEquals(intents[j]),
                )
            }
        }
    }

    @Test
    fun validateActionIntent_rejectsInvalidAndAcceptsValidExtras() {
        assertNull(TasksWidgetActionActivity.validateActionIntent(null))
        assertNull(TasksWidgetActionActivity.validateActionIntent(Intent()))

        // Unknown action rejected
        assertNull(
            TasksWidgetActionActivity.validateActionIntent(
                Intent().putExtra(TasksWidgetContract.EXTRA_ACTION, "unknownAction"),
            ),
        )

        // ACTION_EDIT without taskId rejected
        assertNull(
            TasksWidgetActionActivity.validateActionIntent(
                Intent().putExtra(TasksWidgetContract.EXTRA_ACTION, TasksWidgetContract.ACTION_EDIT),
            ),
        )

        // ACTION_TOGGLE_SUBTASK without subtaskId rejected
        assertNull(
            TasksWidgetActionActivity.validateActionIntent(
                Intent()
                    .putExtra(TasksWidgetContract.EXTRA_ACTION, TasksWidgetContract.ACTION_TOGGLE_SUBTASK)
                    .putExtra(TasksWidgetContract.EXTRA_TASK_ID, "t1"),
            ),
        )

        // ACTION_OPEN_SUBTASKS without valid appWidgetId rejected
        assertNull(
            TasksWidgetActionActivity.validateActionIntent(
                Intent()
                    .putExtra(TasksWidgetContract.EXTRA_ACTION, TasksWidgetContract.ACTION_OPEN_SUBTASKS)
                    .putExtra(TasksWidgetContract.EXTRA_TASK_ID, "t1"),
            ),
        )

        // Valid ACTION_OPEN_SUBTASKS accepted
        val validOpen = TasksWidgetActionActivity.validateActionIntent(
            Intent()
                .putExtra(TasksWidgetContract.EXTRA_ACTION, TasksWidgetContract.ACTION_OPEN_SUBTASKS)
                .putExtra(TasksWidgetContract.EXTRA_TASK_ID, "t1")
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, 7),
        )
        assertNotNull(validOpen)
        assertEquals(TasksWidgetContract.ACTION_OPEN_SUBTASKS, validOpen?.action)
        assertEquals(7, validOpen?.appWidgetId)
        assertEquals("t1", validOpen?.taskId)
    }
}
