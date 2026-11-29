import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:zeta/core/core.dart';

import '../models/task_category.dart';
import '../providers/task_provider.dart';
import '../theme/motion_tokens.dart';
import '../utils/haptics.dart';
import 'glass_m3e_menu.dart';
import 'standard_chips.dart';

/// Opens a Material 3 Expressive dialog to create or edit a [TaskCategory].
/// Returns the created or updated [TaskCategory], or null if dismissed.
Future<TaskCategory?> showCategoryEditorDialog(
  BuildContext context, {
  TaskCategory? existingCategory,
  required TaskProvider taskProvider,
}) {
  return showDialog<TaskCategory>(
    context: context,
    builder: (dialogContext) => _CategoryEditorDialog(
      existingCategory: existingCategory,
      taskProvider: taskProvider,
    ),
  );
}

class _CategoryEditorDialog extends StatefulWidget {
  final TaskCategory? existingCategory;
  final TaskProvider taskProvider;

  const _CategoryEditorDialog({
    this.existingCategory,
    required this.taskProvider,
  });

  @override
  State<_CategoryEditorDialog> createState() => _CategoryEditorDialogState();
}

class _CategoryEditorDialogState extends State<_CategoryEditorDialog> {
  late final TextEditingController _nameController;
  late int _colorValue;
  late String _iconKey;
  String? _errorText;
  bool _isSaving = false;

