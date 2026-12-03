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
  static VoidCallback? _onToggle;
  static VoidCallback? _onSkip;
  static VoidCallback? _onStop;
  static VoidCallback? _onOpenPomodoro;
  static VoidCallback? _onSessionTimeout;

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Registers native-to-Dart callbacks for notification action buttons.
  static void init({
    VoidCallback? onToggle,
    VoidCallback? onSkip,
    VoidCallback? onStop,
    VoidCallback? onOpenPomodoro,
    VoidCallback? onSessionTimeout,
  }) {
    _onToggle = onToggle;
    _onSkip = onSkip;
    _onStop = onStop;
    _onOpenPomodoro = onOpenPomodoro;
    _onSessionTimeout = onSessionTimeout;

    if (_initialized || !_isAndroid) return;
    _initialized = true;

    channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onNotificationAction':
          final action = call.arguments as String?;
          switch (action) {
            case 'toggle':
              _onToggle?.call();
              break;
            case 'skip':
              _onSkip?.call();
              break;
            case 'stop':
              _onStop?.call();
              break;
          }
          break;
        case 'onOpenPomodoro':
          _onOpenPomodoro?.call();
          break;
        case 'onSessionTimeout':
          _onSessionTimeout?.call();
          break;
      }
    });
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

  /// Starts or updates the Android progress-centric notification.
  static Future<void> sync({
    required bool isRunning,
    required PomodoroMode mode,
    required int timeLeftSeconds,
    required int totalDurationSeconds,
    required int sessionIndex,
    required int totalSessions,
    required PomodoroNotificationProgressMode progressMode,
    required List<PomodoroSessionItem> queue,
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
        'mode': mode.toJsonString(),
        'modeLabel': mode.label,
        'timeLeftSeconds': timeLeftSeconds,
        'totalDurationSeconds': totalDurationSeconds,
        'sessionIndex': sessionIndex,
        'totalSessions': totalSessions,
        'progressMode': progressMode.toJsonString(),
        'queueModes': queueModes,
        'queueDurations': queueDurations,
      });
    } on MissingPluginException {
      // Ignore in tests or older native builds.
    } on PlatformException {
      // Ignore platform errors.
    }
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
}
