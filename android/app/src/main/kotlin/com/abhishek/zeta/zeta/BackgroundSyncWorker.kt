package com.abhishek.zeta.zeta

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.util.Log
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.util.concurrent.TimeUnit

class BackgroundSyncWorker(
    appContext: Context,
    params: WorkerParameters,
) : CoroutineWorker(appContext, params) {

    override suspend fun doWork(): Result {
        val checkPaletteOnly = inputData.getBoolean(EXTRA_CHECK_PALETTE_ONLY, false)
        if (checkPaletteOnly) {
            val accentChanged = WidgetPaletteStore.hasDeviceAccentChanged(applicationContext)
            val uiModeChanged = WidgetPaletteStore.hasSystemNightModeChanged(applicationContext)
            val hasPendingToggles = TasksWidgetStateStore.hasPendingToggles(applicationContext)
            val hasPendingSessions = withContext(Dispatchers.IO) {
                PomodoroStateStore.getCompletedSessionsList(applicationContext).isNotEmpty()
            }

            if (uiModeChanged && !accentChanged && WidgetPaletteStore.hasCachedLightAndDarkPalettes(applicationContext)) {
                withContext(Dispatchers.IO) {
                    val isNight = TasksWidgetStateStore.isSystemNightMode(applicationContext)
                    TasksWidgetStateStore.updateLastSystemNightMode(applicationContext, isNight)
                }
                TasksWidgetProvider.refreshAll(applicationContext)
                PomodoroWidgetProvider.updateAllWidgets(applicationContext)
                if (!hasPendingToggles && !hasPendingSessions) {
                    return Result.success()
                }
            } else if (!accentChanged && !uiModeChanged && !hasPendingToggles && !hasPendingSessions) {
                return Result.success()
            }
        }

        val syncCompleted = CompletableDeferred<Boolean>()
        var engine: FlutterEngine? = null
        val workerIoScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

        try {
            withContext(Dispatchers.Main) {
                val loader = FlutterInjector.instance().flutterLoader()
                if (!loader.initialized()) {
                    loader.startInitialization(applicationContext)
                }
                loader.ensureInitializationComplete(applicationContext, null)

                val flutterEngine = FlutterEngine(applicationContext)
                engine = flutterEngine

                val channel = MethodChannel(
                    flutterEngine.dartExecutor.binaryMessenger,
                    CHANNEL_NAME,
                )
                channel.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "getPendingTaskToggles" -> {
                            result.success(TasksWidgetStateStore.getPendingTaskToggles(applicationContext))
                        }
                        "clearPendingTaskToggles" -> {
                            val maxTimestampMs = (call.arguments as? Number)?.toLong() ?: Long.MAX_VALUE
                            workerIoScope.launch {
                                clearPendingTaskToggles(applicationContext, maxTimestampMs)
                                withContext(Dispatchers.Main) {
                                    result.success(null)
                                }
                            }
                        }
                        "getPendingSubtaskToggles" -> {
                            result.success(TasksWidgetStateStore.getPendingSubtaskToggles(applicationContext))
                        }
                        "clearPendingSubtaskToggles" -> {
                            val maxTimestampMs = (call.arguments as? Number)?.toLong() ?: Long.MAX_VALUE
                            workerIoScope.launch {
                                clearPendingSubtaskToggles(applicationContext, maxTimestampMs)
                                withContext(Dispatchers.Main) {
                                    result.success(null)
                                }
                            }
                        }
                        "getPendingPomodoroSessions" -> {
                            workerIoScope.launch {
                                val sessions = PomodoroStateStore.getCompletedSessionsList(applicationContext)
                                withContext(Dispatchers.Main) {
                                    result.success(sessions)
                                }
                            }
                        }
                        "ackPendingPomodoroSessions" -> {
                            val sessionIds = (call.arguments as? List<*>)
                                ?.mapNotNull { it?.toString()?.takeIf { id -> id.isNotEmpty() } }
                                ?: emptyList()
                            if (sessionIds.isEmpty()) {
                                result.success(true)
                            } else {
                                workerIoScope.launch {
                                    val ok = PomodoroStateStore.ackCompletedSessions(
                                        applicationContext,
                                        sessionIds,
                                    )
                                    withContext(Dispatchers.Main) {
                                        result.success(ok)
                                    }
                                }
                            }
                        }
                        "refreshTasksWidget" -> {
                            val tasksJson = call.arguments?.toString()
                            if (tasksJson != null) {
                                workerIoScope.launch {
                                    TasksWidgetStateStore.setTasksJson(applicationContext, tasksJson)
                                    TasksWidgetProvider.refreshAll(applicationContext)
                                    withContext(Dispatchers.Main) {
                                        result.success(null)
                                    }
                                }
                            } else {
                                result.success(null)
                            }
                        }
                        "getDeviceAccentColor" -> {
                            result.success(TasksWidgetProvider.deviceAccentColor(applicationContext))
                        }
                        "updateWidgetPalettes" -> {
                            val args = call.arguments as? Map<*, *>
                            if (args != null) {
                                val accentColor = (args["deviceAccentColor"] as? Number)?.toInt()
                                    ?: TasksWidgetProvider.deviceAccentColor(applicationContext)
                                workerIoScope.launch {
                                    (args["tasks"] as? Map<*, *>)?.let { tasksArgs ->
                                        WidgetPaletteStore.updateTasksWidgetPreferences(
                                            context = applicationContext,
                                            args = tasksArgs,
                                            includeTasks = false,
                                            deviceAccentColor = accentColor,
                                        )
                                    }
                                    (args["pomodoro"] as? Map<*, *>)?.let { pomodoroArgs ->
                                        WidgetPaletteStore.updatePomodoroWidgetPreferences(
                                            context = applicationContext,
                                            args = pomodoroArgs,
                                            includeTimerState = false,
                                            deviceAccentColor = accentColor,
                                        )
                                    }
                                    TasksWidgetProvider.refreshAll(applicationContext)
                                    PomodoroWidgetProvider.updateAllWidgets(applicationContext)
                                    withContext(Dispatchers.Main) {
                                        result.success(null)
                                    }
                                }
                            } else {
                                result.success(null)
                            }
                        }
                        "completeSync" -> {
                            val args = call.arguments as? Map<*, *>
                            val needsRetry = args?.get("needsRetry") as? Boolean ?: false
                            if (!syncCompleted.isCompleted) {
                                syncCompleted.complete(needsRetry)
                            }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                }

                val entrypoint = DartExecutor.DartEntrypoint(
                    loader.findAppBundlePath(),
                    "package:zeta/main.dart",
                    "backgroundSyncMain",
                )
                flutterEngine.dartExecutor.executeDartEntrypoint(entrypoint)
            }

            val needsRetry = withTimeoutOrNull(45_000L) { syncCompleted.await() } ?: true
            if (needsRetry) {
                enqueueNetworkRetry(applicationContext)
            }
            return Result.success()
        } catch (ce: CancellationException) {
            throw ce
        } catch (t: Throwable) {
            Log.e(TAG, "BackgroundSyncWorker failed", t)
            return Result.retry()
        } finally {
            engine?.let { flutterEngine ->
                withContext(Dispatchers.Main + NonCancellable) {
                    runCatching { flutterEngine.destroy() }
                }
            }
        }
    }

    companion object {
        private const val TAG = "BackgroundSyncWorker"
        private const val CHANNEL_NAME = "zeta/background_sync"
        private const val WORK_NAME_IMMEDIATE = "zeta_widget_background_sync_immediate"
        private const val WORK_NAME_NETWORK_RETRY = "zeta_widget_background_sync_network_retry"
        private const val WORK_NAME_WALLPAPER_CHECK = "zeta_widget_wallpaper_check"
        private const val EXTRA_CHECK_PALETTE_ONLY = "check_palette_only"

        fun enqueue(context: Context) {
            val request = OneTimeWorkRequestBuilder<BackgroundSyncWorker>().build()
            WorkManager.getInstance(context.applicationContext).enqueueUniqueWork(
                WORK_NAME_IMMEDIATE,
                ExistingWorkPolicy.APPEND_OR_REPLACE,
                request,
            )
        }

        fun enqueuePaletteRefresh(context: Context) {
            enqueue(context)
        }

        fun scheduleWallpaperCheck(context: Context) {
            val request = PeriodicWorkRequestBuilder<BackgroundSyncWorker>(30, TimeUnit.MINUTES)
                .setInputData(workDataOf(EXTRA_CHECK_PALETTE_ONLY to true))
                .build()
            WorkManager.getInstance(context.applicationContext).enqueueUniquePeriodicWork(
                WORK_NAME_WALLPAPER_CHECK,
                ExistingPeriodicWorkPolicy.KEEP,
                request,
            )
        }

        fun cancelWallpaperCheckIfNoWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val hasTasks = manager.getAppWidgetIds(
                ComponentName(context, TasksWidgetProvider::class.java),
            ).isNotEmpty()
            val hasPomodoro = manager.getAppWidgetIds(
                ComponentName(context, PomodoroWidgetProvider::class.java),
            ).isNotEmpty()
            if (!hasTasks && !hasPomodoro) {
                WorkManager.getInstance(context.applicationContext)
                    .cancelUniqueWork(WORK_NAME_WALLPAPER_CHECK)
            }
        }

        fun enqueueNetworkRetry(context: Context) {
            val constraints = Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .build()
            val request = OneTimeWorkRequestBuilder<BackgroundSyncWorker>()
                .setConstraints(constraints)
                .setInitialDelay(15, TimeUnit.SECONDS)
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                .build()
            WorkManager.getInstance(context.applicationContext).enqueueUniqueWork(
                WORK_NAME_NETWORK_RETRY,
                ExistingWorkPolicy.REPLACE,
                request,
            )
        }

        internal fun clearPendingTaskToggles(context: Context, maxTimestampMs: Long) {
            TasksWidgetStateStore.clearPendingToggles(
                context,
                TasksWidgetContract.KEY_PENDING_TOGGLES,
                maxTimestampMs,
            )
        }

        internal fun clearPendingSubtaskToggles(context: Context, maxTimestampMs: Long) {
            TasksWidgetStateStore.clearPendingToggles(
                context,
                TasksWidgetContract.KEY_PENDING_SUBTASK_TOGGLES,
                maxTimestampMs,
            )
        }
    }
}
