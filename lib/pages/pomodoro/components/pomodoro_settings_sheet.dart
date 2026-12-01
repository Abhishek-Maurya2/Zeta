import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:zeta/core/core.dart';

import '../../../components/glass_button.dart';
import '../../../components/glass_sheet.dart';
import '../../../components/settings_slider_tile.dart';
import '../../../components/settings_switch_tile.dart';
import '../../../models/pomodoro.dart';
import '../../../providers/pomodoro_provider.dart';
import '../../../theme/motion_tokens.dart';
import '../../../utils/haptics.dart';

class _RhythmPreset {
  final String label;
  final IconData icon;
  final int focus;
  final int shortBreak;
  final int longBreak;
  final int interval;

  const _RhythmPreset({
    required this.label,
    required this.icon,
    required this.focus,
    required this.shortBreak,
    required this.longBreak,
    required this.interval,
  });

  bool matches(PomodoroSettings s) =>
      s.focusDuration == focus &&
      s.shortBreakDuration == shortBreak &&
      s.longBreakDuration == longBreak &&
      s.longBreakInterval == interval;
}

const _presets = [
  _RhythmPreset(
    label: 'Classic · 25/5',
    icon: Icons.timelapse_rounded,
    focus: 25,
    shortBreak: 5,
    longBreak: 15,
    interval: 4,
  ),
  _RhythmPreset(
    label: 'Deep · 50/10',
    icon: Icons.bolt_rounded,
    focus: 50,
    shortBreak: 10,
    longBreak: 20,
    interval: 3,
  ),
  _RhythmPreset(
    label: 'Sprint · 15/3',
    icon: Icons.flash_on_rounded,
    focus: 15,
    shortBreak: 3,
    longBreak: 10,
    interval: 4,
  ),
];