  bool get _isEditing => widget.existingCategory != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.existingCategory?.name ?? '',
    );
    final nextColorIdx =
        widget.taskProvider.categories.length % TaskCategory.presetColors.length;
    _colorValue =
        widget.existingCategory?.colorValue ??
        TaskCategory.presetColors[nextColorIdx].toARGB32();
    _iconKey =
        widget.existingCategory?.iconKey ?? TaskCategory.defaultIconKey;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Category name cannot be empty.');
      return;
    }

    final duplicate = widget.taskProvider.categories.any(
      (c) =>
          c.id != widget.existingCategory?.id &&
          c.name.trim().toLowerCase() == name.toLowerCase(),
    );
    if (duplicate) {
      setState(() => _errorText = 'A category with that name already exists.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    ZetaHaptics.medium();
    if (_isEditing) {
      await widget.taskProvider.updateCategory(
        widget.existingCategory!.id,
        name: name,
        colorValue: _colorValue,
        iconKey: _iconKey,
      );
      if (!mounted) return;
      Navigator.of(context).pop(
        widget.taskProvider.getCategoryById(widget.existingCategory!.id),
      );
    } else {
      final created = await widget.taskProvider.createCategory(
        name: name,
        colorValue: _colorValue,
        iconKey: _iconKey,
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    }
  }

  Future<void> _deleteCategory() async {
    final existing = widget.existingCategory;
    if (existing == null || _isSaving) return;
    setState(() => _isSaving = true);
    ZetaHaptics.medium();
    await widget.taskProvider.deleteCategory(existing.id);
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final previewName = _nameController.text.trim().isEmpty
        ? 'Preview'
        : _nameController.text.trim();
    final previewCategory = TaskCategory(
      id: widget.existingCategory?.id ?? 'preview',
      name: previewName,
      colorValue: _colorValue,
      iconKey: _iconKey,
    );

    final selectedColor = Color(_colorValue);
    final selectedIconData = TaskCategory.iconForKey(_iconKey);

    return AlertDialog(
      backgroundColor: colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      title: Text(
        _isEditing ? 'Edit Category' : 'New Category',
        style: context.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 370,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Live M3E Expressive shape + chip preview
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      M3EShapeContainer(
                        kind: M3EShapeKind.cookie6Sided,
                        width: 44,
                        height: 44,
                        color: selectedColor.withValues(alpha: 0.18),
                        child: Center(
                          child: Icon(
                            selectedIconData,
                            size: 22,
                            fill: 1.0,
                            color: selectedColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      TaskCategoryChip(category: previewCategory),
                    ],
                  ),
                ),
              ),
              TextField(
                controller: _nameController,
                autofocus: true,
                maxLength: 28,
                textCapitalization: TextCapitalization.words,
                onChanged: (_) {
                  setState(() {
                    if (_errorText != null) _errorText = null;
                  });
                },
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(
                  labelText: 'Category name',
                  hintText: 'e.g. Polity, History, CSAT',
                  errorText: _errorText,
                  filled: true,
                  fillColor: colorScheme.surfaceContainerLowest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Color',
                style: context.textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final presetColor in TaskCategory.presetColors)
                    GestureDetector(
                      onTap: () {
                        ZetaHaptics.selection();
                        setState(() => _colorValue = presetColor.toARGB32());
                      },
                      child: AnimatedScale(
                        scale: _colorValue == presetColor.toARGB32() ? 1.12 : 1.0,
                        duration: M3MotionDuration.short3,
                        curve: M3MotionEasing.emphasizedDecelerate,
                        child: M3EShapeContainer(
                          kind: _colorValue == presetColor.toARGB32()
                              ? M3EShapeKind.sunny
                              : M3EShapeKind.circle,
                          width: 36,
                          height: 36,
                          color: presetColor,
                          child: _colorValue == presetColor.toARGB32()
                              ? const Center(
                                  child: Icon(
                                    Icons.check_rounded,
                                    size: 18,
                                    color: Colors.white,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'Subject Icon',
                style: context.textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final preset in TaskCategory.presetIcons)
                    Tooltip(
                      message: preset.label,
                      child: GestureDetector(
                        onTap: () {
                          ZetaHaptics.selection();
                          setState(() => _iconKey = preset.key);
                        },
                        child: AnimatedScale(
                          scale: _iconKey == preset.key ? 1.08 : 1.0,
                          duration: M3MotionDuration.short3,
                          curve: M3MotionEasing.emphasizedDecelerate,
                          child: M3EShapeContainer(
                            kind: _iconKey == preset.key
                                ? M3EShapeKind.clover4Leaf
                                : M3EShapeKind.square,
                            width: 44,
                            height: 44,
                            color: _iconKey == preset.key
                                ? selectedColor
                                : colorScheme.surfaceContainerLowest,
                            child: Center(
                              child: Icon(
                                preset.icon,
                                size: 20,
                                fill: _iconKey == preset.key ? 1.0 : 0.0,
                                color: _iconKey == preset.key
                                    ? Colors.white
                                    : colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (_isEditing)
          M3EButton(
            style: M3EButtonStyle.text,
            size: M3EButtonSize.sm,
            onPressed: _isSaving ? null : _deleteCategory,
            decoration: M3EButtonDecoration.styleFrom(
              foregroundColor: colorScheme.error,
            ),
            label: const Text('Delete'),
          ),
        M3EButton(
          style: M3EButtonStyle.text,
          size: M3EButtonSize.sm,
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          label: const Text('Cancel'),
        ),
        M3EButton(
          style: M3EButtonStyle.filled,
          size: M3EButtonSize.sm,
          onPressed: _isSaving ? null : _save,
          label: Text(_isEditing ? 'Save' : 'Create'),
        ),
      ],
    );
  }
}

/// Sentinel action used inside Glass M3E category selection menus.
const String _createNewCategoryMenuValue = '__zeta_create_new_category__';
const String _editCurrentCategoryMenuValue = '__zeta_edit_current_category__';
const String _clearCategoryMenuValue = '__zeta_clear_category__';

/// Opens a frosted M3E menu anchored to [anchor] to pick, edit, or create a category.
Future<void> showCategoryAssignmentMenu({
  required BuildContext context,
  required Rect anchor,
  required TaskProvider taskProvider,
  required String? currentCategoryId,
  required ValueChanged<String?> onSelected,
  M3EMenuAnchorPosition position = M3EMenuAnchorPosition.bottomStart,
}) async {
  final colorScheme = context.colorScheme;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final categories = taskProvider.categories;
  final currentCategory = taskProvider.getCategoryById(currentCategoryId);

  final result = await showGlassM3EMenu<String>(
    context: context,
    anchor: anchor,
    position: position,
    colorStyle: M3EMenuColorStyle.vibrant,
    backgroundColor: isDark
        ? colorScheme.secondaryContainer.withValues(alpha: 0.40)
        : colorScheme.secondaryContainer.withValues(alpha: 0.50),
    selectedValue: currentCategoryId ?? _clearCategoryMenuValue,
    preferredWidth: 230,
    blurSigma: 8.0,
    children: [
      M3EMenuSelectable(
        value: _clearCategoryMenuValue,
        label: 'No Category',
        leading: const Icon(Symbols.label_off_rounded, size: 20),
        selected: currentCategoryId == null || currentCategoryId.isEmpty,
      ),
      if (categories.isNotEmpty) const M3EMenuDivider(),
      for (final category in categories)
        M3EMenuSelectable(
          value: category.id,
          label: category.name,
          leading: Icon(
            category.icon,
            size: 20,
            fill: 1.0,
            color: category.color,
          ),
          selected: currentCategoryId == category.id,
        ),
      const M3EMenuDivider(),
      if (currentCategory != null)
        M3EMenuEntry(
          value: _editCurrentCategoryMenuValue,
          label: 'Edit "${currentCategory.name}"...',
          leading: Icon(
            Symbols.edit_rounded,
            size: 20,
            color: colorScheme.secondary,
          ),
        ),
      M3EMenuEntry(
        value: _createNewCategoryMenuValue,
        label: 'New Category...',
        leading: Icon(
          Symbols.add_rounded,
          size: 20,
          color: colorScheme.secondary,
        ),
      ),
    ],
  );

  if (result == null || !context.mounted) return;
  ZetaHaptics.selection();

  if (result == _clearCategoryMenuValue) {
    onSelected(null);
    return;
  }

  if (result == _editCurrentCategoryMenuValue && currentCategory != null) {
    await showCategoryEditorDialog(
      context,
      existingCategory: currentCategory,
      taskProvider: taskProvider,
    );
    return;
  }

  if (result == _createNewCategoryMenuValue) {
    final created = await showCategoryEditorDialog(
      context,
      taskProvider: taskProvider,
    );
    if (created != null) {
      onSelected(created.id);
    }
    return;
  }

  onSelected(result);
}
