import 'package:zeta/core/core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../components/glass_sheet.dart';
import '../../../providers/theme_provider.dart';
import '../../../theme/motion_tokens.dart';
import '../../../utils/haptics.dart';

/// Material 3 Expressive bottom sheet for selecting a palette seed preset
/// or mixing a custom seed color with live tonal palette previews.
class SeedColorPickerSheet extends StatefulWidget {
  final ThemeProvider themeProvider;
  final void Function(String message)? onToast;

  const SeedColorPickerSheet({
    super.key,
    required this.themeProvider,
    this.onToast,
  });

  static Future<void> show(
    BuildContext context, {
    required ThemeProvider themeProvider,
    void Function(String message)? onToast,
  }) async {
    await showGlassSheet<void>(
      context: context,
      maxHeightFactor: 0.85,
      maxWidth: 600,
      builder: (_) => SeedColorPickerSheet(
        themeProvider: themeProvider,
        onToast: onToast,
      ),
    );
  }

  @override
  State<SeedColorPickerSheet> createState() => _SeedColorPickerSheetState();
}

class _SeedColorPickerSheetState extends State<SeedColorPickerSheet> {
  late HSVColor _mixerColor;
  bool _showMixer = false;

  @override
  void initState() {
    super.initState();
    _mixerColor = HSVColor.fromColor(widget.themeProvider.seedColor);
  }

  Color get _mixedColor => _mixerColor.toColor();

  String _hex(Color color) {
    final value = color.toARGB32() & 0x00FFFFFF;
    return '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  bool get _currentColorIsPreset => kSeedPresets.any(
    (preset) =>
        preset.color.toARGB32() == widget.themeProvider.seedColor.toARGB32(),
  );

  void _selectPreset(SeedPreset preset) {
    ZetaHaptics.light();
    widget.themeProvider.setSeedColor(preset.color);
    Navigator.of(context).pop();
    widget.onToast?.call('Applied ${preset.name} (${preset.hex})');
  }

