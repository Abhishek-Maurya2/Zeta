package com.abhishek.zeta.zeta

import android.content.Context
import android.content.SharedPreferences
import android.os.SystemClock
import android.util.Log
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/**
 * Thread-safe, synchronous state store for Pomodoro native sync and widget SharedPreferences.
 *
 * All reads and writes acquire [lock] and persist via [SharedPreferences.Editor.commit]
 * so `PomodoroNotificationService`, `PomodoroWidgetProvider`, `MainActivity`, and
 * `BackgroundSyncWorker` observe consistent, committed state without `.apply()` races.
 */
internal object PomodoroStateStore {
    private const val TAG = "PomodoroStateStore"
    internal val lock = Any()

    const val PREFS_NATIVE_SYNC = "zeta_pomodoro_native_sync"

    const val KEY_HAS_PENDING_STATE = "hasPendingState"
    const val KEY_STOPPED = "stopped"
    const val KEY_ACTIVE = "isActive"
    const val KEY_SESSION_ID = "sessionId"
    const val KEY_IS_RUNNING = "isRunning"
    const val KEY_IS_COUNT_UP = "isCountUp"
    const val KEY_MODE = "mode"
    const val KEY_MODE_LABEL = "modeLabel"
    const val KEY_SESSION_TITLE = "sessionTitle"
    const val KEY_TIME_LEFT = "timeLeftSeconds"
    const val KEY_ELAPSED_SECONDS = "elapsedSeconds"
    const val KEY_TOTAL_DURATION = "totalDurationSeconds"
    const val KEY_TARGET_END_MS = "targetEndEpochMs"
    const val KEY_TARGET_ELAPSED_REALTIME_MS = "targetElapsedRealtimeMs"
    const val KEY_SESSION_INDEX = "sessionIndex"
    const val KEY_TOTAL_SESSIONS = "totalSessions"
    const val KEY_PROGRESS_MODE = "progressMode"
    const val KEY_QUEUE_MODES = "queueModes"
    const val KEY_QUEUE_DURATIONS = "queueDurations"
    const val KEY_AUTO_START_BREAKS = "autoStartBreaks"
    const val KEY_AUTO_START_FOCUS = "autoStartFocus"
    const val KEY_SOUND_NOTIFICATION = "soundNotification"
    const val KEY_COMPLETED_SESSIONS = "completedSessions"

    data class Snapshot(
        val sessionId: String = "",
        val isActive: Boolean = false,
        val isRunning: Boolean = false,
        val isCountUp: Boolean = false,
        val mode: String = "focus",
        val modeLabel: String = "Focus",
        val sessionTitle: String = "",
        val elapsedSeconds: Int = 0,
        val timeLeftSeconds: Int = 25 * 60,
        val totalDurationSeconds: Int = 25 * 60,
        val targetEndEpochMs: Long = 0L,
        val targetElapsedRealtimeMs: Long = 0L,
        val sessionIndex: Int = 0,
        val totalSessions: Int = 1,
        val progressMode: String = "session",
        val queueModes: List<String> = listOf("focus"),
        val queueDurations: List<Int> = listOf(25 * 60),
        val autoStartBreaks: Boolean = false,
        val autoStartFocus: Boolean = false,
        val soundNotification: Boolean = true,
    )

