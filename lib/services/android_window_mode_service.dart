import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Tracks whether the Android host is running in desktop, laptop, or
/// freeform/multi-window mode where top SafeArea padding should be suppressed.
class AndroidWindowModeService with WidgetsBindingObserver {
  AndroidWindowModeService._();

  static final AndroidWindowModeService instance = AndroidWindowModeService._();

  static const MethodChannel _channel = MethodChannel('zeta/window_mode');

  final ValueNotifier<bool> removeTopSafeArea = ValueNotifier<bool>(false);

  bool _initialized = false;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (_initialized || !_isAndroid) return;
    _initialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWindowModeChanged' && call.arguments is bool) {
        _setRemoveTopSafeArea(call.arguments as bool);
      }
    });

    WidgetsBinding.instance.addObserver(this);
    await refresh();
  }

  Future<void> refresh() async {
    if (!_isAndroid) return;
    try {
      final result = await _channel
          .invokeMethod<bool>('shouldRemoveTopSafeArea')
          .timeout(const Duration(milliseconds: 200));
      if (result != null) {
        _setRemoveTopSafeArea(result);
      }
    } catch (_) {
      // Ignore if running in tests or before the platform channel attaches.
    }
  }

  @override
  void didChangeMetrics() {
    unawaited(refresh());
  }

  void _setRemoveTopSafeArea(bool value) {
    if (removeTopSafeArea.value != value) {
      removeTopSafeArea.value = value;
    }
  }
}
