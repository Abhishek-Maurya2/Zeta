import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:zeta/core/core.dart';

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
      !s.skipBreaks &&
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
        s.skipBreaks == d.skipBreaks &&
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
    final cardSurface = colorScheme.surfaceContainerLow;

    final summaryText = settings.skipBreaks
        ? '${settings.focusDuration}m focus · Breaks skipped'
        : '${settings.focusDuration}m focus · '
              '${settings.shortBreakDuration}m break · '
              '${settings.longBreakDuration}m long every '
              '${settings.longBreakInterval}';

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // M3 Drag Handle (32dp x 4dp)
          ExcludeSemantics(
            child: Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 4),
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),

          // Header with title, live cycle summary, reset, and close affordances
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Pomodoro Settings',
                          style: textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      AnimatedSwitcher(
                        duration: M3MotionDuration.short4,
                        switchInCurve: M3MotionEasing.emphasizedDecelerate,
                        switchOutCurve: M3MotionEasing.emphasizedAccelerate,
                        child: Text(
                          summaryText,
                          key: ValueKey(summaryText),
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedSwitcher(
                  duration: M3MotionDuration.short4,
                  switchInCurve: M3MotionEasing.emphasizedDecelerate,
                  switchOutCurve: M3MotionEasing.emphasizedAccelerate,
                  child: isDefault
                      ? const SizedBox.shrink()
                      : IconButton.filledTonal(
                          key: const ValueKey('header_reset_button'),
                          tooltip: 'Reset to defaults',
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          icon: const Icon(Icons.restore_rounded),
                          onPressed: () {
                            ZetaHaptics.medium();
                            provider.resetToDefaultSettings();
                          },
                        ),
                ),
                IconButton(
                  tooltip: 'Close settings',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          // Scrollable Settings Content
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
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
                                  skipBreaks: false,
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ─── 2. Timer Mode (Count Down vs Count Up) ───
                  const _SectionLabel(label: 'Timer Mode'),
                  const SizedBox(height: 10),
                  _SectionCard(
                    color: cardSurface,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                settings.countUp
                                    ? Icons.arrow_upward_rounded
                                    : Icons.arrow_downward_rounded,
                                size: 22,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Counting direction',
                                      style: textTheme.bodyLarge?.copyWith(
                                        fontWeight: FontWeight.w600,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      settings.countUp
                                          ? 'Count up from 00:00 to track elapsed time'
                                          : 'Count down from your session duration',
                                      style: textTheme.bodySmall?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<bool>(
                              showSelectedIcon: false,
                              style: SegmentedButton.styleFrom(
                                minimumSize: const Size(0, 48),
                              ),
                              segments: const [
                                ButtonSegment<bool>(
                                  value: false,
                                  icon: Icon(Icons.arrow_downward_rounded),
                                  label: Text('Count Down'),
                                ),
                                ButtonSegment<bool>(
                                  value: true,
                                  icon: Icon(Icons.arrow_upward_rounded),
                                  label: Text('Count Up'),
                                ),
                              ],
                              selected: {settings.countUp},
                              onSelectionChanged: (selection) {
                                final next = selection.first;
                                if (next == settings.countUp) return;
                                ZetaHaptics.selection();
                                provider.updateSettings(
                                  settings.copyWith(countUp: next),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ─── 3. Cycle Durations ───
                  const _SectionLabel(label: 'Cycle Durations'),
                  const SizedBox(height: 10),
                  M3EList(
                    color: cardSurface,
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

                  // ─── 4. Flow & Automation ───
                  const _SectionLabel(label: 'Flow & Automation'),
                  const SizedBox(height: 10),
                  M3EList(
                    color: cardSurface,
                    itemCount: 3,
                    itemBuilder: (context, index) => switch (index) {
                      0 => SettingsSwitchTile(
                          icon: Icons.skip_next_rounded,
                          title: 'Skip breaks',
                          subtitle: 'Run focus sessions back-to-back',
                          value: settings.skipBreaks,
                          selectedIcon: const Icon(Icons.check_rounded),
                          unselectedIcon: const Icon(Icons.close_rounded),
                          onChanged: (val) {
                            ZetaHaptics.light();
                            provider.updateSettings(
                              settings.copyWith(skipBreaks: val),
                            );
                          },
                        ),
                      1 => SettingsSwitchTile(
                          icon: Icons.play_arrow_rounded,
                          title: 'Auto-start breaks',
                          subtitle: settings.skipBreaks
                              ? 'Disabled while breaks are skipped'
                              : 'Begin break automatically after focus finishes',
                          enabled: !settings.skipBreaks,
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
                      _ => SettingsSwitchTile(
                          icon: Icons.fast_forward_rounded,
                          title: 'Auto-start focus',
                          subtitle:
                              'Begin focus automatically after break finishes',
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
                    },
                  ),

                  const SizedBox(height: 24),

                  // ─── 5. Sound & Notifications ───
                  const _SectionLabel(label: 'Sound & Notifications'),
                  const SizedBox(height: 10),
                  M3EList(
                    color: cardSurface,
                    itemCount: settings.progressNotificationEnabled ? 3 : 2,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return SettingsSwitchTile(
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
                        );
                      }
                      if (index == 1) {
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
                              settings.copyWith(
                                progressNotificationEnabled: val,
                              ),
                            );
                          },
                        );
                      }
                      final isQueue = settings.notificationProgressMode ==
                          PomodoroNotificationProgressMode.queue;
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.linear_scale_rounded,
                                  size: 20,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Notification progress style',
                                        style: textTheme.bodyMedium?.copyWith(
                                          fontWeight: FontWeight.w600,
                                          color: colorScheme.onSurface,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        isQueue
                                            ? 'Track full Pomodoro queue segments'
                                            : 'Track current session elapsed time',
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
                            SizedBox(
                              width: double.infinity,
                              child:
                                  SegmentedButton<PomodoroNotificationProgressMode>(
                                showSelectedIcon: false,
                                style: SegmentedButton.styleFrom(
                                  minimumSize: const Size(0, 48),
                                ),
                                segments: const [
                                  ButtonSegment<PomodoroNotificationProgressMode>(
                                    value:
                                        PomodoroNotificationProgressMode.session,
                                    icon: Icon(Icons.timelapse_rounded),
                                    label: Text('Current session'),
                                  ),
                                  ButtonSegment<PomodoroNotificationProgressMode>(
                                    value:
                                        PomodoroNotificationProgressMode.queue,
                                    icon: Icon(Icons.view_week_rounded),
                                    label: Text('Full queue'),
                                  ),
                                ],
                                selected: {settings.notificationProgressMode},
                                onSelectionChanged: (selection) {
                                  final next = selection.first;
                                  if (next ==
                                      settings.notificationProgressMode) {
                                    return;
                                  }
                                  ZetaHaptics.selection();
                                  provider.updateSettings(
                                    settings.copyWith(
                                      notificationProgressMode: next,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String label;

  const _SectionLabel({required this.label});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        label,
        style: context.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: context.colorScheme.primary,
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final Color color;
  final Widget child;

  const _SectionCard({
    required this.color,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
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
        : colorScheme.surfaceContainerLow;
    final fgColor = selected
        ? colorScheme.onPrimaryContainer
        : colorScheme.onSurfaceVariant;
    final borderRadius = BorderRadius.circular(selected ? 12 : 20);

    return Semantics(
      button: true,
      selected: selected,
      label: preset.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: borderRadius,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: AnimatedContainer(
              duration: M3MotionDuration.medium1,
              curve: M3MotionEasing.emphasized,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: borderRadius,
                border: selected
                    ? Border.all(
                        color: colorScheme.primary.withValues(alpha: 0.4),
                      )
                    : Border.all(
                        color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                      ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    selected ? Icons.check_rounded : preset.icon,
                    size: 18,
                    color: fgColor,
                  ),
                  const SizedBox(width: 8),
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
        ),
      ),
    );
  }
}
