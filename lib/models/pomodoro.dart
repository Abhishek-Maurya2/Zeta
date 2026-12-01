enum PomodoroMode {
  focus,
  shortBreak,
  longBreak;

  String get label {
    switch (this) {
      case PomodoroMode.focus:
        return 'Focus';
      case PomodoroMode.shortBreak:
        return 'Short break';
      case PomodoroMode.longBreak:
        return 'Long break';
    }
  }

  static PomodoroMode fromString(String val) {
    switch (val) {
      case 'short_break':
      case 'shortBreak':
        return PomodoroMode.shortBreak;
      case 'long_break':
      case 'longBreak':
        return PomodoroMode.longBreak;
      case 'focus':
      default:
        return PomodoroMode.focus;
    }
  }

  String toJsonString() {
    switch (this) {
      case PomodoroMode.shortBreak:
        return 'short_break';
      case PomodoroMode.longBreak:
        return 'long_break';
      case PomodoroMode.focus:
        return 'focus';
    }
  }
}

class PomodoroSessionItem {
  final String id;
  final PomodoroMode mode;
  final String label;
  final int durationMinutes;
  final int? sessionNumber;

  const PomodoroSessionItem({
    required this.id,
    required this.mode,
    required this.label,
    required this.durationMinutes,
    this.sessionNumber,
  });
}

enum PomodoroNotificationProgressMode {
  session,
  queue;

  String toJsonString() => name;

  static PomodoroNotificationProgressMode fromString(String? val) {
    switch (val) {
      case 'queue':
        return PomodoroNotificationProgressMode.queue;
      case 'session':
      default:
        return PomodoroNotificationProgressMode.session;
    }
  }
}

class PomodoroSettings {
  final int focusDuration; // in minutes
  final int shortBreakDuration; // in minutes
  final int longBreakDuration; // in minutes
  final int longBreakInterval; // number of focus sessions before long break
  final bool autoStartBreaks;
  final bool autoStartFocus;
  final bool autoStartNext;
  final bool skipBreaks;
  final bool soundNotification;
  final bool toastNotification;
  final bool progressNotificationEnabled;
  final PomodoroNotificationProgressMode notificationProgressMode;
  final int dailyGoalMinutes;
  final bool countUp;

  int get dayBlockGoalMinutes => dailyGoalMinutes;
  int get weekDailyGoalMinutes => dailyGoalMinutes;
  int get monthWeeklyGoalMinutes => dailyGoalMinutes * 7;
  int get yearMonthlyGoalMinutes => dailyGoalMinutes * 31;

  const PomodoroSettings({
    this.focusDuration = 25,
    this.shortBreakDuration = 5,
    this.longBreakDuration = 15,
    this.longBreakInterval = 4,
    this.autoStartBreaks = false,
    this.autoStartFocus = false,
    this.autoStartNext = false,
    this.skipBreaks = false,
    this.soundNotification = true,
    this.toastNotification = true,
    this.progressNotificationEnabled = true,
    this.notificationProgressMode = PomodoroNotificationProgressMode.session,
    this.dailyGoalMinutes = 60,
    this.countUp = false,
  });

  PomodoroSettings copyWith({
    int? focusDuration,
    int? shortBreakDuration,
    int? longBreakDuration,
    int? longBreakInterval,
    bool? autoStartBreaks,
    bool? autoStartFocus,
    bool? autoStartNext,
    bool? skipBreaks,
    bool? soundNotification,
    bool? toastNotification,
    bool? progressNotificationEnabled,
    PomodoroNotificationProgressMode? notificationProgressMode,
    int? dailyGoalMinutes,
    bool? countUp,
  }) {
    return PomodoroSettings(
      focusDuration: focusDuration ?? this.focusDuration,
      shortBreakDuration: shortBreakDuration ?? this.shortBreakDuration,
      longBreakDuration: longBreakDuration ?? this.longBreakDuration,
      longBreakInterval: longBreakInterval ?? this.longBreakInterval,
      autoStartBreaks: autoStartBreaks ?? this.autoStartBreaks,
      autoStartFocus: autoStartFocus ?? this.autoStartFocus,
      autoStartNext: autoStartNext ?? this.autoStartNext,
      skipBreaks: skipBreaks ?? this.skipBreaks,
      soundNotification: soundNotification ?? this.soundNotification,
      toastNotification: toastNotification ?? this.toastNotification,
      progressNotificationEnabled:
          progressNotificationEnabled ?? this.progressNotificationEnabled,
      notificationProgressMode:
          notificationProgressMode ?? this.notificationProgressMode,
      dailyGoalMinutes: dailyGoalMinutes ?? this.dailyGoalMinutes,
      countUp: countUp ?? this.countUp,
    );
  }

  Map<String, dynamic> toJson() => {
    'focusDuration': focusDuration,
    'shortBreakDuration': shortBreakDuration,
    'longBreakDuration': longBreakDuration,
    'longBreakInterval': longBreakInterval,
    'autoStartBreaks': autoStartBreaks,
    'autoStartFocus': autoStartFocus,
    'autoStartNext': autoStartNext,
    'skipBreaks': skipBreaks,
    'soundNotification': soundNotification,
    'toastNotification': toastNotification,
    'progressNotificationEnabled': progressNotificationEnabled,
    'notificationProgressMode': notificationProgressMode.toJsonString(),
    'dailyGoalMinutes': dailyGoalMinutes,
    'countUp': countUp,
  };