class PomodoroSettingsSheet extends StatelessWidget {
  const PomodoroSettingsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showGlassSheet<void>(
      context: context,
      builder: (_) => const PomodoroSettingsSheet(),
    );
  }

  static bool _isDefault(PomodoroSettings s) {
    const d = PomodoroSettings();
    return s.focusDuration == d.focusDuration &&
        s.shortBreakDuration == d.shortBreakDuration &&
        s.longBreakDuration == d.longBreakDuration &&
        s.longBreakInterval == d.longBreakInterval &&
        s.countUp == d.countUp &&
        s.autoStartBreaks == d.autoStartBreaks &&
        s.autoStartFocus == d.autoStartFocus &&
        s.soundNotification == d.soundNotification &&
        s.progressNotificationEnabled == d.progressNotificationEnabled &&
        s.notificationProgressMode == d.notificationProgressMode;
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PomodoroProvider>();
    final settings = provider.settings;
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final isDefault = _isDefault(settings);

    final listSurface =
        colorScheme.surfaceContainerLowest.withValues(alpha: 0.48);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Expressive pill drag handle
        Center(
          child: Container(
            margin: const EdgeInsets.only(top: 12, bottom: 6),
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.36),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),

        // Header with live cycle summary
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 16, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pomodoro Settings',
                      style: textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    AnimatedSwitcher(
                      duration: M3MotionDuration.short4,
                      switchInCurve: M3MotionEasing.emphasizedDecelerate,
                      switchOutCurve: M3MotionEasing.emphasizedAccelerate,
                      child: Text(
                        '${settings.focusDuration}m focus · '
                        '${settings.shortBreakDuration}m break · '
                        '${settings.longBreakDuration}m long every ${settings.longBreakInterval}',
                        key: ValueKey(
                          '${settings.focusDuration}-${settings.shortBreakDuration}-'
                          '${settings.longBreakDuration}-${settings.longBreakInterval}',
                        ),
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              GlassButton.icon(
                icon: const Icon(Icons.close_rounded),
                iconButtonWidth: M3EIconButtonWidth.wide,
                iconButtonVariant: M3EIconButtonVariant.standard,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),

        // Scrollable Settings Content
        Flexible(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              // ─── 1. Quick Rhythm Presets ───
              const _SectionLabel(label: 'Quick Presets'),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < _presets.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      _PresetChip(
                        preset: _presets[i],
                        selected: _presets[i].matches(settings),
                        onTap: () {
                          ZetaHaptics.selection();
                          provider.updateSettings(
                            settings.copyWith(
                              focusDuration: _presets[i].focus,
                              shortBreakDuration: _presets[i].shortBreak,
                              longBreakDuration: _presets[i].longBreak,
                              longBreakInterval: _presets[i].interval,
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // ─── 2. Cycle Durations ───
              const _SectionLabel(label: 'Cycle Durations'),
              const SizedBox(height: 10),
              M3EList(
                color: listSurface,
                itemCount: 4,
                itemBuilder: (context, index) => switch (index) {
                  0 => SettingsSliderTile(
                      icon: Icons.psychology_rounded,
                      title: 'Focus Duration',
                      currentLabel: '${settings.focusDuration}m',
                      value: settings.focusDuration.toDouble(),
                      min: 5,
                      max: 90,
                      divisions: 17,
                      label: '${settings.focusDuration}m',
                      onChanged: (val) => provider.updateSettings(
                        settings.copyWith(focusDuration: val),
                      ),
                    ),
                  1 => SettingsSliderTile(
                      icon: Icons.coffee_rounded,
                      title: 'Short Break',
                      currentLabel: '${settings.shortBreakDuration}m',
                      value: settings.shortBreakDuration.toDouble(),
                      min: 1,
                      max: 30,
                      divisions: 29,
                      label: '${settings.shortBreakDuration}m',
                      onChanged: (val) => provider.updateSettings(
                        settings.copyWith(shortBreakDuration: val),
                      ),
                    ),
                  2 => SettingsSliderTile(
                      icon: Icons.hotel_rounded,
                      title: 'Long Break',
                      currentLabel: '${settings.longBreakDuration}m',
                      value: settings.longBreakDuration.toDouble(),
                      min: 5,
                      max: 60,
                      divisions: 11,
                      label: '${settings.longBreakDuration}m',
                      onChanged: (val) => provider.updateSettings(
                        settings.copyWith(longBreakDuration: val),
                      ),
                    ),
                  _ => SettingsSliderTile(
                      icon: Icons.repeat_rounded,
                      title: 'Long Break Interval',
                      currentLabel: '${settings.longBreakInterval} cycles',
                      value: settings.longBreakInterval.toDouble(),
                      min: 1,
                      max: 10,
                      divisions: 9,
                      label: '${settings.longBreakInterval} cycles',
                      onChanged: (val) => provider.updateSettings(
                        settings.copyWith(longBreakInterval: val),
                      ),
                    ),
                },
              ),

              const SizedBox(height: 24),

              // ─── 3. Behavior & Alerts ───
              const _SectionLabel(label: 'Behavior & Alerts'),
              const SizedBox(height: 10),
              M3EList(
                color: listSurface,
                itemCount: 4,
                itemBuilder: (context, index) => switch (index) {
                  0 => SettingsSwitchTile(
                      icon: Icons.timer_outlined,
                      title: 'Count up timer',
                      subtitle: 'Track elapsed time instead of counting down',
                      value: settings.countUp,
                      selectedIcon: const Icon(Icons.arrow_upward_rounded),
                      unselectedIcon: const Icon(Icons.arrow_downward_rounded),
                      onChanged: (val) {
                        ZetaHaptics.light();
                        provider.updateSettings(settings.copyWith(countUp: val));
                      },
                    ),
                  1 => SettingsSwitchTile(
                      icon: Icons.play_arrow_rounded,
                      title: 'Auto-start breaks',
                      subtitle: 'Begin break automatically after focus finishes',
                      value: settings.autoStartBreaks,
                      selectedIcon: const Icon(Icons.check_rounded),
                      unselectedIcon: const Icon(Icons.close_rounded),
                      onChanged: (val) {
                        ZetaHaptics.light();
                        provider.updateSettings(
                          settings.copyWith(autoStartBreaks: val),
                        );
                      },
                    ),
                  2 => SettingsSwitchTile(
                      icon: Icons.fast_forward_rounded,
                      title: 'Auto-start focus',
                      subtitle: 'Begin focus automatically after break finishes',
                      value: settings.autoStartFocus,
                      selectedIcon: const Icon(Icons.check_rounded),
                      unselectedIcon: const Icon(Icons.close_rounded),
                      onChanged: (val) {
                        ZetaHaptics.light();
                        provider.updateSettings(
                          settings.copyWith(autoStartFocus: val),
                        );
                      },
                    ),
                  _ => SettingsSwitchTile(
                      icon: Icons.volume_up_rounded,
                      title: 'Sound alerts',
                      subtitle: 'Play chime and vibrate when a session ends',
                      value: settings.soundNotification,
                      selectedIcon: const Icon(Icons.volume_up_rounded),
                      unselectedIcon: const Icon(Icons.volume_off_rounded),
                      onChanged: (val) {
                        ZetaHaptics.light();
                        provider.updateSettings(
                          settings.copyWith(soundNotification: val),
                        );
                      },
                    ),
                },
              ),

              const SizedBox(height: 12),
              M3EList(
                color: colorScheme.surfaceContainerLowest,
                gap: 3,
                itemCount: settings.progressNotificationEnabled ? 2 : 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return SettingsSwitchTile(
                      icon: Icons.notifications_active_rounded,
                      title: 'Progress notification',
                      subtitle:
                          'Show live progress bar in Android notifications',
                      value: settings.progressNotificationEnabled,
                      selectedIcon: const Icon(Icons.check_rounded),
                      unselectedIcon: const Icon(Icons.close_rounded),
                      onChanged: (val) {
                        ZetaHaptics.light();
                        provider.updateSettings(
                          settings.copyWith(progressNotificationEnabled: val),
                        );
                      },
                    );
                  }
                  final modeIndex =
                      settings.notificationProgressMode ==
                              PomodoroNotificationProgressMode.queue
                          ? 1
                          : 0;
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.linear_scale_rounded,
                              size: 22,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Notification progress style',
                                    style: textTheme.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    modeIndex == 0
                                        ? 'Track current session elapsed time'
                                        : 'Track full Pomodoro queue segments',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: M3EButtonGroup(
                            type: M3EButtonGroupType.connected,
                            size: M3EButtonSize.sm,
                            selectedIndex: modeIndex,
                            onSelectedIndexChanged: (idx) {
                              if (idx == null) return;
                              ZetaHaptics.selection();
                              provider.updateSettings(
                                settings.copyWith(
                                  notificationProgressMode: idx == 1
                                      ? PomodoroNotificationProgressMode.queue
                                      : PomodoroNotificationProgressMode.session,
                                ),
                              );
                            },
                            actions: const [
                              M3EButtonGroupAction(
                                icon: Icon(Icons.timelapse_rounded, size: 18),
                                label: Text('Current session'),
                              ),
                              M3EButtonGroupAction(
                                icon: Icon(Icons.view_week_rounded, size: 18),
                                label: Text('Full queue'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

              // ─── 4. Reset to Defaults (animated visibility) ───
              AnimatedSize(
                duration: M3MotionDuration.medium1,
                curve: M3MotionEasing.emphasized,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: M3MotionDuration.medium1,
                  switchInCurve: M3MotionEasing.emphasizedDecelerate,
                  switchOutCurve: M3MotionEasing.emphasizedAccelerate,
                  child: isDefault
                      ? const SizedBox.shrink()
                      : Padding(
                          key: const ValueKey('reset_button'),
                          padding: const EdgeInsets.only(top: 20),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: M3EButton(
                              size: M3EButtonSize.sm,
                              style: M3EButtonStyle.tonal,
                              icon: Icon(
                                Icons.restore_rounded,
                                size: 18,
                                color: colorScheme.onSecondaryContainer,
                              ),
                              onPressed: () {
                                ZetaHaptics.medium();
                                provider.resetToDefaultSettings();
                              },
                              label: Text(
                                'Reset to Defaults',
                                style: textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;

  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: context.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: 0.2,
        color: context.colorScheme.primary,
      ),
    );
  }
}

class _PresetChip extends StatelessWidget {
  final _RhythmPreset preset;
  final bool selected;
  final VoidCallback onTap;

  const _PresetChip({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final bgColor = selected
        ? colorScheme.primaryContainer
        : colorScheme.surfaceContainerLowest.withValues(alpha: 0.55);
    final fgColor = selected
        ? colorScheme.onPrimaryContainer
        : colorScheme.onSurfaceVariant;
    final borderRadius = BorderRadius.circular(selected ? 12 : 20);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: borderRadius,
        child: AnimatedContainer(
          duration: M3MotionDuration.medium1,
          curve: M3MotionEasing.emphasized,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: borderRadius,
            border: selected
                ? null
                : Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.35),
                  ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(preset.icon, size: 16, color: fgColor),
              const SizedBox(width: 6),
              Text(
                preset.label,
                style: textTheme.labelLarge?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: fgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
