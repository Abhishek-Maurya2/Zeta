import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zeta/core/core.dart';

import '../../services/android_tasks_widget_service.dart';
import '../../utils/haptics.dart';

/// Configuration page launched when long-pressing the Android Tasks widget
/// and choosing "Customize" (via `APPWIDGET_CONFIGURE` / `reconfigurable`).
class TasksWidgetCustomizePage extends StatefulWidget {
  final int? appWidgetId;

  const TasksWidgetCustomizePage({super.key, this.appWidgetId});

  @override
  State<TasksWidgetCustomizePage> createState() =>
      _TasksWidgetCustomizePageState();
}

class _TasksWidgetCustomizePageState extends State<TasksWidgetCustomizePage> {
  late TasksWidgetConfig _config;
  ColorScheme? _previewScheme;
  Brightness? _lastBrightness;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _config = AndroidTasksWidgetService.instance.getConfig();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final brightness = Theme.of(context).brightness;
    if (_lastBrightness != brightness) {
      _lastBrightness = brightness;
      _loadPreviewScheme(brightness: brightness);
    }
  }

  Future<void> _loadPreviewScheme({Brightness? brightness}) async {
    final effectiveBrightness =
        brightness ??
        _lastBrightness ??
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final scheme = await AndroidTasksWidgetService.instance
        .buildWidgetColorScheme(
          variant: _config.variant,
          brightness: effectiveBrightness,
        );
    if (mounted) {
      setState(() => _previewScheme = scheme);
    }
  }

  Future<void> _saveAndClose() async {
    if (_saving) return;
    setState(() => _saving = true);
    ZetaHaptics.medium();
    await AndroidTasksWidgetService.instance.saveConfig(_config);
    if (widget.appWidgetId != null) {
      await AndroidTasksWidgetService.instance.finishConfigureWidget(
        appWidgetId: widget.appWidgetId,
        confirmed: true,
      );
    }
    if (mounted) {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _cancel() async {
    ZetaHaptics.light();
    if (widget.appWidgetId != null) {
      await AndroidTasksWidgetService.instance.finishConfigureWidget(
        appWidgetId: widget.appWidgetId,
        confirmed: false,
      );
    }
    if (mounted) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final appScheme = context.colorScheme;
    final scheme = _previewScheme ?? appScheme;
    final textTheme = context.textTheme;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          tooltip: 'Cancel',
          onPressed: _cancel,
        ),
        title: const Text('Customize Tasks Widget'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              onPressed: _saving ? null : _saveAndClose,
              child: const Text('Save'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _buildPreview(scheme),
          const SizedBox(height: 24),
          _SectionLabel(title: 'Colour Palette', textTheme: textTheme),
          const SizedBox(height: 10),
          _buildPaletteSelector(appScheme),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _SectionLabel(title: 'Text Font Size', textTheme: textTheme),
              Text(
                '${_config.titleFontSizeSp.round()} sp',
                style: textTheme.labelLarge?.copyWith(
                  color: appScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Slider(
            value: _config.titleFontSizeSp,
            min: 13,
            max: 22,
            divisions: 9,
            label: '${_config.titleFontSizeSp.round()} sp',
            onChanged: (value) {
              setState(() {
                _config = _config.copyWith(
                  titleFontSizeSp: value.roundToDouble(),
                );
              });
            },
          ),
          const SizedBox(height: 20),
          _SectionLabel(title: 'Background Colour Role', textTheme: textTheme),
          const SizedBox(height: 10),
          _buildColorRoleSelector(
            scheme: scheme,
            selected: _config.bgRole,
            onSelected: (role) {
              ZetaHaptics.selection();
              setState(() => _config = _config.copyWith(bgRole: role));
            },
          ),
          const SizedBox(height: 24),
          _SectionLabel(title: 'Card Colour Role', textTheme: textTheme),
          const SizedBox(height: 10),
          _buildColorRoleSelector(
            scheme: scheme,
            selected: _config.cardRole,
            onSelected: (role) {
              ZetaHaptics.selection();
              setState(() => _config = _config.copyWith(cardRole: role));
            },
          ),
          const SizedBox(height: 24),
          _SectionLabel(
            title: 'Pending Card Colour Role',
            textTheme: textTheme,
          ),
          const SizedBox(height: 10),
          _buildColorRoleSelector(
            scheme: scheme,
            selected: _config.pendingCardRole,
            onSelected: (role) {
              ZetaHaptics.selection();
              setState(
                () => _config = _config.copyWith(pendingCardRole: role),
              );
            },
          ),
          const SizedBox(height: 24),
          _SectionLabel(title: 'FAB Colour Role', textTheme: textTheme),
          const SizedBox(height: 10),
          _buildColorRoleSelector(
            scheme: scheme,
            selected: _config.fabRole,
            onSelected: (role) {
              ZetaHaptics.selection();
              setState(() => _config = _config.copyWith(fabRole: role));
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(ColorScheme scheme) {
    final (bgColor, _, _) = _config.bgRole.resolve(scheme);
    final (cardColor, cardOnColor, cardMetaColor) = _config.cardRole.resolve(
      scheme,
    );
    final (pendingColor, pendingOnColor, pendingMetaColor) = _config
        .pendingCardRole
        .resolve(scheme);
    final (fabColor, fabOnColor, _) = _config.fabRole.resolve(scheme);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Center(
        child: Container(
          width: 320,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Stack(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 8),
                  _PreviewRowCard(
                    title: 'Review project milestones',
                    dueLabel: 'Today',
                    subtasksLabel: '2/4',
                    cardColor: pendingColor,
                    titleColor: pendingOnColor,
                    metaColor: pendingMetaColor,
                    titleFontSize: _config.titleFontSizeSp,
                    metaFontSize: _config.metaFontSizeSp,
                  ),
                  const SizedBox(height: 3),
                  _PreviewRowCard(
                    title: 'Prepare design tokens',
                    dueLabel: null,
                    subtasksLabel: '1/3',
                    cardColor: cardColor,
                    titleColor: cardOnColor,
                    metaColor: cardMetaColor,
                    titleFontSize: _config.titleFontSizeSp,
                    metaFontSize: _config.metaFontSizeSp,
                  ),
                  const SizedBox(height: 3),
                  _PreviewRowCard(
                    title: 'Sync notes with team',
                    dueLabel: null,
                    subtasksLabel: null,
                    cardColor: cardColor,
                    titleColor: cardOnColor,
                    metaColor: cardMetaColor,
                    titleFontSize: _config.titleFontSizeSp,
                    metaFontSize: _config.metaFontSizeSp,
                  ),
                  const SizedBox(height: 28),
                ],
              ),
              Positioned(
                right: 10,
                bottom: 10,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: fabColor,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    color: fabOnColor,
                    size: 26,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaletteSelector(ColorScheme appScheme) {
    const variants = WidgetPaletteVariant.values;
    final selectedIndex = variants.indexOf(_config.variant);

    return M3EButtonGroup(
      type: M3EButtonGroupType.standard,
      style: M3EButtonStyle.tonal,
      shape: M3EButtonShape.round,
      selectedIndex: selectedIndex,
      onSelectedIndexChanged: (index) {
        if (index == null || index < 0 || index >= variants.length) return;
        ZetaHaptics.selection();
        setState(() {
          _config = _config.copyWith(variant: variants[index]);
        });
        _loadPreviewScheme();
      },
      actions: [
        for (final variant in variants)
          M3EButtonGroupAction(
            label: Text(variant.label),
          ),
      ],
    );
  }

  Widget _buildColorRoleSelector({
    required ColorScheme scheme,
    required WidgetColorRole selected,
    required ValueChanged<WidgetColorRole> onSelected,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final role in WidgetColorRole.values)
          Builder(
            builder: (context) {
              final (swatchColor, _, _) = role.resolve(scheme);
              final isSelected = role == selected;
              return ChoiceChip(
                selected: isSelected,
                onSelected: (_) => onSelected(role),
                avatar: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: swatchColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: scheme.outline.withValues(alpha: 0.45),
                      width: 1,
                    ),
                  ),
                ),
                label: Text(role.label),
              );
            },
          ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String title;
  final TextTheme textTheme;

  const _SectionLabel({required this.title, required this.textTheme});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

class _PreviewRowCard extends StatelessWidget {
  final String title;
  final String? dueLabel;
  final String? subtasksLabel;
  final Color cardColor;
  final Color titleColor;
  final Color metaColor;
  final double titleFontSize;
  final double metaFontSize;

  const _PreviewRowCard({
    required this.title,
    required this.dueLabel,
    required this.subtasksLabel,
    required this.cardColor,
    required this.titleColor,
    required this.metaColor,
    required this.titleFontSize,
    required this.metaFontSize,
  });

  @override
  Widget build(BuildContext context) {
    final hasMeta = dueLabel != null || subtasksLabel != null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(5, 7, 8, 7),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 32,
            height: 24,
            child: Center(
              child: Icon(
                Icons.radio_button_unchecked_rounded,
                size: 22,
                color: metaColor,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: titleFontSize,
                      color: titleColor,
                      height: 1.25,
                    ),
                  ),
                ),
                if (hasMeta) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (dueLabel != null) ...[
                        Icon(
                          Icons.schedule_rounded,
                          size: 16,
                          color: metaColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          dueLabel!,
                          style: TextStyle(
                            fontSize: metaFontSize,
                            color: metaColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      if (subtasksLabel != null) ...[
                        Icon(
                          Icons.checklist_rounded,
                          size: 16,
                          color: metaColor,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          subtasksLabel!,
                          style: TextStyle(
                            fontSize: metaFontSize,
                            color: metaColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
