import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../components/task_edit_pane.dart';
import '../models/task.dart';
import '../pages/tasks/tasks_widget_customize_page.dart';
import '../providers/navigation_provider.dart';
import '../providers/task_provider.dart';
import '../providers/theme_provider.dart';
import '../services/background_sync_worker.dart';
import '../services/preferences_service.dart';
import '../utils/task_date_formatter.dart';

enum WidgetPaletteVariant {
  expressive('Expressive', DynamicSchemeVariant.expressive),
  vibrant('Vibrant', DynamicSchemeVariant.vibrant),
  tonalSpot('Tonal', DynamicSchemeVariant.tonalSpot),
  neutral('Neutral', DynamicSchemeVariant.neutral);

  final String label;
  final DynamicSchemeVariant schemeVariant;
  const WidgetPaletteVariant(this.label, this.schemeVariant);

  static WidgetPaletteVariant fromName(String? name) {
    return WidgetPaletteVariant.values.firstWhere(
      (v) => v.name == name,
      orElse: () => WidgetPaletteVariant.expressive,
    );
  }
}

enum WidgetColorRole {
  surfaceContainerLowest('Lowest'),
  surfaceContainerLow('Low'),
  surfaceContainer('Container'),
  surfaceContainerHigh('High'),
  primaryContainer('Primary'),
  secondaryContainer('Secondary'),
  tertiaryContainer('Tertiary');

  final String label;
  const WidgetColorRole(this.label);

  static WidgetColorRole fromName(String? name, WidgetColorRole fallback) {
    return WidgetColorRole.values.firstWhere(
      (r) => r.name == name,
      orElse: () => fallback,
    );
  }

  (Color bg, Color onBg, Color meta) resolve(ColorScheme scheme) {
    return switch (this) {
      WidgetColorRole.surfaceContainerLowest => (
        scheme.surfaceContainerLowest,
        scheme.onSurface,
        scheme.onSurfaceVariant,
      ),
      WidgetColorRole.surfaceContainerLow => (
        scheme.surfaceContainerLow,
        scheme.onSurface,
        scheme.onSurfaceVariant,
      ),
      WidgetColorRole.surfaceContainer => (
        scheme.surfaceContainer,
        scheme.onSurface,
        scheme.onSurfaceVariant,
      ),
      WidgetColorRole.surfaceContainerHigh => (
        scheme.surfaceContainerHigh,
        scheme.onSurface,
        scheme.onSurfaceVariant,
      ),
      WidgetColorRole.primaryContainer => (
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
        scheme.onPrimaryContainer,
      ),
      WidgetColorRole.secondaryContainer => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
        scheme.onSecondaryContainer,
      ),
      WidgetColorRole.tertiaryContainer => (
        scheme.tertiaryContainer,
        scheme.onTertiaryContainer,
        scheme.onTertiaryContainer,
      ),
    };
  }
}

class TasksWidgetConfig {
  final WidgetPaletteVariant variant;
  final double titleFontSizeSp;
  final WidgetColorRole bgRole;
  final WidgetColorRole cardRole;
  final WidgetColorRole pendingCardRole;
  final WidgetColorRole fabRole;

  const TasksWidgetConfig({
    this.variant = WidgetPaletteVariant.expressive,
    this.titleFontSizeSp = 17.0,
    this.bgRole = WidgetColorRole.surfaceContainerLowest,
    this.cardRole = WidgetColorRole.surfaceContainer,
    this.pendingCardRole = WidgetColorRole.tertiaryContainer,
    this.fabRole = WidgetColorRole.primaryContainer,
  });

  double get metaFontSizeSp => (titleFontSizeSp - 2.0).clamp(11.0, 20.0);

