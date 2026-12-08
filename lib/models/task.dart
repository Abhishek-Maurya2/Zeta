import '../utils/task_date_formatter.dart';
import 'attachment.dart';

class Subtask {
  final String id;
  String title;
  bool completed;

  Subtask({required this.id, required this.title, this.completed = false});

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'completed': completed,
  };

  factory Subtask.fromJson(Map<String, dynamic> json) => Subtask(
    id: json['id'] as String? ?? '',
    title: json['title'] as String? ?? '',
    completed: json['completed'] as bool? ?? false,
  );

  Subtask copyWith({String? id, String? title, bool? completed}) {
    return Subtask(
      id: id ?? this.id,
      title: title ?? this.title,
      completed: completed ?? this.completed,
    );
  }
}

class Task {
  final String id;
  String? userId;
  String title;
  String? description;
  bool completed;
  String? dueDate;
  bool hasTime;
  String? dueTime;
  String? categoryId;
  List<Subtask> subtasks;
  List<AttachmentItem> attachments;
  DateTime createdAt;
  DateTime updatedAt;
  DateTime? completedAt;
  DateTime? deletedAt;
  DateTime? lastSyncedAt;

  DateTime? _cachedParsedDueDate;
  String? _lastParsedDueDateString;

  DateTime? get parsedDueDate {
    if (dueDate == null || dueDate!.isEmpty) {
      _cachedParsedDueDate = null;
      _lastParsedDueDateString = null;
      return null;
    }
    if (_lastParsedDueDateString == dueDate) {
      return _cachedParsedDueDate;
    }
    _lastParsedDueDateString = dueDate;
    _cachedParsedDueDate = TaskDateFormatter.parse(dueDate!);
    return _cachedParsedDueDate;
  }

  DateTime? get effectiveDueDateTime {
    final date = parsedDueDate;
    if (date == null) return null;

    final time = dueTime?.trim();
    if (time != null && time.isNotEmpty) {
      final match = _dueTimePattern.firstMatch(time);
      if (match != null) {
        var hour = int.parse(match.group(1)!);
        final minute = int.parse(match.group(2)!);
        final second = int.tryParse(match.group(3) ?? '0')!;
        final period = match.group(4)?.toUpperCase();
        final validHour = period == null ? hour <= 23 : hour >= 1 && hour <= 12;

        if (validHour && minute <= 59 && second <= 59) {
          if (period == 'PM' && hour < 12) hour += 12;
          if (period == 'AM' && hour == 12) hour = 0;
          return DateTime(
            date.year,
            date.month,
            date.day,
            hour,
            minute,
            second,
          );
        }
      }
    }

    final dateHasTime =
        date.hour != 0 ||
        date.minute != 0 ||
        date.second != 0 ||
        date.millisecond != 0 ||
        date.microsecond != 0;
    if (dateHasTime) return date;

    return DateTime(date.year, date.month, date.day, 23, 59);
  }

  Task({
    required this.id,
    this.userId,
    required this.title,
    String? description,
    this.completed = false,
    this.dueDate,
    this.hasTime = false,
    this.dueTime,
    this.categoryId,
    List<Subtask>? subtasks,
    List<AttachmentItem>? attachments,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.completedAt,
    this.deletedAt,
    this.lastSyncedAt,
  }) : description = sanitizeDescription(description),
       subtasks = subtasks ?? [],
       attachments = attachments ?? [],
       createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? (createdAt ?? DateTime.now());

  static final RegExp _subtasksDescriptionRegex = RegExp(
    r'(?:\r?\n)*Subtasks:\s*(?:\r?\n\s*\[[ x✓]?\].*)+',
    caseSensitive: false,
  );
  static final RegExp _scheduledTimeDescriptionRegex = RegExp(
    r'(?:\r?\n)*⏰\s*Scheduled Time:\s*[^\r\n]+',
    caseSensitive: false,
  );
  static final RegExp _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _nonHexRegex = RegExp(r'[^0-9a-fA-F]');
  static final RegExp _dueTimePattern = RegExp(
    r'^(\d{1,2}):(\d{2})(?::(\d{2}))?\s*(AM|PM)?$',
    caseSensitive: false,
  );

