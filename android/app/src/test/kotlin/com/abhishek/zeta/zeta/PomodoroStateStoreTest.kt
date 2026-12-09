package com.abhishek.zeta.zeta

import android.content.SharedPreferences
import org.json.JSONArray
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors

class PomodoroStateStoreTest {

    @Test
    fun saveSnapshot_and_loadSnapshot_persistsAllFieldsAndWidgetPrefs() {
        val nativePrefs = TestSharedPreferences()
        val widgetPrefs = TestSharedPreferences()

        val snapshot = PomodoroStateStore.Snapshot(
            sessionId = "sess-123",
            isActive = true,
            isRunning = true,
            isCountUp = true,
            mode = "focus",
            modeLabel = "Focus",
            sessionTitle = "Deep Work",
            elapsedSeconds = 300,
            timeLeftSeconds = 1200,
            totalDurationSeconds = 1500,
            targetEndEpochMs = 2_000_000L,
            targetElapsedRealtimeMs = 1_500_000L,
            sessionIndex = 2,
            totalSessions = 4,
            progressMode = "queue",
            queueModes = listOf("focus", "short_break", "focus", "long_break"),
            queueDurations = listOf(1500, 300, 1500, 900),
            autoStartBreaks = true,
            autoStartFocus = false,
            soundNotification = true,
        )

        assertTrue(
            PomodoroStateStore.saveSnapshot(
                nativePrefs = nativePrefs,
                widgetPrefs = widgetPrefs,
                snapshot = snapshot,
                markPendingForDart = true,
                stopped = false,
            ),
        )

        val loaded = PomodoroStateStore.loadSnapshot(nativePrefs, widgetPrefs)
        assertEquals(snapshot, loaded)
        assertTrue(widgetPrefs.getBoolean(PomodoroWidgetContract.KEY_IS_RUNNING, false))
        assertTrue(widgetPrefs.getBoolean(PomodoroWidgetContract.KEY_IS_COUNT_UP, false))
        assertEquals(300, widgetPrefs.getInt(PomodoroWidgetContract.KEY_ELAPSED_SECONDS, -1))
        assertEquals(1200, widgetPrefs.getInt(PomodoroWidgetContract.KEY_TIME_LEFT_SECONDS, -1))
        assertEquals("Deep Work", widgetPrefs.getString(PomodoroWidgetContract.KEY_SESSION_TITLE, ""))
    }

    @Test
    fun appendCompletedSession_deduplicatesBySessionId() {
        val nativePrefs = TestSharedPreferences()

        assertTrue(
            PomodoroStateStore.appendCompletedSession(
                nativePrefs = nativePrefs,
                sessionId = "sess-1",
                mode = "focus",
                minutes = 25,
                completedAtMs = 1000L,
            ),
        )
        assertTrue(
            PomodoroStateStore.appendCompletedSession(
                nativePrefs = nativePrefs,
                sessionId = "sess-1",
                mode = "focus",
                minutes = 25,
                completedAtMs = 1005L,
            ),
        )

        val list = PomodoroStateStore.getCompletedSessionsList(nativePrefs)
        assertEquals(1, list.size)
        assertEquals("sess-1", list[0]["sessionId"])
        assertEquals(1000L, list[0]["completedAt"])
    }

    @Test
    fun ackCompletedSessions_clearsOnlySpecifiedIds_andPreservesOthers() {
        val nativePrefs = TestSharedPreferences()
        PomodoroStateStore.appendCompletedSession(nativePrefs, "sess-1", "focus", 25, 1000L)
        PomodoroStateStore.appendCompletedSession(nativePrefs, "sess-2", "short_break", 5, 2000L)
        PomodoroStateStore.appendCompletedSession(nativePrefs, "sess-3", "focus", 25, 3000L)

        assertTrue(PomodoroStateStore.ackCompletedSessions(nativePrefs, listOf("sess-1", "sess-3")))

        val remaining = PomodoroStateStore.getCompletedSessionsList(nativePrefs)
        assertEquals(1, remaining.size)
        assertEquals("sess-2", remaining[0]["sessionId"])
    }

    @Test
    fun ackCompletedSessions_malformedJson_doesNotWipePrefs() {
        val nativePrefs = TestSharedPreferences()
        nativePrefs.edit().putString(PomodoroStateStore.KEY_COMPLETED_SESSIONS, "{bad-json").commit()

        assertFalse(PomodoroStateStore.ackCompletedSessions(nativePrefs, listOf("sess-1")))
        assertEquals(
            "{bad-json",
            nativePrefs.getString(PomodoroStateStore.KEY_COMPLETED_SESSIONS, null),
        )
    }