  TasksWidgetConfig copyWith({
    WidgetPaletteVariant? variant,
    double? titleFontSizeSp,
    WidgetColorRole? bgRole,
    WidgetColorRole? cardRole,
    WidgetColorRole? pendingCardRole,
    WidgetColorRole? fabRole,
  }) {
    return TasksWidgetConfig(
      variant: variant ?? this.variant,
      titleFontSizeSp: titleFontSizeSp ?? this.titleFontSizeSp,
      bgRole: bgRole ?? this.bgRole,
      cardRole: cardRole ?? this.cardRole,
      pendingCardRole: pendingCardRole ?? this.pendingCardRole,
      fabRole: fabRole ?? this.fabRole,
    );
  }
}

/// Keeps Android's native home-screen widget in sync with Flutter task data.
class AndroidTasksWidgetService with WidgetsBindingObserver {
  AndroidTasksWidgetService._();

  static final AndroidTasksWidgetService instance =
      AndroidTasksWidgetService._();
  static const MethodChannel _channel = MethodChannel('zeta/tasks_widget');

  BuildContext? _context;
  TaskProvider? _taskProvider;
  ThemeProvider? _themeProvider;
  bool _initialized = false;
  bool _publishing = false;
  bool _publishAgain = false;

  Future<void> initialize(BuildContext context) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    _context = context;
    _taskProvider = context.read<TaskProvider>();
    ThemeProvider? themeProvider;
    try {
      themeProvider = context.read<ThemeProvider>();
    } on ProviderNotFoundException {
      themeProvider = null;
    }
    if (!_initialized) {
      _initialized = true;
      _taskProvider!.addListener(_onProviderChanged);
      _themeProvider = themeProvider;
      _themeProvider?.addListener(_onThemeChanged);
      _channel.setMethodCallHandler(_handleNativeCall);
      WidgetsBinding.instance.addObserver(this);
    } else if (!identical(_themeProvider, themeProvider)) {
      _themeProvider?.removeListener(_onThemeChanged);
      _themeProvider = themeProvider;
      _themeProvider?.addListener(_onThemeChanged);
    }