  /// Sanitizes descriptions to strip any legacy artificial checklists or scheduled time annotations.
  static String? sanitizeDescription(String? desc) {
    if (desc == null) return null;
    var cleaned = desc;
    cleaned = cleaned.replaceAll(_subtasksDescriptionRegex, '');
    cleaned = cleaned.replaceAll(_scheduledTimeDescriptionRegex, '');
    cleaned = cleaned.trim();
    return cleaned.isNotEmpty ? cleaned : null;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'title': title,
    'description': description,
    'completed': completed,
    'dueDate': dueDate,
    'hasTime': hasTime,
    'dueTime': dueTime,
    'categoryId': categoryId,
    'subtasks': subtasks.map((s) => s.toJson()).toList(),
    'attachments': attachments.map((a) => a.toJson()).toList(),
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
    'deletedAt': deletedAt?.toIso8601String(),
    'lastSyncedAt': lastSyncedAt?.toIso8601String(),
  };

  factory Task.fromJson(Map<String, dynamic> json) => Task(
    id: json['id'] as String? ?? '',
    userId: json['userId'] as String?,
    title: json['title'] as String? ?? '',
    description: json['description'] as String?,
    completed: json['completed'] as bool? ?? false,
    dueDate: json['dueDate'] as String?,
    hasTime: json['hasTime'] as bool? ?? false,
    dueTime: json['dueTime'] as String?,
    categoryId: json['categoryId'] as String?,
    subtasks: (json['subtasks'] as List<dynamic>?)
        ?.map((s) => Subtask.fromJson(s as Map<String, dynamic>))
        .toList(),
    attachments: (json['attachments'] as List<dynamic>?)
        ?.map((a) => AttachmentItem.fromJson(a as Map<String, dynamic>))
        .toList(),
    createdAt: json['createdAt'] != null
        ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
        : DateTime.now(),
    updatedAt: json['updatedAt'] != null
        ? DateTime.tryParse(json['updatedAt'] as String) ?? DateTime.now()
        : (json['createdAt'] != null
              ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
              : DateTime.now()),
    completedAt: json['completedAt'] != null
        ? DateTime.tryParse(json['completedAt'] as String)
        : null,
    deletedAt: json['deletedAt'] != null
        ? DateTime.tryParse(json['deletedAt'] as String)
        : null,
    lastSyncedAt: json['lastSyncedAt'] != null
        ? DateTime.tryParse(json['lastSyncedAt'] as String)
        : null,
  );

