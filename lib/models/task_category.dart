import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'task.dart';

/// Preset icon descriptor for a [TaskCategory].
class TaskCategoryIconPreset {
  final String key;
  final String label;
  final IconData icon;

  const TaskCategoryIconPreset({
    required this.key,
    required this.label,
    required this.icon,
  });
}

/// First-class category entity attached to tasks via [Task.categoryId].
class TaskCategory {
  final String id;
  String? userId;
  String name;
  int colorValue;
  String? iconKey;
  int sortOrder;
  DateTime createdAt;
  DateTime updatedAt;
  DateTime? deletedAt;
  DateTime? lastSyncedAt;

  TaskCategory({
    required this.id,
    this.userId,
    required this.name,
    required this.colorValue,
    this.iconKey = defaultIconKey,
    this.sortOrder = 0,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.deletedAt,
    this.lastSyncedAt,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? (createdAt ?? DateTime.now());

  static const String defaultIconKey = 'optional';

  /// Curated Material 3 Expressive-friendly seed palette colors.
  static const List<Color> presetColors = [
    Color(0xFF4C6EF5), // Indigo
    Color(0xFF0CA678), // Emerald
    Color(0xFF0097A7), // Teal
    Color(0xFFF59F00), // Amber
    Color(0xFFE64980), // Rose
    Color(0xFF7950F2), // Violet
    Color(0xFFF76707), // Tangerine
    Color(0xFF1C7ED6), // Azure
  ];

  /// Curated icon options tailored for UPSC subjects & general study workflows.
  static const List<TaskCategoryIconPreset> presetIcons = [
    TaskCategoryIconPreset(
      key: 'history',
      label: 'History',
      icon: Symbols.history_edu_rounded,
    ),
    TaskCategoryIconPreset(
      key: 'polity',
      label: 'Polity',
      icon: Symbols.account_balance_rounded,
    ),
    TaskCategoryIconPreset(
      key: 'geography',
      label: 'Geography',
      icon: Symbols.public_rounded,
    ),
    TaskCategoryIconPreset(
      key: 'economy',
      label: 'Economy',
      icon: Symbols.currency_rupee_rounded,
    ),
    TaskCategoryIconPreset(
      key: 'society',
      label: 'Society',
      icon: Symbols.diversity_3_rounded,
    ),
    TaskCategoryIconPreset(
      key: 'csat',
      label: 'CSAT',
      icon: Symbols.calculate_rounded,
    ),
    TaskCategoryIconPreset(
      key: 'ethics',
      label: 'Ethics',
      icon: Symbols.balance_rounded,
    ),
    TaskCategoryIconPreset(
      key: 'science',
      label: 'Sci & Tech',
      icon: Symbols.science_rounded,
    ),
    TaskCategoryIconPreset(
      key: 'environment',
      label: 'Environment',
      icon: Symbols.eco_rounded,
    ),
    TaskCategoryIconPreset(
      key: 'current_affairs',
      label: 'Current Affairs',
      icon: Symbols.newspaper_rounded,
    ),
    TaskCategoryIconPreset(
      key: 'essay',
      label: 'Essay / Notes',
      icon: Symbols.edit_note_rounded,
    ),
    TaskCategoryIconPreset(
      key: 'optional',
      label: 'Optional',
      icon: Symbols.menu_book_rounded,
    ),
  ];

  static const Map<String, IconData> _legacyIconFallbacks = {
    'label': Symbols.label_rounded,
    'work': Symbols.account_balance_rounded,
    'person': Symbols.diversity_3_rounded,
    'school': Symbols.school_rounded,
    'fitness': Symbols.eco_rounded,
    'shopping': Symbols.menu_book_rounded,
    'home': Symbols.home_rounded,
    'finance': Symbols.currency_rupee_rounded,
    'code': Symbols.science_rounded,
    'star': Symbols.balance_rounded,
  };

  static IconData iconForKey(String? key) {
    if (key == null || key.isEmpty) return Symbols.menu_book_rounded;
    for (final preset in presetIcons) {
      if (preset.key == key) return preset.icon;
    }
    return _legacyIconFallbacks[key] ?? Symbols.menu_book_rounded;
  }

  Color get color => Color(colorValue);
  IconData get icon => iconForKey(iconKey);

  Map<String, dynamic> toJson() => {
    'id': id,
    'userId': userId,
    'name': name,
    'colorValue': colorValue,
    'iconKey': iconKey,
    'sortOrder': sortOrder,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'deletedAt': deletedAt?.toIso8601String(),
    'lastSyncedAt': lastSyncedAt?.toIso8601String(),
  };

  factory TaskCategory.fromJson(Map<String, dynamic> json) => TaskCategory(
    id: json['id'] as String? ?? '',
    userId: json['userId'] as String?,
    name: json['name'] as String? ?? '',
    colorValue:
        (json['colorValue'] as num?)?.toInt() ?? presetColors.first.toARGB32(),
    iconKey: json['iconKey'] as String? ?? defaultIconKey,
    sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
    createdAt: json['createdAt'] != null
        ? DateTime.tryParse(json['createdAt'] as String) ?? DateTime.now()
        : DateTime.now(),
    updatedAt: json['updatedAt'] != null
        ? DateTime.tryParse(json['updatedAt'] as String) ?? DateTime.now()
        : DateTime.now(),
    deletedAt: json['deletedAt'] != null
        ? DateTime.tryParse(json['deletedAt'] as String)
        : null,
    lastSyncedAt: json['lastSyncedAt'] != null
        ? DateTime.tryParse(json['lastSyncedAt'] as String)
        : null,
  );

  Map<String, dynamic> toSupabaseRow({required String userId}) => {
    'id': Task.supabaseIdFor(id),
    'user_id': userId,
    'name': name,
    'color_value': colorValue,
    'icon_key': iconKey ?? defaultIconKey,
    'sort_order': sortOrder,
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'last_synced_at': DateTime.now().toUtc().toIso8601String(),
  };

  factory TaskCategory.fromSupabaseRow(Map<String, dynamic> row) => TaskCategory(
    id: row['id'] as String? ?? '',
    userId: row['user_id'] as String?,
    name: row['name'] as String? ?? '',
    colorValue:
        (row['color_value'] as num?)?.toInt() ?? presetColors.first.toARGB32(),
    iconKey: row['icon_key'] as String? ?? defaultIconKey,
    sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
    createdAt: row['created_at'] != null
        ? DateTime.tryParse(row['created_at'].toString())?.toLocal() ??
              DateTime.now()
        : DateTime.now(),
    updatedAt: row['updated_at'] != null
        ? DateTime.tryParse(row['updated_at'].toString())?.toLocal() ??
              DateTime.now()
        : DateTime.now(),
    deletedAt: row['deleted_at'] != null
        ? DateTime.tryParse(row['deleted_at'].toString())?.toLocal()
        : null,
    lastSyncedAt: row['last_synced_at'] != null
        ? DateTime.tryParse(row['last_synced_at'].toString())?.toLocal()
        : null,
  );

  TaskCategory copyWith({
    String? id,
    String? userId,
    String? name,
    int? colorValue,
    String? iconKey,
    int? sortOrder,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    DateTime? lastSyncedAt,
  }) {
    return TaskCategory(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
      iconKey: iconKey ?? this.iconKey,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }
}