    await _drainPendingWidgetToggles();
    await _drainPendingSubtaskToggles();
    unawaited(_publishWidgetState());
    try {
      final action = await _channel.invokeMapMethod<String, dynamic>(
        'getInitialWidgetAction',
      );
      if (action != null) await _handleWidgetAction(action);
    } on MissingPluginException {
      // The bridge only exists in the Android app build.
    } on PlatformException {
      // Keep the app usable if an older installed build lacks the bridge.
    }
  }

  Future<Set<String>> _drainPendingWidgetToggles() async {
    final taskProvider = _taskProvider;
    if (taskProvider == null) return const {};
    await taskProvider.loadFuture;

    String rawToggles;
    try {
      rawToggles =
          await _channel.invokeMethod<String>('getPendingTaskToggles') ??
          '[]';
    } on MissingPluginException {
      return const {};
    } on PlatformException {
      return const {};
    }

    final toggles = decodePendingTaskToggles(rawToggles);
    if (toggles.isEmpty) return const {};

    final drainedIds = <String>{};
    var maxTimestampMs = 0;
    for (final toggle in toggles) {
      if (toggle.updatedAtMs > maxTimestampMs) {
        maxTimestampMs = toggle.updatedAtMs;
      }
      drainedIds.add(toggle.taskId);
      Task? current;
      for (final candidate in taskProvider.allTasks) {
        if (candidate.id == toggle.taskId) {
          current = candidate;
          break;
        }
      }
      if (current != null && current.completed != toggle.completed) {
        taskProvider.toggleTask(toggle.taskId);
      }
    }

    if (maxTimestampMs > 0) {
      try {
        await _channel.invokeMethod<void>(
          'clearPendingTaskToggles',
          maxTimestampMs,
        );
      } on MissingPluginException {
        // Ignore in tests or older native builds.
      } on PlatformException {
        // Ignore platform errors.
      }
    }
    return drainedIds;
  }

  Future<Set<String>> _drainPendingSubtaskToggles() async {
    final taskProvider = _taskProvider;
    if (taskProvider == null) return const {};
    await taskProvider.loadFuture;

    String rawToggles;
    try {
      rawToggles =
          await _channel.invokeMethod<String>('getPendingSubtaskToggles') ??
          '[]';
    } on MissingPluginException {
      return const {};
    } on PlatformException {
      return const {};
    }

    final toggles = decodePendingSubtaskToggles(rawToggles);
    if (toggles.isEmpty) return const {};

    final drainedKeys = <String>{};
    var maxTimestampMs = 0;
    for (final toggle in toggles) {
      if (toggle.updatedAtMs > maxTimestampMs) {
        maxTimestampMs = toggle.updatedAtMs;
      }
      drainedKeys.add('${toggle.taskId}::${toggle.subtaskId}');
      Task? currentTask;
      for (final candidate in taskProvider.allTasks) {
        if (candidate.id == toggle.taskId) {
          currentTask = candidate;
          break;
        }
      }
      if (currentTask == null) continue;
      Subtask? currentSubtask;
      for (final candidate in currentTask.subtasks) {
        if (candidate.id == toggle.subtaskId) {
          currentSubtask = candidate;
          break;
        }
      }
      if (currentSubtask != null &&
          currentSubtask.completed != toggle.completed) {
        taskProvider.toggleSubtask(toggle.taskId, toggle.subtaskId);
      }
    }

    if (maxTimestampMs > 0) {
      try {
        await _channel.invokeMethod<void>(
          'clearPendingSubtaskToggles',
          maxTimestampMs,
        );
      } on MissingPluginException {
        // Ignore in tests or older native builds.
      } on PlatformException {
        // Ignore platform errors.
      }
    }
    return drainedKeys;
  }

  Future<void> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onWidgetAction' && call.arguments is Map) {
      await _handleWidgetAction(
        Map<String, dynamic>.from(call.arguments as Map),
      );
    }
  }

  Timer? _debounceTimer;

  void _onProviderChanged() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 1500), () {
      unawaited(_publishWidgetState());
    });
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
        await _taskProvider?.reloadFromLocalDatabase();
        await _drainPendingWidgetToggles();
        await _drainPendingSubtaskToggles();
        await _publishWidgetState();
      }());
    }
  }

  Future<void> _handleWidgetAction(Map<String, dynamic> action) async {
    final context = _context;
    final taskProvider = _taskProvider;
    if (context == null || !context.mounted || taskProvider == null) return;

    await taskProvider.loadFuture;
    if (!context.mounted) return;

    final actionName = action['action']?.toString();
    final taskId = action['taskId']?.toString();
    if (actionName == 'configure') {
      final appWidgetId = int.tryParse(action['appWidgetId']?.toString() ?? '');
      await WidgetsBinding.instance.endOfFrame;
      if (!context.mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => TasksWidgetCustomizePage(appWidgetId: appWidgetId),
        ),
      );
      return;
    }
    if (actionName == 'toggle' && taskId != null && taskId.isNotEmpty) {
      final drainedIds = await _drainPendingWidgetToggles();
      if (!drainedIds.contains(taskId)) {
        taskProvider.toggleTask(taskId);
      }
      _debounceTimer?.cancel();
      _debounceTimer = Timer(const Duration(milliseconds: 450), () {
        unawaited(_publishWidgetState());
      });
      return;
    }
    if (actionName == 'toggleSubtask' && taskId != null && taskId.isNotEmpty) {
      final subtaskId = action['subtaskId']?.toString();
      if (subtaskId == null || subtaskId.isEmpty) return;
      final drainedKeys = await _drainPendingSubtaskToggles();
      if (!drainedKeys.contains('$taskId::$subtaskId')) {
        taskProvider.toggleSubtask(taskId, subtaskId);
      }
      _debounceTimer?.cancel();
      _debounceTimer = Timer(const Duration(milliseconds: 450), () {
        unawaited(_publishWidgetState());
      });
      return;
    }

    Task? task;
    if (actionName == 'edit' && taskId != null && taskId.isNotEmpty) {
      for (final candidate in taskProvider.allTasks) {
        if (candidate.id == taskId) {
          task = candidate;
          break;
        }
      }
      if (task == null) return;
    } else if (actionName != 'create') {
      return;
    }

    context.read<NavigationProvider>().setActivePage(PageId.tasks);
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted) return;
    await TaskEditPane.show(context, task: task);
  }

  static const String _prefVariant = 'tasks_widget_variant';
  static const String _prefFontSize = 'tasks_widget_font_size';
  static const String _prefBgRole = 'tasks_widget_bg_role';
  static const String _prefCardRole = 'tasks_widget_card_role';
  static const String _prefPendingCardRole = 'tasks_widget_pending_card_role';
  static const String _prefFabRole = 'tasks_widget_fab_role';

  TasksWidgetConfig getConfig() {
    final prefs = PreferencesService.instance.prefs;
    return TasksWidgetConfig(
      variant: WidgetPaletteVariant.fromName(prefs.getString(_prefVariant)),
      titleFontSizeSp: (prefs.getDouble(_prefFontSize) ?? 17.0).clamp(13.0, 22.0),
      bgRole: WidgetColorRole.fromName(
        prefs.getString(_prefBgRole),
        WidgetColorRole.surfaceContainerLowest,
      ),
      cardRole: WidgetColorRole.fromName(
        prefs.getString(_prefCardRole),
        WidgetColorRole.surfaceContainer,
      ),
      pendingCardRole: WidgetColorRole.fromName(
        prefs.getString(_prefPendingCardRole),
        WidgetColorRole.tertiaryContainer,
      ),
      fabRole: WidgetColorRole.fromName(
        prefs.getString(_prefFabRole),
        WidgetColorRole.primaryContainer,
      ),
    );
  }

  Future<void> saveConfig(TasksWidgetConfig config) async {
    final prefs = PreferencesService.instance.prefs;
    await prefs.setString(_prefVariant, config.variant.name);
    await prefs.setDouble(_prefFontSize, config.titleFontSizeSp);
    await prefs.setString(_prefBgRole, config.bgRole.name);
    await prefs.setString(_prefCardRole, config.cardRole.name);
    await prefs.setString(_prefPendingCardRole, config.pendingCardRole.name);
    await prefs.setString(_prefFabRole, config.fabRole.name);
    await _publishWidgetState();
  }

  static ColorScheme buildWidgetColorSchemeFromAccent({
    required WidgetPaletteVariant variant,
    required Brightness brightness,
    required int? deviceAccentColor,
  }) {
    final seedColor = deviceAccentColor != null
        ? Color(deviceAccentColor)
        : const Color(0xFF6750A4);
    return ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
      dynamicSchemeVariant: variant.schemeVariant,
    );
  }

  static Map<String, Object> buildTasksWidgetPalettePayload({
    required TasksWidgetConfig config,
    required ThemeMode themeMode,
    required int? deviceAccentColor,
    String? tasksJson,
    Brightness? platformBrightnessOverride,
  }) {
    final systemBrightness = platformBrightnessOverride ??
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final activeBrightness = switch (themeMode) {
      ThemeMode.dark => Brightness.dark,
      ThemeMode.light => Brightness.light,
      ThemeMode.system => systemBrightness,
    };
    final lightScheme = buildWidgetColorSchemeFromAccent(
      variant: config.variant,
      brightness: Brightness.light,
      deviceAccentColor: deviceAccentColor,
    );
    final darkScheme = buildWidgetColorSchemeFromAccent(
      variant: config.variant,
      brightness: Brightness.dark,
      deviceAccentColor: deviceAccentColor,
    );
    final lightPalette = _palettePayload(lightScheme, config);
    final darkPalette = _palettePayload(darkScheme, config);
    final activePalette =
        activeBrightness == Brightness.dark ? darkPalette : lightPalette;

    return <String, Object>{
      'tasks': ?tasksJson,
      'themeMode': themeMode.name,
      'light': lightPalette,
      'dark': darkPalette,
      ...activePalette,
      'titleFontSizeSp': config.titleFontSizeSp,
      'metaFontSizeSp': config.metaFontSizeSp,
    };
  }

  Future<ColorScheme> buildWidgetColorScheme({
    required WidgetPaletteVariant variant,
    required Brightness brightness,
    int? deviceAccentColorOverride,
  }) async {
    final systemAccentValue =
        deviceAccentColorOverride ?? await _readDeviceAccentColor();
    return buildWidgetColorSchemeFromAccent(
      variant: variant,
      brightness: brightness,
      deviceAccentColor: systemAccentValue,
    );
  }

  Future<void> finishConfigureWidget({
    int? appWidgetId,
    bool confirmed = true,
  }) async {
    try {
      await _channel.invokeMethod<void>('finishConfigureWidget', {
        'appWidgetId': ?appWidgetId,
        'confirmed': confirmed,
      });
    } on MissingPluginException {
      // Ignore outside Android.
    } on PlatformException {
      // Ignore if host activity does not support finishConfigureWidget.
    }
  }

  /// Public method to force an immediate widget update (e.g. when theme changes).
  Future<void> refresh() => _publishWidgetState();

  Future<void> _publishWidgetState() async {
    if (!_initialized) return;
    if (_publishing) {
      _publishAgain = true;
      return;
    }

    _publishing = true;
    try {
      final context = _context;
      final taskProvider = _taskProvider;
      if (context == null || !context.mounted || taskProvider == null) return;
      await taskProvider.loadFuture;
      if (!context.mounted) return;

      final taskRows = buildTaskRowsPayload(taskProvider.allTasks);

      final config = getConfig();
      final themeMode = _themeProvider?.themeMode ?? ThemeMode.system;
      final deviceAccentColor = await _readDeviceAccentColor();
      if (!context.mounted) return;

      final payload = buildTasksWidgetPalettePayload(
        config: config,
        themeMode: themeMode,
        deviceAccentColor: deviceAccentColor,
        tasksJson: jsonEncode(taskRows),
      );
      await _channel.invokeMethod<void>('updateWidget', payload);
    } on MissingPluginException {
      // The bridge only exists in the Android app build.
    } on PlatformException {
      // A widget update failure should not interrupt the app.
    } finally {
      _publishing = false;
      if (_publishAgain) {
        _publishAgain = false;
        unawaited(_publishWidgetState());
      }
    }
  }

  static Map<String, int> _palettePayload(
    ColorScheme scheme,
    TasksWidgetConfig config,
  ) {
    final (bgColor, _, _) = config.bgRole.resolve(scheme);
    final (cardColor, cardOnColor, cardMetaColor) =
        config.cardRole.resolve(scheme);
    final (pendingCardColor, pendingCardOnColor, pendingCardMetaColor) =
        config.pendingCardRole.resolve(scheme);
    final (fabColor, fabOnColor, _) = config.fabRole.resolve(scheme);

    return {
      'secondaryContainer': scheme.secondaryContainer.toARGB32(),
      'onSecondaryContainer': scheme.onSecondaryContainer.toARGB32(),
      'tertiaryContainer': scheme.tertiaryContainer.toARGB32(),
      'onTertiaryContainer': scheme.onTertiaryContainer.toARGB32(),
      'surfaceContainer': scheme.surfaceContainer.toARGB32(),
      'rowCardColor': scheme.surfaceContainerLowest.toARGB32(),
      'primary': scheme.primary.toARGB32(),
      'onPrimary': scheme.onPrimary.toARGB32(),
      'primaryContainer': scheme.primaryContainer.toARGB32(),
      'onPrimaryContainer': scheme.onPrimaryContainer.toARGB32(),
      'onSurface': scheme.onSurface.toARGB32(),
      'onSurfaceVariant': scheme.onSurfaceVariant.toARGB32(),
      'bgColor': bgColor.toARGB32(),
      'cardColor': cardColor.toARGB32(),
      'cardOnColor': cardOnColor.toARGB32(),
      'cardMetaColor': cardMetaColor.toARGB32(),
      'pendingCardColor': pendingCardColor.toARGB32(),
      'pendingCardOnColor': pendingCardOnColor.toARGB32(),
      'pendingCardMetaColor': pendingCardMetaColor.toARGB32(),
      'fabColor': fabColor.toARGB32(),
      'fabOnColor': fabOnColor.toARGB32(),
    };
  }

  Future<int?> _readDeviceAccentColor() async {
    try {
      return await _channel.invokeMethod<int>('getDeviceAccentColor');
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static List<Map<String, dynamic>> buildTaskRowsPayload(
    Iterable<Task> allTasks,
  ) {
    final tasks = allTasks.where((task) => !task.completed).toList()
      ..sort(_compareTasksForWidget);
    return tasks.map((task) {
      final completedSubtasks = task.subtasks.where((s) => s.completed).length;
      final subtasksLabel = task.subtasks.isEmpty
          ? ''
          : '$completedSubtasks/${task.subtasks.length}';
      return {
        'id': task.id,
        'title': task.title,
        'due': _formatDue(task),
        'isDue': _isDueNowOrOverdue(task),
        'subtasks': subtasksLabel,
        'subtaskItems': task.subtasks
            .map(
              (s) => {
                'id': s.id,
                'title': s.title,
                'completed': s.completed,
              },
            )
            .toList(),
        'completed': task.completed,
      };
    }).toList();
  }

  static bool _isDueNowOrOverdue(Task task) {
    final dueDate = task.dueDate?.trim();
    if (dueDate == null || dueDate.isEmpty) return false;
    final parsed = TaskDateFormatter.parse(dueDate);
    if (parsed == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dueDay = DateTime(parsed.year, parsed.month, parsed.day);
    return !dueDay.isAfter(today);
  }

  static String _formatDue(Task task) {
    final hasDueDate = task.dueDate?.trim().isNotEmpty == true;
    final dueTime = task.dueTime?.trim();
    final hasDueTime = dueTime?.isNotEmpty == true;
    if (!hasDueDate) {
      // No date — show time alone if present.
      return hasDueTime ? TaskDateFormatter.formatTaskTime(dueTime!) : '';
    }
    final isDueToday = TaskDateFormatter.isToday(task.dueDate);
    if (isDueToday) {
      // Due today: show time if present, else 'Today'.
      return hasDueTime ? TaskDateFormatter.formatTaskTime(dueTime!) : 'Today';
    }
    // Not today: show date label (Yesterday / Tomorrow / 13, Sep).
    return TaskDateFormatter.formatString(task.dueDate!);
  }

  static int _compareTasksForWidget(Task a, Task b) {
    final aDue = a.dueDate == null ? null : TaskDateFormatter.parse(a.dueDate!);
    final bDue = b.dueDate == null ? null : TaskDateFormatter.parse(b.dueDate!);
    if (aDue != null && bDue != null) {
      final byDue = aDue.compareTo(bDue);
      if (byDue != 0) return byDue;
    } else if (aDue != null) {
      return -1;
    } else if (bDue != null) {
      return 1;
    }
    return b.createdAt.compareTo(a.createdAt);
  }

  void dispose() {
    _debounceTimer?.cancel();
    if (_initialized) {
      _taskProvider?.removeListener(_onProviderChanged);
      _themeProvider?.removeListener(_onThemeChanged);
      WidgetsBinding.instance.removeObserver(this);
      _channel.setMethodCallHandler(null);
    }
    _initialized = false;
    _context = null;
    _taskProvider = null;
    _themeProvider = null;
  }
}