    @Test
    fun consumePendingSync_preservesCompletedSessionsUntilAcked() {
        val nativePrefs = TestSharedPreferences()
        val snapshot = PomodoroStateStore.Snapshot(
            sessionId = "sess-active",
            isActive = true,
            isRunning = false,
            isCountUp = true,
            mode = "focus",
            timeLeftSeconds = 900,
            elapsedSeconds = 600,
            totalDurationSeconds = 1500,
        )
        PomodoroStateStore.saveSnapshot(
            nativePrefs = nativePrefs,
            widgetPrefs = null,
            snapshot = snapshot,
            markPendingForDart = true,
            stopped = false,
        )
        PomodoroStateStore.appendCompletedSession(nativePrefs, "sess-done", "focus", 25, 5000L)

        val pending = PomodoroStateStore.consumePendingSync(nativePrefs)
        assertNotNull(pending)
        assertEquals(true, pending!!["hasPendingState"])
        assertEquals(true, pending["isCountUp"])
        assertEquals("sess-active", pending["sessionId"])
        @Suppress("UNCHECKED_CAST")
        val completed = pending["completedSessions"] as List<Map<String, Any>>
        assertEquals(1, completed.size)
        assertEquals("sess-done", completed[0]["sessionId"])

        // Completed session must still be present until explicitly acked.
        assertEquals(1, PomodoroStateStore.getCompletedSessionsList(nativePrefs).size)

        // Second consume still returns completedSessions while pending state flag is cleared.
        val secondPending = PomodoroStateStore.consumePendingSync(nativePrefs)
        assertNotNull(secondPending)
        assertEquals(false, secondPending!!["hasPendingState"])

        // After ack, consumePendingSync returns null.
        assertTrue(PomodoroStateStore.ackCompletedSessions(nativePrefs, listOf("sess-done")))
        assertNull(PomodoroStateStore.consumePendingSync(nativePrefs))
    }

    @Test
    fun applyControl_togglePauseResumeAndSkip_usesMonotonicTiming() {
        val running = PomodoroStateStore.Snapshot(
            sessionId = "sess-a",
            isActive = true,
            isRunning = true,
            isCountUp = true,
            mode = "focus",
            modeLabel = "Focus",
            elapsedSeconds = 0,
            timeLeftSeconds = 1500,
            totalDurationSeconds = 1500,
            targetEndEpochMs = 10_000_000L + 1_500_000L,
            targetElapsedRealtimeMs = 500_000L + 1_500_000L,
            sessionIndex = 0,
            queueModes = listOf("focus", "short_break"),
            queueDurations = listOf(1500, 300),
        )

        // Pause 100s later using monotonic elapsedRealtime
        val paused = PomodoroStateStore.applyControl(
            snapshot = running,
            widgetAction = PomodoroWidgetContract.ACTION_TOGGLE_PLAY_PAUSE,
            nowElapsedRealtimeMs = 500_000L + 100_000L,
            nowEpochMs = 10_000_000L + 100_000L,
        )
        assertFalse(paused.isRunning)
        assertTrue(paused.isActive)
        assertEquals(1400, paused.timeLeftSeconds)
        assertEquals(100, paused.elapsedSeconds)
        assertEquals(0L, paused.targetElapsedRealtimeMs)

        // Resume at new monotonic time
        val resumed = PomodoroStateStore.applyControl(
            snapshot = paused,
            widgetAction = PomodoroWidgetContract.ACTION_TOGGLE_PLAY_PAUSE,
            nowElapsedRealtimeMs = 700_000L,
            nowEpochMs = 11_000_000L,
        )
        assertTrue(resumed.isRunning)
        assertEquals("sess-a", resumed.sessionId)
        assertEquals(700_000L + 1_400_000L, resumed.targetElapsedRealtimeMs)
        assertEquals(11_000_000L + 1_400_000L, resumed.targetEndEpochMs)

        // Skip advances queue and generates a new sessionId
        val skipped = PomodoroStateStore.applyControl(
            snapshot = resumed,
            widgetAction = PomodoroWidgetContract.ACTION_SKIP_NEXT,
            nowElapsedRealtimeMs = 710_000L,
            nowEpochMs = 11_010_000L,
        )
        assertFalse(skipped.isRunning)
        assertEquals("short_break", skipped.mode)
        assertEquals("Short break", skipped.modeLabel)
        assertEquals(300, skipped.totalDurationSeconds)
        assertEquals(300, skipped.timeLeftSeconds)
        assertEquals(0, skipped.elapsedSeconds)
        assertEquals(1, skipped.sessionIndex)
        assertNotEquals("sess-a", skipped.sessionId)
    }

