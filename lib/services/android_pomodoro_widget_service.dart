import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/navigation_provider.dart';
import '../providers/pomodoro_provider.dart';
import '../providers/theme_provider.dart';
import '../theme/app_theme.dart';
import 'android_tasks_widget_service.dart';
import 'preferences_service.dart';

/// Keeps Android's adaptive Material 3 Expressive Pomodoro home-screen widget
/// in sync with [PomodoroProvider] and handles widget button actions.
class AndroidPomodoroWidgetService with WidgetsBindingObserver {
  AndroidPomodoroWidgetService._();

  static final AndroidPomodoroWidgetService instance =
      AndroidPomodoroWidgetService._();
  static const MethodChannel _channel = MethodChannel('zeta/pomodoro_widget');

  BuildContext? _context;
  PomodoroProvider? _pomodoroProvider;
  ThemeProvider? _themeProvider;
  bool _initialized = false;
  bool _publishing = false;
  bool _publishAgain = false;

  Future<void> initialize(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    _context = context;
    _pomodoroProvider = context.read<PomodoroProvider>();
    _pomodoroProvider!.onOpenPomodoroRequested = () {
      final ctx = _context;
      if (ctx != null && ctx.mounted) {
        ctx.read<NavigationProvider>().setActivePage(PageId.pomodoro);
      }
    };
    ThemeProvider? themeProvider;
    try {
      themeProvider = context.read<ThemeProvider>();
    } on ProviderNotFoundException {
      themeProvider = null;
    }
    if (!_initialized) {
      _initialized = true;
      _pomodoroProvider!.addListener(_onProviderChanged);
      _themeProvider = themeProvider;
      _themeProvider?.addListener(_onThemeChanged);
      _channel.setMethodCallHandler(_handleNativeCall);
      WidgetsBinding.instance.addObserver(this);
    } else if (!identical(_themeProvider, themeProvider)) {
      _themeProvider?.removeListener(_onThemeChanged);
      _themeProvider = themeProvider;
      _themeProvider?.addListener(_onThemeChanged);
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
    _pomodoroProvider?.onOpenPomodoroRequested = null;
    _themeProvider?.removeListener(_onThemeChanged);
    _pomodoroProvider = null;
    _themeProvider = null;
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

  void _onThemeChanged() {
    unawaited(_publishWidgetState());
  }

  @override
  void didChangePlatformBrightness() {
    unawaited(_publishWidgetState());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(() async {
        await _pomodoroProvider?.reloadSessionsFromLocalDatabase();
        await _publishWidgetState();
      }());
    }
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

      final themeProvider = _themeProvider;
      final themeMode = themeProvider?.themeMode ?? ThemeMode.system;
      final (lightScheme, darkScheme) = await _resolveColorSchemes(themeProvider);
      if (!context.mounted) return;

      final palettePayload = _buildPaletteMap(
        lightScheme: lightScheme,
        darkScheme: darkScheme,
        themeMode: themeMode,
      );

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
        ...palettePayload,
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

  static Map<String, Object> buildPomodoroWidgetPalettePayloadFromPrefs({
    required int? deviceAccentColor,
  }) {
    final prefs = PreferencesService.instance.prefs;
    final themeModeName = prefs.getString('zeta_theme_mode');
    final themeMode = ThemeMode.values.firstWhere(
      (m) => m.name == themeModeName,
      orElse: () => ThemeMode.system,
    );
    final useSystemColor = prefs.getBool('zeta_use_system_color') ?? false;
    final seedRaw = prefs.getString('zeta_seed_color');
    final seedInt = seedRaw != null ? int.tryParse(seedRaw) : null;
    final seedColor = seedInt != null ? Color(seedInt) : const Color(0xFF6750A4);
    final variantName = prefs.getString('zeta_scheme_variant');
    final variant = M3EColorVariant.values.firstWhere(
      (v) => v.name == variantName,
      orElse: () => M3EColorVariant.expressive,
    );
    final cornerStyle = prefs.getString('zeta_corner_style') ?? 'expressive';
    final highContrast = prefs.getBool('zeta_high_contrast') ?? false;

    final (lightScheme, darkScheme) = _resolveColorSchemesSync(
      useSystemColor: useSystemColor,
      seedColor: seedColor,
      variant: variant,
      cornerStyle: cornerStyle,
      highContrast: highContrast,
      deviceAccentColor: deviceAccentColor,
    );
    return _buildPaletteMap(
      lightScheme: lightScheme,
      darkScheme: darkScheme,
      themeMode: themeMode,
    );
  }

  static (ColorScheme light, ColorScheme dark) _resolveColorSchemesSync({
    required bool useSystemColor,
    required Color seedColor,
    required M3EColorVariant variant,
    required String cornerStyle,
    required bool highContrast,
    required int? deviceAccentColor,
  }) {
    if (useSystemColor) {
      final widgetVariant = switch (variant) {
        M3EColorVariant.vibrant => WidgetPaletteVariant.vibrant,
        M3EColorVariant.tonalSpot => WidgetPaletteVariant.tonalSpot,
        M3EColorVariant.neutral => WidgetPaletteVariant.neutral,
        _ => WidgetPaletteVariant.expressive,
      };
      return (
        AndroidTasksWidgetService.buildWidgetColorSchemeFromAccent(
          variant: widgetVariant,
          brightness: Brightness.light,
          deviceAccentColor: deviceAccentColor,
        ),
        AndroidTasksWidgetService.buildWidgetColorSchemeFromAccent(
          variant: widgetVariant,
          brightness: Brightness.dark,
          deviceAccentColor: deviceAccentColor,
        ),
      );
    }

    return (
      AppTheme.light(seedColor, variant, cornerStyle, highContrast).colorScheme,
      AppTheme.dark(seedColor, variant, cornerStyle, highContrast).colorScheme,
    );
  }

  @visibleForTesting
  static Map<String, Object> buildPomodoroWidgetPalettePayload({
    required ColorScheme lightScheme,
    required ColorScheme darkScheme,
    required ThemeMode themeMode,
    Brightness? platformBrightnessOverride,
  }) => _buildPaletteMap(
    lightScheme: lightScheme,
    darkScheme: darkScheme,
    themeMode: themeMode,
    platformBrightnessOverride: platformBrightnessOverride,
  );

  static Map<String, Object> _buildPaletteMap({
    required ColorScheme lightScheme,
    required ColorScheme darkScheme,
    required ThemeMode themeMode,
    Brightness? platformBrightnessOverride,
  }) {
    final systemBrightness = platformBrightnessOverride ??
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final activeBrightness = switch (themeMode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system => systemBrightness,
    };
    final lightPalette = _palettePayload(lightScheme);
    final darkPalette = _palettePayload(darkScheme);
    final activePalette =
        activeBrightness == Brightness.dark ? darkPalette : lightPalette;

    return <String, Object>{
      'themeMode': themeMode.name,
      'light': lightPalette,
      'dark': darkPalette,
      ...activePalette,
    };
  }

  Future<(ColorScheme light, ColorScheme dark)> _resolveColorSchemes(
    ThemeProvider? themeProvider,
  ) async {
    if (themeProvider == null || themeProvider.useSystemColor) {
      final variant = switch (themeProvider?.variant) {
        M3EColorVariant.vibrant => WidgetPaletteVariant.vibrant,
        M3EColorVariant.tonalSpot => WidgetPaletteVariant.tonalSpot,
        M3EColorVariant.neutral => WidgetPaletteVariant.neutral,
        _ => WidgetPaletteVariant.expressive,
      };
      final light = await AndroidTasksWidgetService.instance
          .buildWidgetColorScheme(
            variant: variant,
            brightness: Brightness.light,
          );
      final dark = await AndroidTasksWidgetService.instance
          .buildWidgetColorScheme(
            variant: variant,
            brightness: Brightness.dark,
          );
      return (light, dark);
    }

    final light = AppTheme.light(
      themeProvider.seedColor,
      themeProvider.variant,
      themeProvider.cornerStyle,
      themeProvider.highContrast,
    ).colorScheme;
    final dark = AppTheme.dark(
      themeProvider.seedColor,
      themeProvider.variant,
      themeProvider.cornerStyle,
      themeProvider.highContrast,
    ).colorScheme;
    return (light, dark);
  }

  static Map<String, int> _palettePayload(ColorScheme scheme) => {
    'surfaceContainer': scheme.surfaceContainerHigh.toARGB32(),
    'onSurface': scheme.onSurface.toARGB32(),
    'primaryContainer': scheme.primaryContainer.toARGB32(),
    'onPrimaryContainer': scheme.onPrimaryContainer.toARGB32(),
    'secondaryContainer': scheme.secondaryContainer.toARGB32(),
    'onSecondaryContainer': scheme.onSecondaryContainer.toARGB32(),
  };
}