    fun nativePrefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS_NATIVE_SYNC, Context.MODE_PRIVATE)

    fun widgetPrefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(
            PomodoroWidgetContract.PREFERENCES,
            Context.MODE_PRIVATE,
        )

    fun ensureSessionId(candidate: String?): String =
        if (candidate.isNullOrBlank()) UUID.randomUUID().toString() else candidate

    fun labelForMode(mode: String): String = when (mode) {
        "short_break", "shortBreak" -> "Short break"
        "long_break", "longBreak" -> "Long break"
        else -> "Focus"
    }

    fun defaultDurationForMode(mode: String): Int = when (mode) {
        "short_break", "shortBreak" -> 5 * 60
        "long_break", "longBreak" -> 15 * 60
        else -> 25 * 60
    }

    fun loadSnapshot(context: Context): Snapshot =
        loadSnapshot(nativePrefs(context), widgetPrefs(context))

    fun loadSnapshot(
        nativePrefs: SharedPreferences,
        widgetPrefs: SharedPreferences? = null,
    ): Snapshot = synchronized(lock) {
        val totalDuration = nativePrefs.getInt(
            KEY_TOTAL_DURATION,
            widgetPrefs?.getInt(PomodoroWidgetContract.KEY_TOTAL_DURATION_SECONDS, 25 * 60) ?: 25 * 60,
        ).coerceAtLeast(1)
        val isRunning = nativePrefs.getBoolean(
            KEY_IS_RUNNING,
            widgetPrefs?.getBoolean(PomodoroWidgetContract.KEY_IS_RUNNING, false) ?: false,
        )
        val timeLeft = nativePrefs.getInt(
            KEY_TIME_LEFT,
            widgetPrefs?.getInt(PomodoroWidgetContract.KEY_TIME_LEFT_SECONDS, totalDuration) ?: totalDuration,
        ).coerceIn(0, totalDuration)
        val elapsed = if (nativePrefs.contains(KEY_ELAPSED_SECONDS)) {
            nativePrefs.getInt(KEY_ELAPSED_SECONDS, 0).coerceIn(0, totalDuration)
        } else {
            (totalDuration - timeLeft).coerceIn(0, totalDuration)
        }
        val mode = nativePrefs.getString(
            KEY_MODE,
            widgetPrefs?.getString(PomodoroWidgetContract.KEY_MODE, "focus") ?: "focus",
        ) ?: "focus"
        val modeLabel = nativePrefs.getString(
            KEY_MODE_LABEL,
            widgetPrefs?.getString(PomodoroWidgetContract.KEY_MODE_LABEL, labelForMode(mode))
                ?: labelForMode(mode),
        ) ?: labelForMode(mode)
        val sessionTitle = nativePrefs.getString(
            KEY_SESSION_TITLE,
            widgetPrefs?.getString(PomodoroWidgetContract.KEY_SESSION_TITLE, "") ?: "",
        ) ?: ""
        val isCountUp = if (nativePrefs.contains(KEY_IS_COUNT_UP)) {
            nativePrefs.getBoolean(KEY_IS_COUNT_UP, false)
        } else {
            widgetPrefs?.getBoolean(PomodoroWidgetContract.KEY_IS_COUNT_UP, false) ?: false
        }
        val queueModes = decodeStringList(nativePrefs.getString(KEY_QUEUE_MODES, null), listOf(mode))
        val queueDurations = decodeIntList(
            nativePrefs.getString(KEY_QUEUE_DURATIONS, null),
            listOf(totalDuration),
        )

        Snapshot(
            sessionId = nativePrefs.getString(KEY_SESSION_ID, "") ?: "",
            isActive = nativePrefs.getBoolean(KEY_ACTIVE, isRunning),
            isRunning = isRunning,
            isCountUp = isCountUp,
            mode = mode,
            modeLabel = modeLabel,
            sessionTitle = sessionTitle,
            elapsedSeconds = elapsed,
            timeLeftSeconds = timeLeft,
            totalDurationSeconds = totalDuration,
            targetEndEpochMs = nativePrefs.getLong(KEY_TARGET_END_MS, 0L),
            targetElapsedRealtimeMs = nativePrefs.getLong(KEY_TARGET_ELAPSED_REALTIME_MS, 0L),
            sessionIndex = nativePrefs.getInt(KEY_SESSION_INDEX, 0).coerceAtLeast(0),
            totalSessions = nativePrefs.getInt(KEY_TOTAL_SESSIONS, queueModes.size).coerceAtLeast(1),
            progressMode = nativePrefs.getString(KEY_PROGRESS_MODE, "session") ?: "session",
            queueModes = queueModes,
            queueDurations = queueDurations,
            autoStartBreaks = nativePrefs.getBoolean(KEY_AUTO_START_BREAKS, false),
            autoStartFocus = nativePrefs.getBoolean(KEY_AUTO_START_FOCUS, false),
            soundNotification = nativePrefs.getBoolean(KEY_SOUND_NOTIFICATION, true),
        )
    }

    fun saveSnapshot(
        context: Context,
        snapshot: Snapshot,
        markPendingForDart: Boolean,
        stopped: Boolean = false,
    ): Boolean = saveSnapshot(
        nativePrefs = nativePrefs(context),
        widgetPrefs = widgetPrefs(context),
        snapshot = snapshot,
        markPendingForDart = markPendingForDart,
        stopped = stopped,
    )

    fun saveSnapshot(
        nativePrefs: SharedPreferences,
        widgetPrefs: SharedPreferences?,
        snapshot: Snapshot,
        markPendingForDart: Boolean,
        stopped: Boolean = false,
    ): Boolean = synchronized(lock) {
        val clampedDuration = snapshot.totalDurationSeconds.coerceAtLeast(1)
        val clampedTimeLeft = snapshot.timeLeftSeconds.coerceIn(0, clampedDuration)
        val clampedElapsed = snapshot.elapsedSeconds.coerceIn(0, clampedDuration)
        val resolvedSessionId = if (snapshot.isActive) {
            ensureSessionId(snapshot.sessionId)
        } else {
            snapshot.sessionId
        }
        val resolvedModeLabel = snapshot.modeLabel.ifBlank { labelForMode(snapshot.mode) }

        val nativeEditor = nativePrefs.edit()
            .putString(KEY_SESSION_ID, resolvedSessionId)
            .putBoolean(KEY_ACTIVE, snapshot.isActive)
            .putBoolean(KEY_IS_RUNNING, snapshot.isRunning)
            .putBoolean(KEY_IS_COUNT_UP, snapshot.isCountUp)
            .putString(KEY_MODE, snapshot.mode)
            .putString(KEY_MODE_LABEL, resolvedModeLabel)
            .putString(KEY_SESSION_TITLE, snapshot.sessionTitle)
            .putInt(KEY_TIME_LEFT, clampedTimeLeft)
            .putInt(KEY_ELAPSED_SECONDS, clampedElapsed)
            .putInt(KEY_TOTAL_DURATION, clampedDuration)
            .putLong(KEY_TARGET_END_MS, snapshot.targetEndEpochMs)
            .putLong(KEY_TARGET_ELAPSED_REALTIME_MS, snapshot.targetElapsedRealtimeMs)
            .putInt(KEY_SESSION_INDEX, snapshot.sessionIndex.coerceAtLeast(0))
            .putInt(KEY_TOTAL_SESSIONS, snapshot.totalSessions.coerceAtLeast(1))
            .putString(KEY_PROGRESS_MODE, snapshot.progressMode)
            .putString(KEY_QUEUE_MODES, JSONArray(snapshot.queueModes).toString())
            .putString(KEY_QUEUE_DURATIONS, JSONArray(snapshot.queueDurations).toString())
            .putBoolean(KEY_AUTO_START_BREAKS, snapshot.autoStartBreaks)
            .putBoolean(KEY_AUTO_START_FOCUS, snapshot.autoStartFocus)
            .putBoolean(KEY_SOUND_NOTIFICATION, snapshot.soundNotification)

        if (markPendingForDart) {
            nativeEditor
                .putBoolean(KEY_HAS_PENDING_STATE, true)
                .putBoolean(KEY_STOPPED, stopped)
        } else if (stopped) {
            nativeEditor.putBoolean(KEY_STOPPED, true)
        }

        val nativeCommitted = nativeEditor.commit()
        if (!nativeCommitted) {
            Log.w(TAG, "Failed to commit native Pomodoro state")
        }

        val widgetCommitted = if (widgetPrefs != null) {
            val committed = widgetPrefs.edit()
                .putBoolean(PomodoroWidgetContract.KEY_IS_RUNNING, snapshot.isRunning)
                .putBoolean(PomodoroWidgetContract.KEY_IS_COUNT_UP, snapshot.isCountUp)
                .putInt(PomodoroWidgetContract.KEY_TIME_LEFT_SECONDS, clampedTimeLeft)
                .putInt(PomodoroWidgetContract.KEY_ELAPSED_SECONDS, clampedElapsed)
                .putInt(PomodoroWidgetContract.KEY_TOTAL_DURATION_SECONDS, clampedDuration)
                .putLong(PomodoroWidgetContract.KEY_TARGET_END_EPOCH_MS, snapshot.targetEndEpochMs)
                .putString(PomodoroWidgetContract.KEY_MODE, snapshot.mode)
                .putString(PomodoroWidgetContract.KEY_MODE_LABEL, resolvedModeLabel)
                .putString(PomodoroWidgetContract.KEY_SESSION_TITLE, snapshot.sessionTitle)
                .commit()
            if (!committed) {
                Log.w(TAG, "Failed to commit widget Pomodoro state")
            }
            committed
        } else {
            true
        }

        nativeCommitted && widgetCommitted
    }

    fun markStoppedWithoutService(context: Context): Boolean =
        markStoppedWithoutService(nativePrefs(context), widgetPrefs(context))

    fun markStoppedWithoutService(
        nativePrefs: SharedPreferences,
        widgetPrefs: SharedPreferences?,
    ): Boolean = synchronized(lock) {
        val nativeCommitted = nativePrefs.edit()
            .putBoolean(KEY_HAS_PENDING_STATE, true)
            .putBoolean(KEY_STOPPED, true)
            .putBoolean(KEY_ACTIVE, false)
            .putBoolean(KEY_IS_RUNNING, false)
            .putLong(KEY_TARGET_END_MS, 0L)
            .putLong(KEY_TARGET_ELAPSED_REALTIME_MS, 0L)
            .commit()
        val widgetCommitted = widgetPrefs?.edit()
            ?.putBoolean(PomodoroWidgetContract.KEY_IS_RUNNING, false)
            ?.putLong(PomodoroWidgetContract.KEY_TARGET_END_EPOCH_MS, 0L)
            ?.commit() ?: true
        nativeCommitted && widgetCommitted
    }

    fun appendCompletedSession(
        context: Context,
        sessionId: String,
        mode: String,
        minutes: Int,
        completedAtMs: Long,
    ): Boolean = appendCompletedSession(
        nativePrefs = nativePrefs(context),
        sessionId = sessionId,
        mode = mode,
        minutes = minutes,
        completedAtMs = completedAtMs,
    )

    fun appendCompletedSession(
        nativePrefs: SharedPreferences,
        sessionId: String,
        mode: String,
        minutes: Int,
        completedAtMs: Long,
    ): Boolean = synchronized(lock) {
        val resolvedId = ensureSessionId(sessionId)
        val raw = nativePrefs.getString(KEY_COMPLETED_SESSIONS, "[]") ?: "[]"
        val arr = try {
            JSONArray(raw)
        } catch (e: Exception) {
            Log.w(TAG, "Corrupt completedSessions JSON while appending; resetting array", e)
            JSONArray()
        }

        // Deduplicate by sessionId if already queued.
        for (i in 0 until arr.length()) {
            val existing = arr.optJSONObject(i) ?: continue
            if (existing.optString("sessionId", "") == resolvedId) {
                return@synchronized true
            }
        }

        arr.put(
            JSONObject().apply {
                put("sessionId", resolvedId)
                put("mode", mode)
                put("minutes", minutes.coerceAtLeast(1))
                put("completedAt", completedAtMs)
            },
        )
        val committed = nativePrefs.edit()
            .putString(KEY_COMPLETED_SESSIONS, arr.toString())
            .commit()
        if (!committed) {
            Log.w(TAG, "Failed to commit completed session $resolvedId")
        }
        committed
    }

    fun getCompletedSessionsList(context: Context): List<Map<String, Any>> =
        getCompletedSessionsList(nativePrefs(context))

    fun getCompletedSessionsList(nativePrefs: SharedPreferences): List<Map<String, Any>> =
        synchronized(lock) {
            val raw = nativePrefs.getString(KEY_COMPLETED_SESSIONS, "[]") ?: "[]"
            val list = mutableListOf<Map<String, Any>>()
            try {
                val arr = JSONArray(raw)
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val mode = obj.optString("mode", "focus")
                    val completedAt = obj.optLong("completedAt", 0L)
                    val sessionId = obj.optString("sessionId", "").ifBlank {
                        if (completedAt > 0L) "$completedAt-$mode" else UUID.randomUUID().toString()
                    }
                    list.add(
                        mapOf(
                            "sessionId" to sessionId,
                            "mode" to mode,
                            "minutes" to obj.optInt("minutes", 25).coerceAtLeast(1),
                            "completedAt" to completedAt,
                        ),
                    )
                }
            } catch (e: Exception) {
                Log.w(TAG, "Failed to parse completedSessions JSON", e)
            }
            list
        }

    /**
     * Removes only the specific [sessionIds] confirmed persisted by Dart / BackgroundSyncWorker.
     * Never clears unacknowledged sessions or wipes on malformed JSON.
     */
    fun ackCompletedSessions(context: Context, sessionIds: Collection<String>): Boolean =
        ackCompletedSessions(nativePrefs(context), sessionIds)

    fun ackCompletedSessions(
        nativePrefs: SharedPreferences,
        sessionIds: Collection<String>,
    ): Boolean {
        val ackSet = sessionIds.filter { it.isNotBlank() }.toSet()
        if (ackSet.isEmpty()) return true
        return synchronized(lock) {
            val raw = nativePrefs.getString(KEY_COMPLETED_SESSIONS, "[]") ?: "[]"
            val arr = try {
                JSONArray(raw)
            } catch (e: Exception) {
                Log.w(TAG, "Malformed completedSessions JSON in ackCompletedSessions; preserving raw", e)
                return@synchronized false
            }
            val remaining = JSONArray()
            for (i in 0 until arr.length()) {
                val obj = arr.optJSONObject(i) ?: continue
                val mode = obj.optString("mode", "focus")
                val completedAt = obj.optLong("completedAt", 0L)
                val id = obj.optString("sessionId", "").ifBlank { "$completedAt-$mode" }
                if (id !in ackSet) {
                    remaining.put(obj)
                }
            }
            val committed = nativePrefs.edit()
                .putString(KEY_COMPLETED_SESSIONS, remaining.toString())
                .commit()
            if (!committed) {
                Log.w(TAG, "Failed to commit ackCompletedSessions")
            }
            committed
        }
    }

    /**
     * Reads any pending native state and unacknowledged completed sessions for Dart.
     * Clears [KEY_HAS_PENDING_STATE] once read, while preserving [KEY_COMPLETED_SESSIONS]
     * until Dart explicitly calls [ackCompletedSessions].
     */
    fun consumePendingSync(context: Context): Map<String, Any>? =
        consumePendingSync(nativePrefs(context))

    fun consumePendingSync(nativePrefs: SharedPreferences): Map<String, Any>? =
        synchronized(lock) {
            val hasState = nativePrefs.getBoolean(KEY_HAS_PENDING_STATE, false)
            val completed = getCompletedSessionsList(nativePrefs)
            if (!hasState && completed.isEmpty()) return@synchronized null

            val snapshot = loadSnapshot(nativePrefs, null)
            val result = mapOf<String, Any>(
                "hasPendingState" to hasState,
                "stopped" to nativePrefs.getBoolean(KEY_STOPPED, false),
                "sessionId" to snapshot.sessionId,
                "isRunning" to snapshot.isRunning,
                "isCountUp" to snapshot.isCountUp,
                "mode" to snapshot.mode,
                "modeLabel" to snapshot.modeLabel,
                "sessionTitle" to snapshot.sessionTitle,
                "sessionIndex" to snapshot.sessionIndex,
                "timeLeftSeconds" to snapshot.timeLeftSeconds,
                "elapsedSeconds" to snapshot.elapsedSeconds,
                "totalDurationSeconds" to snapshot.totalDurationSeconds,
                "targetEndEpochMs" to snapshot.targetEndEpochMs,
                "completedSessions" to completed,
            )
            if (hasState) {
                nativePrefs.edit().putBoolean(KEY_HAS_PENDING_STATE, false).commit()
            }
            result
        }

    /**
     * Recomputes `timeLeftSeconds` and `elapsedSeconds` from monotonic [nowElapsedRealtimeMs]
     * when running, or returns the snapshot unchanged when paused.
     */
    fun refreshedTiming(
        snapshot: Snapshot,
        nowElapsedRealtimeMs: Long = SystemClock.elapsedRealtime(),
        nowEpochMs: Long = System.currentTimeMillis(),
    ): Snapshot {
        if (!snapshot.isRunning) return snapshot
        val remainingMs = when {
            snapshot.targetElapsedRealtimeMs > 0L -> snapshot.targetElapsedRealtimeMs - nowElapsedRealtimeMs
            snapshot.targetEndEpochMs > 0L -> snapshot.targetEndEpochMs - nowEpochMs
            else -> snapshot.timeLeftSeconds * 1000L
        }.coerceAtLeast(0L)
        val timeLeft = ((remainingMs + 999L) / 1000L).toInt().coerceIn(0, snapshot.totalDurationSeconds)
        val elapsed = (snapshot.totalDurationSeconds - timeLeft).coerceIn(0, snapshot.totalDurationSeconds)
        return snapshot.copy(
            timeLeftSeconds = timeLeft,
            elapsedSeconds = elapsed,
        )
    }

    /**
     * Applies a widget control (`togglePlayPause`, `reset`, `skipNext`) to [snapshot]
     * using monotonic [nowElapsedRealtimeMs] and wall-clock [nowEpochMs].
     */
    fun applyControl(
        snapshot: Snapshot,
        widgetAction: String,
        nowElapsedRealtimeMs: Long = SystemClock.elapsedRealtime(),
        nowEpochMs: Long = System.currentTimeMillis(),
    ): Snapshot {
        val current = refreshedTiming(snapshot, nowElapsedRealtimeMs, nowEpochMs)
        return when (widgetAction) {
            PomodoroWidgetContract.ACTION_TOGGLE_PLAY_PAUSE -> {
                if (current.isRunning) {
                    current.copy(
                        isActive = true,
                        isRunning = false,
                        targetEndEpochMs = 0L,
                        targetElapsedRealtimeMs = 0L,
                    )
                } else {
                    val resumeDuration = current.totalDurationSeconds.coerceAtLeast(1)
                    val resumeLeft = if (current.timeLeftSeconds <= 0) resumeDuration else current.timeLeftSeconds
                    val resumeElapsed = (resumeDuration - resumeLeft).coerceIn(0, resumeDuration)
                    current.copy(
                        sessionId = ensureSessionId(current.sessionId),
                        isActive = true,
                        isRunning = true,
                        timeLeftSeconds = resumeLeft,
                        elapsedSeconds = resumeElapsed,
                        targetEndEpochMs = nowEpochMs + resumeLeft * 1000L,
                        targetElapsedRealtimeMs = nowElapsedRealtimeMs + resumeLeft * 1000L,
                    )
                }
            }
            PomodoroWidgetContract.ACTION_RESET -> {
                val duration = current.totalDurationSeconds.coerceAtLeast(1)
                current.copy(
                    sessionId = ensureSessionId(current.sessionId),
                    isActive = true,
                    isRunning = false,
                    timeLeftSeconds = duration,
                    elapsedSeconds = 0,
                    targetEndEpochMs = 0L,
                    targetElapsedRealtimeMs = 0L,
                )
            }
            PomodoroWidgetContract.ACTION_SKIP_NEXT -> {
                advanceQueueSnapshot(
                    snapshot = current,
                    autoStart = false,
                    nowElapsedRealtimeMs = nowElapsedRealtimeMs,
                    nowEpochMs = nowEpochMs,
                )
            }
            else -> current
        }
    }

    fun advanceQueueSnapshot(
        snapshot: Snapshot,
        autoStart: Boolean,
        nowElapsedRealtimeMs: Long = SystemClock.elapsedRealtime(),
        nowEpochMs: Long = System.currentTimeMillis(),
    ): Snapshot {
        val nextIndex: Int
        val nextMode: String
        val nextDuration: Int
        if (snapshot.queueModes.isNotEmpty() && snapshot.queueDurations.isNotEmpty()) {
            nextIndex = (snapshot.sessionIndex + 1) % snapshot.queueModes.size
            nextMode = snapshot.queueModes.getOrElse(nextIndex) { "focus" }
            nextDuration = snapshot.queueDurations.getOrElse(nextIndex) {
                defaultDurationForMode(nextMode)
            }.coerceAtLeast(1)
        } else {
            nextIndex = snapshot.sessionIndex + 1
            nextMode = if (snapshot.mode == "focus") "short_break" else "focus"
            nextDuration = defaultDurationForMode(nextMode)
        }

        val newSessionId = UUID.randomUUID().toString()
        val targetEndEpoch = if (autoStart) nowEpochMs + nextDuration * 1000L else 0L
        val targetElapsed = if (autoStart) nowElapsedRealtimeMs + nextDuration * 1000L else 0L
        return snapshot.copy(
            sessionId = newSessionId,
            isActive = true,
            isRunning = autoStart,
            mode = nextMode,
            modeLabel = labelForMode(nextMode),
            sessionIndex = nextIndex,
            totalDurationSeconds = nextDuration,
            timeLeftSeconds = nextDuration,
            elapsedSeconds = 0,
            targetEndEpochMs = targetEndEpoch,
            targetElapsedRealtimeMs = targetElapsed,
        )
    }

    private fun decodeStringList(raw: String?, fallback: List<String>): List<String> {
        if (raw.isNullOrBlank()) return fallback
        return try {
            val arr = JSONArray(raw)
            val list = ArrayList<String>(arr.length())
            for (i in 0 until arr.length()) {
                list.add(arr.getString(i))
            }
            if (list.isEmpty()) fallback else list
        } catch (_: Exception) {
            fallback
        }
    }

    private fun decodeIntList(raw: String?, fallback: List<Int>): List<Int> {
        if (raw.isNullOrBlank()) return fallback
        return try {
            val arr = JSONArray(raw)
            val list = ArrayList<Int>(arr.length())
            for (i in 0 until arr.length()) {
                list.add(arr.getInt(i).coerceAtLeast(1))
            }
            if (list.isEmpty()) fallback else list
        } catch (_: Exception) {
            fallback
        }
    }
}
