import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/navigation_provider.dart';
import '../providers/pomodoro_provider.dart';

/// Keeps Android's adaptive Material 3 Expressive Pomodoro home-screen widget
/// in sync with [PomodoroProvider] and handles widget button actions.
class AndroidPomodoroWidgetService with WidgetsBindingObserver {
  AndroidPomodoroWidgetService._();

  static final AndroidPomodoroWidgetService instance =
      AndroidPomodoroWidgetService._();
  static const MethodChannel _channel = MethodChannel('zeta/pomodoro_widget');

  BuildContext? _context;
  PomodoroProvider? _pomodoroProvider;
  bool _initialized = false;
  bool _publishing = false;
  bool _publishAgain = false;

  Future<void> initialize(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    _context = context;
    _pomodoroProvider = context.read<PomodoroProvider>();
    if (!_initialized) {
      _initialized = true;
      _pomodoroProvider!.addListener(_onProviderChanged);
      _channel.setMethodCallHandler(_handleNativeCall);
      WidgetsBinding.instance.addObserver(this);
    }

    unawaited(_publishWidgetState());
    try {
      final action = await _channel.invokeMethod<String>(
        'getInitialPomodoroWidgetAction',
      );
      if (action != null && action.isNotEmpty) {
        await _handleWidgetAction(action);
      }
    } on MissingPluginException {
      // Bridge only exists in Android app builds.
    } on PlatformException {
      // Ignore if running on an older native build.
    }
  }

  void dispose() {
    if (!_initialized) return;
    _initialized = false;
    _pomodoroProvider?.removeListener(_onProviderChanged);
    _pomodoroProvider = null;
    _context = null;
    _channel.setMethodCallHandler(null);
    WidgetsBinding.instance.removeObserver(this);
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onPomodoroWidgetAction' && call.arguments != null) {
      await _handleWidgetAction(call.arguments.toString());
    }
  }

  void _onProviderChanged() {
    unawaited(_publishWidgetState());
  }

  @override
  void didChangePlatformBrightness() {
    unawaited(_publishWidgetState());
  }

  Future<void> _handleWidgetAction(String action) async {
    final context = _context;
    final provider = _pomodoroProvider;
    if (context == null || !context.mounted || provider == null) return;

    switch (action) {
      case 'togglePlayPause':
        provider.toggleTimer();
        break;
      case 'reset':
        provider.resetTimer();
        break;
      case 'skipNext':
        provider.skipSession();
        break;
      case 'openPomodoro':
        context.read<NavigationProvider>().setActivePage(PageId.pomodoro);
        break;
    }
  }

  Future<void> _publishWidgetState() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    if (_publishing) {
      _publishAgain = true;
      return;
    }
    _publishing = true;
    try {
      final context = _context;
      final provider = _pomodoroProvider;
      if (context == null || !context.mounted || provider == null) return;

      final scheme = Theme.of(context).colorScheme;
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final targetEndEpochMs = provider.isRunning
          ? nowMs + (provider.timeLeft * 1000)
          : 0;

      await _channel.invokeMethod<void>('updatePomodoroWidget', {
        'isRunning': provider.isRunning,
        'isCountUp': provider.isCountUp,
        'timeLeftSeconds': provider.timeLeft,
        'elapsedSeconds': provider.elapsedSeconds,
        'totalDurationSeconds': provider.totalDuration,
        'targetEndEpochMs': targetEndEpochMs,
        'mode': provider.mode.name,
        'modeLabel': provider.mode.label,
        'sessionTitle': provider.currentSession?.label ?? '',
        'surfaceContainer': scheme.surfaceContainerHigh.toARGB32(),
        'onSurface': scheme.onSurface.toARGB32(),
        'primaryContainer': scheme.primaryContainer.toARGB32(),
        'onPrimaryContainer': scheme.onPrimaryContainer.toARGB32(),
        'secondaryContainer': scheme.secondaryContainer.toARGB32(),
        'onSecondaryContainer': scheme.onSecondaryContainer.toARGB32(),
      });
    } on MissingPluginException {
      // Bridge only exists in Android app builds.
    } on PlatformException {
      // Ignore if running on an older native build.
    } finally {
      _publishing = false;
      if (_publishAgain) {
        _publishAgain = false;
        unawaited(_publishWidgetState());
      }
    }
  }
}