    @Test
    fun concurrentAppendAndAck_isThreadSafe() {
        val nativePrefs = TestSharedPreferences()
        val threads = 8
        val perThread = 15
        val pool = Executors.newFixedThreadPool(threads)
        val latch = CountDownLatch(threads)

        for (t in 0 until threads) {
            pool.execute {
                try {
                    for (i in 0 until perThread) {
                        PomodoroStateStore.appendCompletedSession(
                            nativePrefs = nativePrefs,
                            sessionId = "t$t-s$i",
                            mode = "focus",
                            minutes = 25,
                            completedAtMs = (t * 100 + i).toLong(),
                        )
                    }
                } finally {
                    latch.countDown()
                }
            }
        }
        latch.await()
        pool.shutdown()

        val all = PomodoroStateStore.getCompletedSessionsList(nativePrefs)
        assertEquals(threads * perThread, all.size)

        val raw = JSONArray(nativePrefs.getString(PomodoroStateStore.KEY_COMPLETED_SESSIONS, "[]"))
        assertEquals(threads * perThread, raw.length())
    }

    private class TestSharedPreferences : SharedPreferences {
        private val data = LinkedHashMap<String, Any?>()
        private val lock = Any()

        override fun getAll(): MutableMap<String, *> = synchronized(lock) { LinkedHashMap(data) }
        override fun getString(key: String?, defValue: String?): String? =
            synchronized(lock) { data[key] as? String ?: defValue }
        @Suppress("UNCHECKED_CAST")
        override fun getStringSet(key: String?, defValues: MutableSet<String>?): MutableSet<String>? =
            synchronized(lock) { (data[key] as? Set<String>)?.toMutableSet() ?: defValues }
        override fun getInt(key: String?, defValue: Int): Int =
            synchronized(lock) { data[key] as? Int ?: defValue }
        override fun getLong(key: String?, defValue: Long): Long =
            synchronized(lock) { data[key] as? Long ?: defValue }
        override fun getFloat(key: String?, defValue: Float): Float =
            synchronized(lock) { data[key] as? Float ?: defValue }
        override fun getBoolean(key: String?, defValue: Boolean): Boolean =
            synchronized(lock) { data[key] as? Boolean ?: defValue }
        override fun contains(key: String?): Boolean = synchronized(lock) { data.containsKey(key) }
        override fun edit(): SharedPreferences.Editor = EditorImpl()
        override fun registerOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) = Unit
        override fun unregisterOnSharedPreferenceChangeListener(listener: SharedPreferences.OnSharedPreferenceChangeListener?) = Unit

        private inner class EditorImpl : SharedPreferences.Editor {
            private val pending = LinkedHashMap<String, Any?>()
            private var clearAll = false

            override fun putString(key: String?, value: String?): SharedPreferences.Editor = apply {
                if (key != null) pending[key] = value
            }
            override fun putStringSet(key: String?, values: MutableSet<String>?): SharedPreferences.Editor = apply {
                if (key != null) pending[key] = values?.toSet()
            }
            override fun putInt(key: String?, value: Int): SharedPreferences.Editor = apply {
                if (key != null) pending[key] = value
            }
            override fun putLong(key: String?, value: Long): SharedPreferences.Editor = apply {
                if (key != null) pending[key] = value
            }
            override fun putFloat(key: String?, value: Float): SharedPreferences.Editor = apply {
                if (key != null) pending[key] = value
            }
            override fun putBoolean(key: String?, value: Boolean): SharedPreferences.Editor = apply {
                if (key != null) pending[key] = value
            }
            override fun remove(key: String?): SharedPreferences.Editor = apply {
                if (key != null) pending[key] = null
            }
            override fun clear(): SharedPreferences.Editor = apply {
                clearAll = true
                pending.clear()
            }
            override fun commit(): Boolean {
                synchronized(lock) {
                    if (clearAll) data.clear()
                    for ((k, v) in pending) {
                        if (v == null) data.remove(k) else data[k] = v
                    }
                }
                return true
            }
            override fun apply() {
                commit()
            }
        }
    }
}
