import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Tracks the top SafeArea override (in logical dp) for Android desktop,
/// laptop, or multi-window modes.
///
/// - `null`: leave system top SafeArea untouched (e.g. phones, handheld tablets).
/// - `>= 0.0`: clamp/set top `padding` and `viewPadding` to this exact height
///   (the window caption bar height when overlapping, or `0.0` when none).
class AndroidWindowModeService with WidgetsBindingObserver {
  AndroidWindowModeService._();

  static final AndroidWindowModeService instance = AndroidWindowModeService._();

  static const MethodChannel _channel = MethodChannel('zeta/window_mode');

  final ValueNotifier<double?> topSafeAreaOverrideDp =
      ValueNotifier<double?>(null);

  bool _initialized = false;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> init() async {
    if (_initialized || !_isAndroid) return;
    _initialized = true;

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onWindowModeChanged') {
        final arg = call.arguments;
        _setTopSafeAreaOverride(arg is num ? arg.toDouble() : null);
      }
    });

    WidgetsBinding.instance.addObserver(this);
    await refresh();
  }

  Future<void> refresh() async {
    if (!_isAndroid) return;
    try {
      final result = await _channel
          .invokeMethod<num?>('getTopSafeAreaOverrideDp')
          .timeout(const Duration(milliseconds: 200));
      _setTopSafeAreaOverride(result?.toDouble());
    } catch (_) {
      // Ignore if running in tests or before the platform channel attaches.
    }
  }

  @override
  void didChangeMetrics() {
    unawaited(refresh());
  }

  static double? resolveTopSafeAreaDp({
    required String mode,
    required int customDp,
    required double? autoOverrideDp,
  }) {
    return switch (mode) {
      'off' => 0.0,
      'custom' => customDp.clamp(0, 80).toDouble(),
      _ => autoOverrideDp,
    };
  }

  void _setTopSafeAreaOverride(double? value) {
    if (topSafeAreaOverrideDp.value != value) {
      topSafeAreaOverrideDp.value = value;
    }
  }
}