  /// Converts the task to a PostgreSQL row for the Supabase `public.tasks` table.
  Map<String, dynamic> toSupabaseRow({
    required String userId,
    bool includeCategoryId = true,
  }) {
    DateTime? parsedDueDate;
    final effectiveHasTime =
        hasTime || (dueTime != null && dueTime!.trim().isNotEmpty);

    if (dueDate != null && dueDate!.trim().isNotEmpty) {
      final baseDate = TaskDateFormatter.parse(dueDate!);
      if (baseDate != null) {
        final localBase = baseDate.isUtc ? baseDate.toLocal() : baseDate;
        if (effectiveHasTime && dueTime != null && dueTime!.trim().isNotEmpty) {
          final timeStr = dueTime!.trim();
          final match = RegExp(
            r'^\s*(\d{1,2}):(\d{2})(?::\d{2})?\s*(AM|PM)?\s*$',
            caseSensitive: false,
          ).firstMatch(timeStr);
          if (match != null) {
            int h = int.parse(match.group(1)!);
            final m = int.parse(match.group(2)!);
            final period = match.group(3)?.toUpperCase();
            if (period == 'PM' && h < 12) h += 12;
            if (period == 'AM' && h == 12) h = 0;
            parsedDueDate = DateTime(
              localBase.year,
              localBase.month,
              localBase.day,
              h,
              m,
            );
          } else {
            parsedDueDate = localBase;
          }
        } else {
          // Store pure date at noon UTC so timezone conversions anywhere in the world keep the exact same day
          parsedDueDate = DateTime.utc(
            localBase.year,
            localBase.month,
            localBase.day,
            12,
            0,
            0,
          );
        }
      }
    }

    // Ensure id is a valid UUID for PostgreSQL uuid column
    final supabaseId = supabaseIdFor(id);
    final resolvedCategoryId =
        categoryId != null && categoryId!.trim().isNotEmpty
        ? supabaseIdFor(categoryId!)
        : null;
    return {
      'id': supabaseId,
      'user_id': userId,
      'title': title,
      'description': description ?? '',
      'completed': completed,
      'completed_at': completedAt?.toUtc().toIso8601String(),
      'due_date': parsedDueDate?.toUtc().toIso8601String(),
      'has_time': effectiveHasTime,
      if (includeCategoryId) 'category_id': resolvedCategoryId,
      'subtasks': subtasks.map((s) => s.toJson()).toList(),
      'attachments': attachments.map((a) => a.toJson()).toList(),
      'deleted_at': deletedAt?.toUtc().toIso8601String(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      'last_synced_at': DateTime.now().toUtc().toIso8601String(),
    };
  }

  static String supabaseIdFor(String id) {
    var supabaseId = id;
    if (!_uuidRegex.hasMatch(supabaseId)) {
      // Deterministically create UUID from legacy ID
      final padded = id
          .replaceAll(_nonHexRegex, '')
          .padRight(32, '0')
          .substring(0, 32);
      supabaseId =
          '${padded.substring(0, 8)}-${padded.substring(8, 12)}-4${padded.substring(13, 16)}-8${padded.substring(17, 20)}-${padded.substring(20, 32)}';
    }

    return supabaseId;
  }

  /// Reconstructs a task from a Supabase PostgreSQL row.
  factory Task.fromSupabaseRow(Map<String, dynamic> row) {
    String? localDueDate;
    String? localDueTime;
    bool hasTime = row['has_time'] == true;

    if (row['due_date'] != null) {
      final parsed = DateTime.tryParse(row['due_date'].toString());
      if (parsed != null) {
        final local = parsed.toLocal();
        localDueDate = TaskDateFormatter.format(local);

        final isNoonUtcPlaceholder =
            parsed.isUtc && parsed.hour == 12 && parsed.minute == 0;
        final hasNonMidnightTime = local.hour != 0 || local.minute != 0;

        if (hasTime || (!isNoonUtcPlaceholder && hasNonMidnightTime)) {
          hasTime = true;
          final hour = local.hour > 12
              ? local.hour - 12
              : (local.hour == 0 ? 12 : local.hour);
          final period = local.hour >= 12 ? 'PM' : 'AM';
          final minuteStr = local.minute.toString().padLeft(2, '0');
          localDueTime =
              '${hour.toString().padLeft(2, '0')}:$minuteStr $period';
        }
      }
    }

    final subtasksList =
        (row['subtasks'] as List<dynamic>?)
            ?.map((s) => Subtask.fromJson(s as Map<String, dynamic>))
            .toList() ??
        [];

    final attachmentsList =
        (row['attachments'] as List<dynamic>?)
            ?.map((a) => AttachmentItem.fromJson(a as Map<String, dynamic>))
            .toList() ??
        [];

    return Task(
      id: row['id'] as String? ?? '',
      userId: row['user_id'] as String?,
      title: row['title'] as String? ?? '',
      description: (row['description'] as String?)?.isNotEmpty == true
          ? row['description'] as String?
          : null,
      completed: row['completed'] as bool? ?? false,
      dueDate: localDueDate,
      hasTime: hasTime,
      dueTime: localDueTime,
      categoryId: (row['category_id'] as String?)?.trim().isNotEmpty == true
          ? row['category_id'] as String
          : null,
      subtasks: subtasksList,
      attachments: attachmentsList,
      createdAt: row['created_at'] != null
          ? DateTime.tryParse(row['created_at'].toString())?.toLocal() ??
                DateTime.now()
          : DateTime.now(),
      updatedAt: row['updated_at'] != null
          ? DateTime.tryParse(row['updated_at'].toString())?.toLocal() ??
                DateTime.now()
          : DateTime.now(),
      completedAt: row['completed_at'] != null
          ? DateTime.tryParse(row['completed_at'].toString())?.toLocal()
          : null,
      deletedAt: row['deleted_at'] != null
          ? DateTime.tryParse(row['deleted_at'].toString())?.toLocal()
          : null,
      lastSyncedAt: row['last_synced_at'] != null
          ? DateTime.tryParse(row['last_synced_at'].toString())?.toLocal()
          : null,
    );
  }

  Task copyWith({
    String? id,
    String? userId,
    String? title,
    String? description,
    bool? completed,
    String? dueDate,
    bool? hasTime,
    String? dueTime,
    String? categoryId,
    bool clearCategoryId = false,
    List<Subtask>? subtasks,
    List<AttachmentItem>? attachments,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    DateTime? lastSyncedAt,
  }) {
    return Task(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      description: description ?? this.description,
      completed: completed ?? this.completed,
      dueDate: dueDate ?? this.dueDate,
      hasTime: hasTime ?? this.hasTime,
      dueTime: dueTime ?? this.dueTime,
      categoryId: clearCategoryId ? null : (categoryId ?? this.categoryId),
      subtasks: subtasks ?? this.subtasks,
      attachments: attachments ?? this.attachments,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      // A generic copy/edit is not a completion event. Completion actions
      // should set or clear the timestamp explicitly at the call site.
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }
}
