import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../models/pomodoro.dart';
import '../services/pomodoro_alert_service.dart';
import '../services/pomodoro_notification_service.dart';
import '../services/preferences_service.dart';
import '../utils/performance_trace.dart';
import '../repositories/pomodoro_repository.dart';

class PomodoroProvider extends ChangeNotifier with WidgetsBindingObserver {
  static const String _settingsKey = PreferencesService.keyPomodoroSettings;
  static const String _stateKey = PreferencesService.keyPomodoroState;
  static const int _maxLogEntries = 1000;
  static const Uuid _uuid = Uuid();

  final PomodoroRepository _repository;

  PomodoroSettings _settings = const PomodoroSettings();
  List<PomodoroSessionItem> _queue = [];
  int _activeQueueIndex = 0;
  int _timeLeft = 25 * 60; // in seconds
  int _totalDuration = 25 * 60; // in seconds
  bool _isRunning = false;
  bool _hasActiveSession = false;
  String? _currentSessionId;
  List<PomodoroSessionLog> _sessionLog = [];
  DateTime? _targetEndTime;
  VoidCallback? _onOpenPomodoroRequested;
  bool _pendingOpenPomodoro = false;
  Future<void>? _resumeFuture;

  /// High-frequency ticker notifier for countdown display widgets.
  /// Updates once per second without triggering app-wide notifyListeners() rebuilds.
  final ValueNotifier<int> tickNotifier = ValueNotifier<int>(25 * 60);

  Timer? _timer;
  Timer? _startupSyncTimer;
  bool _isDisposed = false;
  bool _isCloudSyncing = false;
  DateTime _lastSaveTime = DateTime(2000);

  PomodoroProvider({PomodoroRepository? repository})
    : _repository = repository ?? PomodoroRepository() {
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {}
    _init();
}

  // ─── Getters ───────────────────────────────────────────────────────────────
  String _activeTab = 'timer'; // 'timer', 'queue', 'analysis'
  String get activeTab => _activeTab;

  void setActiveTab(String tab) {
    if (_activeTab != tab) {
      _activeTab = tab;
      notifyListeners();
    }
  }

  PomodoroSettings get settings => _settings;
  List<PomodoroSessionItem> get queue => _queue;
  int get activeQueueIndex => _activeQueueIndex;
  int get timeLeft => tickNotifier.value;
  int get totalDuration => _totalDuration;
  bool get isRunning => _isRunning;
  bool get hasActiveSession => _hasActiveSession || _isRunning;
  String? get currentSessionId => _currentSessionId;
  List<PomodoroSessionLog> get sessionLog => _sessionLog;
  bool get isSyncing => _isCloudSyncing || _repository.isSyncing;

  set onOpenPomodoroRequested(VoidCallback? callback) {
    _onOpenPomodoroRequested = callback;
    if (callback != null && _pendingOpenPomodoro) {
      _pendingOpenPomodoro = false;
      callback();
    }
  }

  void _handleOpenPomodoroRequest() {
    final cb = _onOpenPomodoroRequested;
    if (cb != null) {
      cb();
    } else {
      _pendingOpenPomodoro = true;
    }
  }

  /// Reloads session logs from Drift SQLite so sessions persisted by the
  /// background worker while the app was paused are reflected in memory.
  Future<void> reloadSessionsFromLocalDatabase() async {
    final activeResume = _resumeFuture;
    if (activeResume != null) {
      await activeResume;
    }
    final sessions = await _repository.getRecentSessions(limit: 1000);
    _sessionLog = sessions.where((s) => !s.id.startsWith('sample-')).toList()
      ..sort((a, b) => a.completedAt.compareTo(b.completedAt));
    if (!_isDisposed) notifyListeners();
  }
  DateTime? get lastSyncedAt => _repository.lastSyncedAt;
  String? get syncError => _repository.syncError;

  PomodoroSessionItem? get currentSession =>
      _queue.isNotEmpty && _activeQueueIndex < _queue.length
      ? _queue[_activeQueueIndex]
      : null;

