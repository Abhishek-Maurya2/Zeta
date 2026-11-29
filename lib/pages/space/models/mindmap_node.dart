import 'package:flutter/foundation.dart';

/// Styling attributes for a mindmap node.
class MindMapNodeStyle {
  static const int defaultRevisionTarget = 5;

  final int? colorIndex;
  final String shape;
  final bool hasCheckbox;
  final bool isChecked;
  final List<String> tags;
  final double? customWidth;
  final bool revisionEnabled;
  final int revisionCount;
  final int revisionTarget;

  const MindMapNodeStyle({
    this.colorIndex,
    this.shape = 'rounded',
    this.hasCheckbox = true,
    this.isChecked = false,
    this.tags = const [],
    this.customWidth,
    this.revisionEnabled = false,
    this.revisionCount = 0,
    this.revisionTarget = defaultRevisionTarget,
  });

  double get revisionProgress =>
      revisionTarget > 0 ? (revisionCount / revisionTarget).clamp(0.0, 1.0) : 0.0;

  bool get isRevisionGoalMet =>
      revisionEnabled && revisionCount >= revisionTarget;

  MindMapNodeStyle copyWith({
    int? colorIndex,
    String? shape,
    bool? hasCheckbox,
    bool? isChecked,
    List<String>? tags,
    double? customWidth,
    bool? revisionEnabled,
    int? revisionCount,
    int? revisionTarget,
  }) {
    return MindMapNodeStyle(
      colorIndex: colorIndex ?? this.colorIndex,
      shape: shape ?? this.shape,
      hasCheckbox: hasCheckbox ?? this.hasCheckbox,
      isChecked: isChecked ?? this.isChecked,
      tags: tags ?? this.tags,
      customWidth: customWidth ?? this.customWidth,
      revisionEnabled: revisionEnabled ?? this.revisionEnabled,
      revisionCount: revisionCount ?? this.revisionCount,
      revisionTarget: revisionTarget ?? this.revisionTarget,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'colorIndex': colorIndex,
      'shape': shape,
      'hasCheckbox': hasCheckbox,
      'isChecked': isChecked,
      'tags': tags,
      'customWidth': customWidth,
      'revisionEnabled': revisionEnabled,
      'revisionCount': revisionCount,
      'revisionTarget': revisionTarget,
    };
  }

  factory MindMapNodeStyle.fromJson(Map<String, dynamic> json) {
    final rawCount = (json['revisionCount'] as num?)?.toInt() ?? 0;
    final rawTarget =
        (json['revisionTarget'] as num?)?.toInt() ?? defaultRevisionTarget;
    return MindMapNodeStyle(
      colorIndex: json['colorIndex'] as int?,
      shape: json['shape'] as String? ?? 'rounded',
      hasCheckbox: json['hasCheckbox'] as bool? ?? true,
      isChecked: json['isChecked'] as bool? ?? false,
      tags:
          (json['tags'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
          const [],
      customWidth: (json['customWidth'] as num?)?.toDouble(),
      revisionEnabled: json['revisionEnabled'] as bool? ?? false,
      revisionCount: rawCount < 0 ? 0 : rawCount,
      revisionTarget: rawTarget < 1 ? defaultRevisionTarget : rawTarget,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MindMapNodeStyle &&
        other.colorIndex == colorIndex &&
        other.shape == shape &&
        other.hasCheckbox == hasCheckbox &&
        other.isChecked == isChecked &&
        listEquals(other.tags, tags) &&
        other.customWidth == customWidth &&
        other.revisionEnabled == revisionEnabled &&
        other.revisionCount == revisionCount &&
        other.revisionTarget == revisionTarget;
  }

  @override
  int get hashCode => Object.hash(
        colorIndex,
        shape,
        hasCheckbox,
        isChecked,
        Object.hashAll(tags),
        customWidth,
        revisionEnabled,
        revisionCount,
        revisionTarget,
      );
}

/// A node within the N-ary mindmap tree.
class MindMapNode {
  final String id;
  final String? parentId;
  final double orderIndex;
  final String content;
  final bool isCollapsed;
  final MindMapNodeStyle style;

  const MindMapNode({
    required this.id,
    this.parentId,
    required this.orderIndex,
    required this.content,
    this.isCollapsed = false,
    this.style = const MindMapNodeStyle(),
  });

  bool get isRoot => parentId == null;

  MindMapNode copyWith({
    String? id,
    String? parentId,
    bool clearParent = false,
    double? orderIndex,
    String? content,
    bool? isCollapsed,
    MindMapNodeStyle? style,
  }) {
    return MindMapNode(
      id: id ?? this.id,
      parentId: clearParent ? null : (parentId ?? this.parentId),
      orderIndex: orderIndex ?? this.orderIndex,
      content: content ?? this.content,
      isCollapsed: isCollapsed ?? this.isCollapsed,
      style: style ?? this.style,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'parentId': parentId,
      'orderIndex': orderIndex,
      'content': content,
      'isCollapsed': isCollapsed,
      'style': style.toJson(),
    };
  }

  factory MindMapNode.fromJson(Map<String, dynamic> json) {
    return MindMapNode(
      id: json['id'] as String,
      parentId: json['parentId'] as String?,
      orderIndex: (json['orderIndex'] as num?)?.toDouble() ?? 0.0,
      content: json['content'] as String? ?? '',
      isCollapsed: json['isCollapsed'] as bool? ?? false,
      style: json['style'] != null
          ? MindMapNodeStyle.fromJson(json['style'] as Map<String, dynamic>)
          : const MindMapNodeStyle(),
    );
  }
}