  factory PomodoroSettings.fromJson(Map<String, dynamic> json) {
    return PomodoroSettings(
      focusDuration: json['focusDuration'] as int? ?? 25,
      shortBreakDuration: json['shortBreakDuration'] as int? ?? 5,
      longBreakDuration: json['longBreakDuration'] as int? ?? 15,
      longBreakInterval: json['longBreakInterval'] as int? ?? 4,
      autoStartBreaks: json['autoStartBreaks'] as bool? ?? false,
      autoStartFocus: json['autoStartFocus'] as bool? ?? false,
      autoStartNext: json['autoStartNext'] as bool? ?? false,
      skipBreaks: json['skipBreaks'] as bool? ?? false,
      soundNotification: json['soundNotification'] as bool? ?? true,
      toastNotification: json['toastNotification'] as bool? ?? true,
      progressNotificationEnabled:
          json['progressNotificationEnabled'] as bool? ?? true,
      notificationProgressMode: PomodoroNotificationProgressMode.fromString(
        json['notificationProgressMode'] as String?,
      ),
      dailyGoalMinutes:
          json['dailyGoalMinutes'] as int? ??
          json['weekDailyGoalMinutes'] as int? ??
          60,
      countUp: json['countUp'] as bool? ?? false,
    );
  }
}

class PomodoroSessionLog {
  final String id;
  final PomodoroMode mode;
  final int minutes;
  final int completedAt; // Unix timestamp in ms
  final DateTime? lastSyncedAt;

  const PomodoroSessionLog({
    required this.id,
    required this.mode,
    required this.minutes,
    required this.completedAt,
    this.lastSyncedAt,
  });

  PomodoroSessionLog copyWith({
    String? id,
    PomodoroMode? mode,
    int? minutes,
    int? completedAt,
    DateTime? lastSyncedAt,
  }) {
    return PomodoroSessionLog(
      id: id ?? this.id,
      mode: mode ?? this.mode,
      minutes: minutes ?? this.minutes,
      completedAt: completedAt ?? this.completedAt,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'mode': mode.toJsonString(),
    'minutes': minutes,
    'completedAt': completedAt,
    if (lastSyncedAt != null) 'lastSyncedAt': lastSyncedAt!.toIso8601String(),
  };

  factory PomodoroSessionLog.fromJson(Map<String, dynamic> json) {
    return PomodoroSessionLog(
      id: json['id'] as String? ?? '',
      mode: PomodoroMode.fromString(json['mode'] as String? ?? 'focus'),
      minutes: json['minutes'] as int? ?? 0,
      completedAt:
          json['completedAt'] as int? ?? DateTime.now().millisecondsSinceEpoch,
      lastSyncedAt: json['lastSyncedAt'] != null
          ? DateTime.tryParse(json['lastSyncedAt'] as String)
          : null,
    );
  }

  /// Converts the session log to a PostgreSQL row for the Supabase `public.pomodoro_sessions` table.
  Map<String, dynamic> toSupabaseRow({required String userId}) {
    final completedUtc = DateTime.fromMillisecondsSinceEpoch(
      completedAt,
      isUtc: true,
    );
    return {
      'id': id,
      'user_id': userId,
      'mode': mode.toJsonString(),
      'minutes': minutes,
      'completed_at': completedUtc.toIso8601String(),
    };
  }

  /// Constructs a session log from a Supabase PostgreSQL row.
  factory PomodoroSessionLog.fromSupabaseRow(Map<String, dynamic> row) {
    final rawCompleted = row['completed_at'];
    int completedMs = DateTime.now().millisecondsSinceEpoch;
    if (rawCompleted is String) {
      completedMs =
          DateTime.tryParse(rawCompleted)?.millisecondsSinceEpoch ??
          completedMs;
    } else if (rawCompleted is int) {
      completedMs = rawCompleted;
    }
    return PomodoroSessionLog(
      id: row['id'] as String? ?? '',
      mode: PomodoroMode.fromString(row['mode'] as String? ?? 'focus'),
      minutes: (row['minutes'] as num?)?.toInt() ?? 0,
      completedAt: completedMs,
      lastSyncedAt: DateTime.now(),
    );
  }
}

List<PomodoroSessionItem> generateQueue(PomodoroSettings settings) {
  final queue = <PomodoroSessionItem>[];
  final interval = settings.longBreakInterval < 1
      ? 1
      : settings.longBreakInterval;

  for (int i = 1; i <= interval; i++) {
    queue.add(
      PomodoroSessionItem(
        id: 'focus-$i',
        mode: PomodoroMode.focus,
        label: 'Focus',
        durationMinutes: settings.focusDuration,
        sessionNumber: i,
      ),
    );

    if (!settings.skipBreaks) {
      if (i < interval) {
        queue.add(
          PomodoroSessionItem(
            id: 'short-break-$i',
            mode: PomodoroMode.shortBreak,
            label: 'Short break',
            durationMinutes: settings.shortBreakDuration,
          ),
        );
      } else {
        queue.add(
          PomodoroSessionItem(
            id: 'long-break-$i',
            mode: PomodoroMode.longBreak,
            label: 'Long break',
            durationMinutes: settings.longBreakDuration,
          ),
        );
      }
    }
  }

  return queue;
}
