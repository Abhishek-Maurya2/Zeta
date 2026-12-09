import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/pomodoro.dart';

/// Bridges Pomodoro timer state to Android's progress-centric foreground notification.
///
/// No-ops safely on non-Android platforms and in unit/widget test environments.
class PomodoroNotificationService {
  PomodoroNotificationService._();

  static const MethodChannel channel = MethodChannel(
    'zeta/pomodoro_notification',
  );

  static bool _initialized = false;
  static bool _permissionRequested = false;
  static VoidCallback? _onOpenPomodoro;
  static void Function(Map<String, dynamic> state)? _onNativeStateChanged;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Registers native-to-Dart callbacks for notification state sync and deep links.
  static void init({
    VoidCallback? onOpenPomodoro,
    void Function(Map<String, dynamic> state)? onNativeStateChanged,
  }) {
    _onOpenPomodoro = onOpenPomodoro;
    _onNativeStateChanged = onNativeStateChanged;

    if (_initialized || !_isAndroid) return;
    _initialized = true;

    channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onOpenPomodoro':
          _onOpenPomodoro?.call();
          break;
        case 'onNativeStateChanged':
          final raw = call.arguments;
          if (raw is Map) {
            _onNativeStateChanged?.call(_normalizeMap(raw));
          }
          break;
      }
    });

    unawaited(_checkInitialPomodoroRoute());
  }

  static Future<void> _checkInitialPomodoroRoute() async {
    try {
      final route = await channel.invokeMethod<String>(
        'getInitialPomodoroRoute',
      );
      if (route != null && route.isNotEmpty) {
        _onOpenPomodoro?.call();
      }
    } on MissingPluginException {
      // Ignore in tests or older native builds.
    } on PlatformException {
      // Ignore platform errors.
    }
  }

  /// Requests `POST_NOTIFICATIONS` permission on Android 13+ once per session.
  static Future<void> requestPermissionIfNeeded() async {
    if (!_isAndroid || _permissionRequested) return;
    _permissionRequested = true;
    try {
      await channel.invokeMethod<bool>('requestNotificationPermission');
    } on MissingPluginException {
      // Ignore in tests or older native builds.
    } on PlatformException {
      // Ignore platform errors.
    }
  }

  /// Starts or updates the Android progress-centric foreground timer service.
  static Future<void> sync({
    required bool isRunning,
    required PomodoroMode mode,
    required int timeLeftSeconds,
    required int totalDurationSeconds,
    required int targetEndEpochMs,
    required int sessionIndex,
    required int totalSessions,
    required PomodoroNotificationProgressMode progressMode,
    required List<PomodoroSessionItem> queue,
    required bool autoStartBreaks,
    required bool autoStartFocus,
    required bool soundNotification,
    String? sessionId,
    bool isCountUp = false,
    String? sessionTitle,
  }) async {
    if (!_isAndroid) return;
    try {
      final queueModes = queue.isNotEmpty
          ? queue.map((e) => e.mode.toJsonString()).toList()
          : <String>[mode.toJsonString()];
      final queueDurations = queue.isNotEmpty
          ? queue.map((e) => (e.durationMinutes * 60).clamp(1, 86400)).toList()
          : <int>[totalDurationSeconds.clamp(1, 86400)];

      await channel.invokeMethod<void>('startOrUpdate', <String, dynamic>{
        'isRunning': isRunning,
        'isCountUp': isCountUp,
        'sessionId': sessionId ?? '',
        'sessionTitle': sessionTitle ?? mode.label,
        'mode': mode.toJsonString(),
        'modeLabel': mode.label,
        'timeLeftSeconds': timeLeftSeconds,
        'totalDurationSeconds': totalDurationSeconds,
        'targetEndEpochMs': targetEndEpochMs,
        'sessionIndex': sessionIndex,
        'totalSessions': totalSessions,
        'progressMode': progressMode.toJsonString(),
        'queueModes': queueModes,
        'queueDurations': queueDurations,
        'autoStartBreaks': autoStartBreaks,
        'autoStartFocus': autoStartFocus,
        'soundNotification': soundNotification,
      });
    } on MissingPluginException {
      // Ignore in tests or older native builds.
    } on PlatformException {
      // Ignore platform errors.
    }
  }

  /// Acknowledges persisted completed [sessionIds] so native storage clears
  /// only those sessions.
  static Future<bool> ackCompletedSessions(List<String> sessionIds) async {
    if (!_isAndroid || sessionIds.isEmpty) return true;
    try {
      final ok = await channel.invokeMethod<bool>(
        'ackCompletedSessions',
        sessionIds,
      );
      return ok ?? false;
    } on MissingPluginException {
      // Ignore in tests or older native builds.
      return true;
    } on PlatformException {
      return false;
    }
  }

  /// Pulls any background state changes or completed sessions recorded while suspended.
  static Future<Map<String, dynamic>?> consumePendingSync() async {
    if (!_isAndroid) return null;
    try {
      final raw = await channel.invokeMethod<dynamic>('consumePendingSync');
      if (raw is Map) {
        return _normalizeMap(raw);
      }
    } on MissingPluginException {
      // Ignore in tests.
    } on PlatformException {
      // Ignore platform errors.
    }
    return null;
  }

  /// Dismisses the Pomodoro progress notification and stops the foreground service.
  static Future<void> cancel() async {
    if (!_isAndroid) return;
    try {
      await channel.invokeMethod<void>('cancel');
    } on MissingPluginException {
      // Ignore in tests or older native builds.
    } on PlatformException {
      // Ignore platform errors.
    }
  }

  static Map<String, dynamic> _normalizeMap(Map<dynamic, dynamic> raw) {
    final result = <String, dynamic>{};
    raw.forEach((key, value) {
      if (value is List) {
        result[key.toString()] = value
            .map((e) => e is Map ? _normalizeMap(e) : e)
            .toList();
      } else if (value is Map) {
        result[key.toString()] = _normalizeMap(value);
      } else {
        result[key.toString()] = value;
      }
    });
    return result;
  }
}
