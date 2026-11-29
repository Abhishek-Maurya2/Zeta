import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/haptics.dart';
import 'pomodoro_alert_stub.dart'
    if (dart.library.js_interop) 'pomodoro_alert_web.dart' as web_alert;

/// Plays completion chimes and haptics for finished Pomodoro sessions.
class PomodoroAlertService {
  PomodoroAlertService._();

  static const MethodChannel _channel = MethodChannel('zeta/pomodoro_sound');

  static Future<void> playSessionComplete({
    required bool soundEnabled,
  }) async {
    if (!soundEnabled) return;

    ZetaHaptics.heavy();

    if (kIsWeb) {
      await web_alert.playWebCompletionChime();
      return;
    }

    if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.windows) {
      try {
        await _channel.invokeMethod<void>('playCompletionChime');
        return;
      } on MissingPluginException {
        // Fall through to SystemSound if running in tests or older native binary.
      } on PlatformException {
        // Fall through to SystemSound on unexpected platform error.
      }
    }

    await SystemSound.play(SystemSoundType.alert);
  }
}