  PomodoroMode get mode => currentSession?.mode ?? PomodoroMode.focus;

  double get progress {
    if (_totalDuration <= 0) return 0.0;
    final elapsed = _totalDuration - tickNotifier.value;
    return (elapsed / _totalDuration).clamp(0.0, 1.0);
  }

  bool get isCountUp => _settings.countUp;

  int get elapsedSeconds =>
      (_totalDuration - tickNotifier.value).clamp(0, _totalDuration);

  int get displaySeconds => _settings.countUp ? elapsedSeconds : _timeLeft;

  String get formattedTime {
    final timeToDisplay = displaySeconds;
    final hours = timeToDisplay ~/ 3600;
    final mins = (timeToDisplay % 3600) ~/ 60;
    final secs = timeToDisplay % 60;
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  // ─── Initialization ────────────────────────────────────────────────────────
  Future<void> _init() async {
    _queue = generateQueue(_settings);
    _syncWithCurrentQueueItem();
    final isTest =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (!isTest) {
      PomodoroNotificationService.init(
        onOpenPomodoro: _handleOpenPomodoroRequest,
        onNativeStateChanged: _applyNativeStateSync,
      );
    }
    await _loadFromStorage(reconcileNativeSync: !isTest);
    if (_isDisposed) return;
    if (!isTest) {
      _subscribeToRealtime();
      _startupSyncTimer = Timer(const Duration(seconds: 6), () {
        if (!_isDisposed) unawaited(syncWithCloud());
      });
    }
  }

  void _subscribeToRealtime() {
    _repository.subscribeToRealtime(
      onSessionChange: (session, eventType) {
        if (eventType == 'DELETE') {
          _sessionLog.removeWhere((s) => s.id == session.id);
          unawaited(_repository.deleteSession(session.id, pushToCloud: false));
        } else {
          final idx = _sessionLog.indexWhere((s) => s.id == session.id);
          if (idx != -1) {
            _sessionLog[idx] = session;
          } else {
            _sessionLog.add(session);
            _sessionLog.sort((a, b) => a.completedAt.compareTo(b.completedAt));
            if (_sessionLog.length > _maxLogEntries) {
              _sessionLog = _sessionLog.sublist(
                _sessionLog.length - _maxLogEntries,
              );
            }
          }
        }
        _saveSessionLog();
        if (!_isDisposed) notifyListeners();
      },
    );
  }

  /// Synchronizes local sessions with Supabase database.
  Future<void> syncWithCloud({bool force = false}) =>
      traceAsync('pomodoro.sync_cloud', () => _syncWithCloud(force: force));

  Future<void> _syncWithCloud({bool force = false}) async {
    if (_isDisposed || _isCloudSyncing) return;
    _startupSyncTimer?.cancel();
    _isCloudSyncing = true;
    try {
      final masterSync =
          PreferencesService.instance.getBool('zeta_master_sync_enabled') ??
          true;
      if (!masterSync && !force) return;
      final sessions = await _repository.syncWithCloud(
        force: force,
        recentLimit: _maxLogEntries,
      );
      if (sessions == null || _repository.syncError != null) return;
      _sessionLog = sessions.where((s) => !s.id.startsWith('sample-')).toList()
        ..sort((a, b) => a.completedAt.compareTo(b.completedAt));
      if (!_isDisposed) notifyListeners();
    } catch (e) {
      debugPrint('PomodoroProvider: Cloud sync note: $e');
    } finally {
      _isCloudSyncing = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> _loadFromStorage({bool reconcileNativeSync = false}) =>
      traceAsync(
        'pomodoro.load_local',
        () => _loadFromStorageImpl(reconcileNativeSync: reconcileNativeSync),
      );

  Future<void> _loadFromStorageImpl({bool reconcileNativeSync = false}) async {
    try {
      final prefs = PreferencesService.instance;

      // Load Settings
      final settingsRaw = prefs.getString(_settingsKey);
      if (settingsRaw != null) {
        final map = jsonDecode(settingsRaw) as Map<String, dynamic>;
        _settings = PomodoroSettings.fromJson(map);
      }

      // Load sessions from SQLite (drift)
      final sessions = await _repository.getRecentSessions(limit: 1000);
      _sessionLog = sessions.where((s) => !s.id.startsWith('sample-')).toList()
        ..sort((a, b) => a.completedAt.compareTo(b.completedAt));

      // Re-generate queue with restored settings
      _queue = generateQueue(_settings);

      // Restore active timer state (session index, remaining/elapsed time)
      var pendingExpiredCompletion = false;
      final stateRaw = prefs.getString(_stateKey);
      if (stateRaw != null) {
        final stateMap = jsonDecode(stateRaw) as Map<String, dynamic>;
        final savedIndex = stateMap['activeQueueIndex'] as int? ?? 0;
        final savedTimeLeft = stateMap['timeLeft'] as int?;
        final savedTotalDuration = stateMap['totalDuration'] as int?;
        final savedSessionId = stateMap['sessionId'] as String?;
        _currentSessionId =
            (savedSessionId != null && savedSessionId.isNotEmpty)
                ? savedSessionId
                : null;

        if (savedIndex >= 0 && savedIndex < _queue.length) {
          _activeQueueIndex = savedIndex;
        } else {
          _activeQueueIndex = 0;
        }

        final queueItem = _queue[_activeQueueIndex];
        final queueDurationSeconds = queueItem.durationMinutes * 60;
        _totalDuration = (savedTotalDuration != null && savedTotalDuration > 0)
            ? savedTotalDuration
            : queueDurationSeconds;

        if (savedTimeLeft != null &&
            savedTimeLeft > 0 &&
            savedTimeLeft <= _totalDuration) {
          _timeLeft = savedTimeLeft;
        } else {
          _timeLeft = _totalDuration;
        }

        final wasRunning = stateMap['isRunning'] as bool? ?? false;
        final targetEndTimeMs = stateMap['targetEndTime'] as int?;
        final savedHasActive = stateMap['hasActiveSession'] as bool?;

        // Exact wall-clock resume calculation
        if (targetEndTimeMs != null && wasRunning) {
          final target = DateTime.fromMillisecondsSinceEpoch(targetEndTimeMs);
          final now = DateTime.now();
          final remaining = _remainingSecondsTo(target, now);

          if (remaining <= 0) {
            _timeLeft = 0;
            _isRunning = false;
            _hasActiveSession = false;
            _targetEndTime = null;
            tickNotifier.value = 0;
            pendingExpiredCompletion = true;
          } else {
            _timeLeft = remaining;
            _isRunning = true;
            _hasActiveSession = true;
            _targetEndTime = target;
            tickNotifier.value = remaining;
            _timer?.cancel();
            _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
          }
        } else {
          _isRunning = false;
          _targetEndTime = null;
          _hasActiveSession =
              savedHasActive ??
              (wasRunning ||
                  _timeLeft < _totalDuration ||
                  _activeQueueIndex > 0);
        }
      } else {
        _activeQueueIndex = 0;
        _hasActiveSession = false;
        _currentSessionId = null;
        _syncWithCurrentQueueItem();
      }

      if (reconcileNativeSync) {
        final reconciledState = await _reconcilePendingNativeSync();
        if (!reconciledState && pendingExpiredCompletion) {
          _onSessionComplete();
        }
      } else if (pendingExpiredCompletion) {
        _onSessionComplete();
      }

      tickNotifier.value = _timeLeft;
      if (!_isDisposed) notifyListeners();
    } catch (e) {
      debugPrint('PomodoroProvider: _loadFromStorage error - $e');
    }
  }

  Future<void> _saveSettings() async {
    try {
      final prefs = PreferencesService.instance;
      await prefs.setString(_settingsKey, jsonEncode(_settings.toJson()));
    } catch (_) {}
  }

  int _remainingSecondsTo(DateTime target, DateTime now) {
    final diffMs = target.difference(now).inMilliseconds;
    if (diffMs <= 0) return 0;
    return ((diffMs + 999) ~/ 1000).clamp(0, _totalDuration);
  }

  String _ensureSessionId() {
    final existing = _currentSessionId;
    if (existing != null && existing.isNotEmpty) return existing;
    final created = _uuid.v4();
    _currentSessionId = created;
    return created;
  }

  Future<void> _saveActiveState() async {
    try {
      final prefs = PreferencesService.instance;
      final now = DateTime.now();
      final currentRemaining = (_isRunning && _targetEndTime != null)
          ? _remainingSecondsTo(_targetEndTime!, now)
          : _timeLeft;
      final stateData = <String, dynamic>{
        'activeQueueIndex': _activeQueueIndex,
        'timeLeft': currentRemaining,
        'totalDuration': _totalDuration,
        'mode': mode.toJsonString(),
        'isRunning': _isRunning,
        'hasActiveSession': hasActiveSession,
        'savedAt': now.millisecondsSinceEpoch,
        if (_currentSessionId != null && _currentSessionId!.isNotEmpty)
          'sessionId': _currentSessionId,
        if (_targetEndTime != null)
          'targetEndTime': _targetEndTime!.millisecondsSinceEpoch,
      };
      await prefs.setString(_stateKey, jsonEncode(stateData));
    } catch (_) {}
  }

  Future<void> _saveSessionLog() async {
    // Persist to SQLite via repository.
    try {
      await _repository.saveSessionsBatch(_sessionLog, pushToCloud: false);
    } catch (e) {
      debugPrint('PomodoroProvider: _saveSessionLog error - $e');
    }
  }

  void _syncWithCurrentQueueItem() {
    if (_queue.isEmpty) return;
    if (_activeQueueIndex >= _queue.length) {
      _activeQueueIndex = 0;
    }
    final item = _queue[_activeQueueIndex];
    _totalDuration = item.durationMinutes * 60;
    _timeLeft = _totalDuration;
    tickNotifier.value = _timeLeft;
  }

  void _syncNotification() {
    if (!_settings.progressNotificationEnabled) {
      unawaited(PomodoroNotificationService.cancel());
      return;
    }
    unawaited(
      PomodoroNotificationService.sync(
        isRunning: _isRunning,
        isCountUp: _settings.countUp,
        sessionId: _ensureSessionId(),
        sessionTitle: currentSession?.label ?? mode.label,
        mode: mode,
        timeLeftSeconds: _timeLeft,
        totalDurationSeconds: _totalDuration,
        targetEndEpochMs: _targetEndTime?.millisecondsSinceEpoch ?? 0,
        sessionIndex: _activeQueueIndex,
        totalSessions: _queue.isNotEmpty ? _queue.length : 1,
        progressMode: _settings.notificationProgressMode,
        queue: _queue,
        autoStartBreaks: _settings.autoStartBreaks,
        autoStartFocus: _settings.autoStartFocus,
        soundNotification: _settings.soundNotification,
      ),
    );
  }

  Future<bool> _reconcilePendingNativeSync() async {
    final pending = await PomodoroNotificationService.consumePendingSync();
    if (pending != null && !_isDisposed) {
      await _applyNativeStateSyncAsync(pending);
      return pending['hasPendingState'] as bool? ?? true;
    }
    return false;
  }

  void _applyNativeStateSync(Map<String, dynamic> syncData) {
    unawaited(_applyNativeStateSyncAsync(syncData));
  }

  Future<void> _applyNativeStateSyncAsync(Map<String, dynamic> syncData) async {
    if (_isDisposed) return;

    final completed = syncData['completedSessions'];
    final entriesToSave = <PomodoroSessionLog>[];
    final ackIds = <String>[];
    if (completed is List) {
      for (final item in completed) {
        if (item is Map) {
          final completedMode = PomodoroMode.fromString(
            item['mode']?.toString() ?? 'focus',
          );
          final minutes = (item['minutes'] as num?)?.toInt() ?? 25;
          final completedAt =
              (item['completedAt'] as num?)?.toInt() ??
              DateTime.now().millisecondsSinceEpoch;
          final rawSessionId = item['sessionId']?.toString().trim() ?? '';
          final sessionId = rawSessionId.isNotEmpty
              ? rawSessionId
              : '$completedAt-${completedMode.toJsonString()}';
          final logEntry = PomodoroSessionLog(
            id: sessionId,
            mode: completedMode,
            minutes: minutes > 0 ? minutes : 1,
            completedAt: completedAt,
          );
          if (!_sessionLog.any((s) => s.id == logEntry.id)) {
            _sessionLog.add(logEntry);
            _sessionLog.sort((a, b) => a.completedAt.compareTo(b.completedAt));
            if (_sessionLog.length > _maxLogEntries) {
              _sessionLog = _sessionLog.sublist(
                _sessionLog.length - _maxLogEntries,
              );
            }
          }
          entriesToSave.add(logEntry);
          if (rawSessionId.isNotEmpty) {
            ackIds.add(rawSessionId);
          }
        }
      }
    }

    final hasPendingState = syncData['hasPendingState'] as bool? ?? true;
    if (!hasPendingState) {
      notifyListeners();
      await _persistAndAckNativeSessions(entriesToSave, ackIds);
      return;
    }

    final stopped = syncData['stopped'] as bool? ?? false;
    if (stopped) {
      _timer?.cancel();
      _timer = null;
      _isRunning = false;
      _hasActiveSession = false;
      _currentSessionId = null;
      _targetEndTime = null;
      _syncWithCurrentQueueItem();
      unawaited(_saveActiveState());
      notifyListeners();
      await _persistAndAckNativeSessions(entriesToSave, ackIds);
      return;
    }

    final nextIndex = (syncData['sessionIndex'] as num?)?.toInt();
    if (nextIndex != null && nextIndex >= 0 && nextIndex < _queue.length) {
      _activeQueueIndex = nextIndex;
    }

    final totalDuration = (syncData['totalDurationSeconds'] as num?)?.toInt();
    if (totalDuration != null && totalDuration > 0) {
      _totalDuration = totalDuration;
    }

    final nativeSessionId = syncData['sessionId']?.toString().trim();
    if (nativeSessionId != null && nativeSessionId.isNotEmpty) {
      _currentSessionId = nativeSessionId;
    }

    final isRunning = syncData['isRunning'] as bool? ?? false;
    final targetEndMs = (syncData['targetEndEpochMs'] as num?)?.toInt() ?? 0;
    final reportedTimeLeft =
        (syncData['timeLeftSeconds'] as num?)?.toInt() ?? _totalDuration;

    _timer?.cancel();
    _timer = null;
    _hasActiveSession = true;

    if (isRunning && targetEndMs > 0) {
      _targetEndTime = DateTime.fromMillisecondsSinceEpoch(targetEndMs);
      _timeLeft = _remainingSecondsTo(_targetEndTime!, DateTime.now());
      tickNotifier.value = _timeLeft;
      _isRunning = true;
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    } else {
      _isRunning = false;
      _targetEndTime = null;
      _timeLeft = reportedTimeLeft.clamp(0, _totalDuration);
      tickNotifier.value = _timeLeft;
    }

    unawaited(_saveActiveState());
    notifyListeners();
    await _persistAndAckNativeSessions(entriesToSave, ackIds);
  }

  Future<void> _persistAndAckNativeSessions(
    List<PomodoroSessionLog> entries,
    List<String> ackIds,
  ) async {
    if (entries.isEmpty) return;
    try {
      await _repository.saveSessionsBatch(entries);
      if (ackIds.isNotEmpty) {
        await PomodoroNotificationService.ackCompletedSessions(ackIds);
      }
    } catch (e) {
      debugPrint('PomodoroProvider: Failed to persist/ack native sessions: $e');
    }
  }

  // ─── Timer Controls ────────────────────────────────────────────────────────
  void startTimer() {
    if (_isRunning) return;
    _ensureSessionId();
    _isRunning = true;
    _hasActiveSession = true;
    _targetEndTime = DateTime.now().add(Duration(seconds: _timeLeft));
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _saveActiveState();
    if (_settings.progressNotificationEnabled) {
      unawaited(PomodoroNotificationService.requestPermissionIfNeeded());
    }
    _syncNotification();
    notifyListeners();
  }

  void pauseTimer() {
    if (!_isRunning) return;
    if (_targetEndTime != null) {
      _timeLeft = _remainingSecondsTo(_targetEndTime!, DateTime.now());
      tickNotifier.value = _timeLeft;
    }
    _isRunning = false;
    _targetEndTime = null;
    _timer?.cancel();
    _timer = null;
    _saveActiveState();
    _syncNotification();
    notifyListeners();
  }

  void toggleTimer() {
    if (_isRunning) {
      pauseTimer();
    } else {
      startTimer();
    }
  }

  void resetTimer() {
    _recordPartialSessionIfEligible();
    pauseTimer();
    _hasActiveSession = false;
    _currentSessionId = null;
    _syncWithCurrentQueueItem();
    _saveActiveState();
    unawaited(PomodoroNotificationService.cancel());
    notifyListeners();
  }

  void skipSession() {
    _recordPartialSessionIfEligible();
    pauseTimer();
    _currentSessionId = null;
    _advanceQueue(userInitiated: true);
  }

  void jumpToSession(int index) {
    if (index < 0 || index >= _queue.length || index == _activeQueueIndex) {
      return;
    }
    _recordPartialSessionIfEligible();
    pauseTimer();
    _currentSessionId = null;
    _activeQueueIndex = index;
    _syncWithCurrentQueueItem();
    _saveActiveState();
    _syncNotification();
    notifyListeners();
  }

  void _tick() {
    if (!_isRunning || _targetEndTime == null) return;
    final now = DateTime.now();
    final remaining = _remainingSecondsTo(_targetEndTime!, now);
    if (remaining <= 0) {
      _timeLeft = 0;
      tickNotifier.value = 0;
      notifyListeners();
      _onSessionComplete();
    } else {
      if (_timeLeft != remaining) {
        _timeLeft = remaining;
        tickNotifier.value = remaining;
        // Throttle disk writes to at most every 50 seconds
        if (now.difference(_lastSaveTime).inSeconds >= 50) {
          _lastSaveTime = now;
          _saveActiveState();
        }
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_onAppResumed());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      // Stop the 1s Dart timer while backgrounded so the OS can suspend at 0% CPU;
      // on resume, remaining time is recalculated from _targetEndTime.
      _timer?.cancel();
      _timer = null;
      _saveActiveState();
    } else if (state == AppLifecycleState.inactive) {
      _saveActiveState();
    }
  }

  Future<void> _onAppResumed() {
    final existing = _resumeFuture;
    if (existing != null) return existing;
    final future = _onAppResumedImpl();
    _resumeFuture = future;
    future.whenComplete(() {
      if (identical(_resumeFuture, future)) {
        _resumeFuture = null;
      }
    });
    return future;
  }

  Future<void> _onAppResumedImpl() async {
    await _reconcilePendingNativeSync();
    if (_isDisposed) return;
    if (_isRunning && _targetEndTime != null) {
      final now = DateTime.now();
      final remaining = _remainingSecondsTo(_targetEndTime!, now);
      if (remaining <= 0) {
        _timeLeft = 0;
        tickNotifier.value = 0;
        notifyListeners();
        _onSessionComplete();
      } else {
        _timeLeft = remaining;
        tickNotifier.value = remaining;
        _timer?.cancel();
        _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
        notifyListeners();
      }
    }
    unawaited(syncWithCloud());
  }

  void _onSessionComplete() {
    pauseTimer();
    unawaited(
      PomodoroAlertService.playSessionComplete(
        soundEnabled: _settings.soundNotification,
      ),
    );

    // Log the completed session
    final currentItem = currentSession;
    final completedSessionId = _currentSessionId ?? _uuid.v4();
    _currentSessionId = null;
    if (currentItem != null) {
      final logEntry = PomodoroSessionLog(
        id: completedSessionId,
        mode: currentItem.mode,
        minutes: currentItem.durationMinutes,
        completedAt: DateTime.now().millisecondsSinceEpoch,
      );
      if (!_sessionLog.any((s) => s.id == logEntry.id)) {
        _sessionLog.add(logEntry);
        if (_sessionLog.length > _maxLogEntries) {
          _sessionLog = _sessionLog.sublist(_sessionLog.length - _maxLogEntries);
        }
      }
      unawaited(_repository.saveSession(logEntry));
    }

    // Determine auto-start for next session
    final nextIndex = (_activeQueueIndex + 1) % _queue.length;
    final nextItem = _queue[nextIndex];
    final shouldAutoStart = nextItem.mode == PomodoroMode.focus
        ? _settings.autoStartFocus
        : _settings.autoStartBreaks;

    _advanceQueue(autoStart: shouldAutoStart);
  }

  void _advanceQueue({bool userInitiated = false, bool autoStart = false}) {
    if (_queue.isEmpty) return;

    final nextIndex = _activeQueueIndex + 1;
    if (nextIndex >= _queue.length) {
      // Cycle completed -> regenerate queue
      _queue = generateQueue(_settings);
      _activeQueueIndex = 0;
    } else {
      _activeQueueIndex = nextIndex;
    }

    _syncWithCurrentQueueItem();
    _saveActiveState();

    if (autoStart && !userInitiated) {
      startTimer();
    } else {
      _syncNotification();
      notifyListeners();
    }
  }

  void _recordPartialSessionIfEligible() {
    final elapsedSeconds = _totalDuration - _timeLeft;
    // Require at least 60 seconds to count towards stats
    if (elapsedSeconds < 60) return;

    final elapsedMinutes = (elapsedSeconds / 60).round();
    if (elapsedMinutes < 1) return;

    final logEntry = PomodoroSessionLog(
      id: _uuid.v4(),
      mode: mode,
      minutes: elapsedMinutes,
      completedAt: DateTime.now().millisecondsSinceEpoch,
    );
    _sessionLog.add(logEntry);
    if (_sessionLog.length > _maxLogEntries) {
      _sessionLog = _sessionLog.sublist(_sessionLog.length - _maxLogEntries);
    }
    unawaited(_repository.saveSession(logEntry));
  }

  // ─── Settings & Management ────────────────────────────────────────────────
  void updateSettings(PomodoroSettings newSettings) {
    final oldSkipBreaks = _settings.skipBreaks;
    final oldInterval = _settings.longBreakInterval;
    final oldFocus = _settings.focusDuration;
    final oldShort = _settings.shortBreakDuration;
    final oldLong = _settings.longBreakDuration;
    final oldCountUp = _settings.countUp;

    _settings = newSettings;
    _saveSettings();

    // Re-generate queue if durations, intervals or break skipping changed
    if (oldSkipBreaks != newSettings.skipBreaks ||
        oldInterval != newSettings.longBreakInterval ||
        oldFocus != newSettings.focusDuration ||
        oldShort != newSettings.shortBreakDuration ||
        oldLong != newSettings.longBreakDuration) {
      _queue = generateQueue(_settings);
      if (_activeQueueIndex >= _queue.length) {
        _activeQueueIndex = 0;
      }
      if (!_isRunning) {
        _syncWithCurrentQueueItem();
      }
      _saveActiveState();
    }
    if (oldCountUp != newSettings.countUp && hasActiveSession) {
      _syncNotification();
    }
    notifyListeners();
  }

  void resetToDefaultSettings() {
    updateSettings(const PomodoroSettings());
  }

  Future<void> clearSessionLog() async {
    _sessionLog.clear();
    await _repository.clearSessions();
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _startupSyncTimer?.cancel();
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    _saveActiveState();
    _timer?.cancel();

    tickNotifier.dispose();
    super.dispose();
  }
}