  void _applyMixedColor() {
    ZetaHaptics.medium();
    final color = _mixedColor;
    final hex = _hex(color);
    widget.themeProvider.setSeedColor(color);
    Navigator.of(context).pop();
    widget.onToast?.call('Applied Custom Palette ($hex)');
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Drag handle
        Center(
          child: Container(
            margin: const EdgeInsets.only(top: 12, bottom: 6),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: colorScheme.outlineVariant.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),

        // Expressive Header
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 16, 12),
          child: Row(
            children: [
              M3EShapeContainer(
                kind: M3EShapeKind.cookie4Sided,
                width: 46,
                height: 46,
                color: colorScheme.primaryContainer,
                child: Center(
                  child: Icon(
                    _showMixer
                        ? Icons.tune_rounded
                        : Icons.color_lens_rounded,
                    size: 22,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _showMixer ? 'Color Mixer' : 'Palette Seed',
                      style: textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colorScheme.onSurface,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _showMixer
                          ? 'Craft a custom seed with live tonal preview'
                          : 'Pick a curated seed for your dynamic palette',
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              M3EIconButton(
                icon: const Icon(Icons.close_rounded),
                tooltip: 'Close',
                variant: M3EIconButtonVariant.tonal,
                size: M3EIconButtonSize.sm,
                width: M3EIconButtonWidth.wide,
                onPressed: () {
                  ZetaHaptics.light();
                  Navigator.of(context).pop();
                },
              ),
            ],
          ),
        ),

        // Connected M3E Mode Switcher (Presets vs Color Mixer)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: SizedBox(
            width: double.infinity,
            child: M3EButtonGroup(
              type: M3EButtonGroupType.connected,
              size: M3EButtonSize.sm,
              decoration: M3EButtonDecoration(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return colorScheme.primaryContainer;
                  }
                  return colorScheme.surfaceContainerHigh;
                }),
                foregroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return colorScheme.onPrimaryContainer;
                  }
                  return colorScheme.onSurfaceVariant;
                }),
              ),
              selectedIndex: _showMixer ? 1 : 0,
              onSelectedIndexChanged: (index) {
                ZetaHaptics.light();
                setState(() {
                  if (index == 1 && !_showMixer) {
                    _mixerColor = HSVColor.fromColor(
                      widget.themeProvider.seedColor,
                    );
                    _showMixer = true;
                  } else if (index == 0 && _showMixer) {
                    _showMixer = false;
                  }
                });
              },
              actions: const [
                M3EButtonGroupAction(
                  icon: Icon(Icons.palette_rounded, size: 18),
                  label: Text('Presets'),
                ),
                M3EButtonGroupAction(
                  icon: Icon(Icons.tune_rounded, size: 18),
                  label: Text('Color Mixer'),
                ),
              ],
            ),
          ),
        ),

        Divider(
          height: 1,
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),

        // Animated Content Area
        Flexible(
          child: AnimatedSwitcher(
            duration: M3MotionDuration.medium1,
            switchInCurve: M3MotionEasing.emphasizedDecelerate,
            switchOutCurve: M3MotionEasing.emphasizedAccelerate,
            child: _showMixer
                ? _buildMixer(context)
                : _buildPresetGrid(context),
          ),
        ),
      ],
    );
  }

  Widget _buildPresetGrid(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final brightness = colorScheme.brightness;

    return GridView.builder(
      key: const ValueKey('preset_grid'),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      itemCount: kSeedPresets.length + 1,
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 210,
        mainAxisExtent: 148,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemBuilder: (context, index) {
        if (index == 0) {
          return _buildCustomSeedTile(
            colorScheme: colorScheme,
            textTheme: textTheme,
            selected: !_currentColorIsPreset,
          );
        }

        final preset = kSeedPresets[index - 1];
        final isSelected = widget.themeProvider.seedColor.toARGB32() ==
            preset.color.toARGB32();
        final previewScheme = ColorScheme.fromSeed(
          seedColor: preset.color,
          brightness: brightness,
        );
        final cardRadius = BorderRadius.circular(isSelected ? 26 : 18);

        return AnimatedContainer(
          duration: M3MotionDuration.short4,
          curve: M3MotionEasing.emphasized,
          decoration: BoxDecoration(
            color: previewScheme.primaryContainer,
            borderRadius: cardRadius,
            border: Border.all(
              color: isSelected
                  ? previewScheme.primary
                  : colorScheme.outlineVariant.withValues(alpha: 0.35),
              width: isSelected ? 2.5 : 1,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: cardRadius,
            child: InkWell(
              borderRadius: cardRadius,
              onTap: () => _selectPreset(preset),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // Tonal swatch dots
                        _SwatchDot(color: previewScheme.primary),
                        const SizedBox(width: 4),
                        _SwatchDot(color: previewScheme.secondary),
                        const SizedBox(width: 4),
                        _SwatchDot(color: previewScheme.tertiary),
                        const Spacer(),
                        if (isSelected)
                          M3EShapeContainer(
                            kind: M3EShapeKind.cookie9Sided,
                            width: 26,
                            height: 26,
                            color: previewScheme.primary,
                            child: Center(
                              child: Icon(
                                Icons.check_rounded,
                                color: previewScheme.onPrimary,
                                size: 15,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      preset.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: previewScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      preset.desc,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelSmall?.copyWith(
                        color: previewScheme.onPrimaryContainer.withValues(
                          alpha: 0.78,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCustomSeedTile({
    required ColorScheme colorScheme,
    required TextTheme textTheme,
    required bool selected,
  }) {
    final radius = BorderRadius.circular(selected ? 26 : 18);
    return AnimatedContainer(
      duration: M3MotionDuration.short4,
      curve: M3MotionEasing.emphasized,
      decoration: BoxDecoration(
        color: selected
            ? colorScheme.tertiaryContainer
            : colorScheme.surfaceContainerHigh,
        borderRadius: radius,
        border: Border.all(
          color: selected
              ? colorScheme.tertiary
              : colorScheme.outlineVariant.withValues(alpha: 0.45),
          width: selected ? 2.5 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: () {
            ZetaHaptics.light();
            setState(() {
              _mixerColor = HSVColor.fromColor(widget.themeProvider.seedColor);
              _showMixer = true;
            });
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    M3EShapeContainer(
                      kind: M3EShapeKind.softBurst,
                      width: 30,
                      height: 30,
                      color: selected
                          ? colorScheme.tertiary
                          : colorScheme.primaryContainer,
                      child: Center(
                        child: Icon(
                          Icons.tune_rounded,
                          size: 16,
                          color: selected
                              ? colorScheme.onTertiary
                              : colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (selected)
                      M3EShapeContainer(
                        kind: M3EShapeKind.cookie9Sided,
                        width: 26,
                        height: 26,
                        color: colorScheme.tertiary,
                        child: Center(
                          child: Icon(
                            Icons.check_rounded,
                            color: colorScheme.onTertiary,
                            size: 15,
                          ),
                        ),
                      ),
                  ],
                ),
                const Spacer(),
                Text(
                  'Color Mixer',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? colorScheme.onTertiaryContainer
                        : colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  selected
                      ? _hex(widget.themeProvider.seedColor)
                      : 'Create a custom seed',
                  style: textTheme.labelSmall?.copyWith(
                    color: selected
                        ? colorScheme.onTertiaryContainer.withValues(alpha: 0.8)
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMixer(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final color = _mixedColor;
    final previewScheme = ColorScheme.fromSeed(
      seedColor: color,
      brightness: colorScheme.brightness,
    );

    return Material(
      key: const ValueKey('color_mixer'),
      type: MaterialType.transparency,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Live Tonal Palette Preview Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: previewScheme.primaryContainer,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  M3EShapeContainer(
                    kind: M3EShapeKind.softBurst,
                    width: 54,
                    height: 54,
                    color: previewScheme.primary,
                    child: Center(
                      child: Icon(
                        Icons.auto_awesome_rounded,
                        color: previewScheme.onPrimary,
                        size: 24,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Custom Seed',
                          style: textTheme.titleMedium?.copyWith(
                            color: previewScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: previewScheme.primary.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                _hex(color),
                                style: textTheme.labelSmall?.copyWith(
                                  color: previewScheme.onPrimaryContainer,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            _SwatchDot(color: previewScheme.primary, size: 14),
                            const SizedBox(width: 4),
                            _SwatchDot(
                              color: previewScheme.secondary,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            _SwatchDot(
                              color: previewScheme.tertiary,
                              size: 14,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Expressive Sliders Container
            Container(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  _buildMixerSlider(
                    context,
                    title: 'Hue',
                    valueLabel: '${_mixerColor.hue.round()}°',
                    value: _mixerColor.hue,
                    min: 0,
                    max: 360,
                    divisions: 360,
                    onChanged: (value) => setState(
                      () => _mixerColor = _mixerColor.withHue(value),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildMixerSlider(
                    context,
                    title: 'Saturation',
                    valueLabel: '${(_mixerColor.saturation * 100).round()}%',
                    value: _mixerColor.saturation,
                    min: 0,
                    max: 1,
                    divisions: 100,
                    onChanged: (value) => setState(
                      () => _mixerColor = _mixerColor.withSaturation(value),
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildMixerSlider(
                    context,
                    title: 'Brightness',
                    valueLabel: '${(_mixerColor.value * 100).round()}%',
                    value: _mixerColor.value,
                    min: 0,
                    max: 1,
                    divisions: 100,
                    onChanged: (value) => setState(
                      () => _mixerColor = _mixerColor.withValue(value),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: M3EButton.icon(
                    icon: const Icon(Icons.arrow_back_rounded, size: 18),
                    label: const Text('Presets'),
                    style: M3EButtonStyle.tonal,
                    size: M3EButtonSize.md,
                    onPressed: () {
                      ZetaHaptics.light();
                      setState(() => _showMixer = false);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: M3EButton.icon(
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Apply Seed'),
                    style: M3EButtonStyle.filled,
                    size: M3EButtonSize.md,
                    onPressed: _applyMixedColor,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMixerSlider(
    BuildContext context, {
    required String title,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurface,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                valueLabel,
                style: textTheme.labelMedium?.copyWith(
                  color: colorScheme.onPrimaryContainer,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        M3ESlider(
          value: value.clamp(min, max).toDouble(),
          min: min,
          max: max,
          divisions: divisions,
          label: valueLabel,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _SwatchDot extends StatelessWidget {
  final Color color;
  final double size;

  const _SwatchDot({required this.color, this.size = 12});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
    );
  }
}
