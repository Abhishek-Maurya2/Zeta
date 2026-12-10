import 'package:flutter_svg/flutter_svg.dart';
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

enum _DurationField { focus, shortBreak, longBreak }

class PomodoroSettingsSheet extends StatefulWidget {
  const PomodoroSettingsSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showGlassSheet<void>(
      context: context,
      maxWidth: 580,
      builder: (_) => const PomodoroSettingsSheet(),
    );
  }

  @override
  State<PomodoroSettingsSheet> createState() => _PomodoroSettingsSheetState();
}

class _PomodoroSettingsSheetState extends State<PomodoroSettingsSheet> {
  _DurationField? _activeDurationField;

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

  static String _hex(Color c) =>
      '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

  void _toggleDurationField(_DurationField field) {
    ZetaHaptics.selection();
    setState(() {
      _activeDurationField = _activeDurationField == field ? null : field;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PomodoroProvider>();
    final settings = provider.settings;
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final isDefault = _isDefault(settings);

    final segmentColor = colorScheme.surfaceContainerLowest.withValues(
      alpha: 0.45,
    );
    final selectedSegmentColor = colorScheme.primaryContainer.withValues(
      alpha: 0.55,
    );
    final segmentBorder = BorderSide(
      color: colorScheme.outlineVariant.withValues(alpha: 0.14),
      width: 1,
    );

    final flowItems = <Widget>[
      SettingsSwitchTile(
        icon: Icons.autorenew_rounded,
        title: 'Auto-start breaks',
        subtitle: settings.skipBreaks
            ? 'Disabled while breaks are skipped'
            : 'Start break timer automatically after focus',
        value: settings.autoStartBreaks,
        enabled: !settings.skipBreaks,
        onChanged: (v) =>
            provider.updateSettings(settings.copyWith(autoStartBreaks: v)),
      ),
      SettingsSwitchTile(
        icon: Icons.play_circle_outline_rounded,
        title: 'Auto-start focus',
        subtitle: 'Start next focus timer after a break ends',
        value: settings.autoStartFocus,
        onChanged: (v) =>
            provider.updateSettings(settings.copyWith(autoStartFocus: v)),
      ),
      SettingsSwitchTile(
        icon: Icons.fast_forward_rounded,
        title: 'Skip breaks',
        subtitle: 'Run focus sessions back-to-back',
        value: settings.skipBreaks,
        onChanged: (v) =>
            provider.updateSettings(settings.copyWith(skipBreaks: v)),
      ),
      M3EListItem(
        leading: Icon(
          Icons.timer_rounded,
          size: 20,
          color: colorScheme.onSurfaceVariant,
        ),
        headline: 'Timer mode',
        supportingText: settings.countUp
            ? 'Count up from 00:00'
            : 'Count down to 00:00',
        trailing: M3EButtonGroup(
          type: M3EButtonGroupType.connected,
          style: M3EButtonStyle.tonal,
          size: M3EButtonSize.sm,
          shape: M3EButtonShape.round,
          selectedIndex: settings.countUp ? 1 : 0,
          onSelectedIndexChanged: (idx) {
            if (idx == null) return;
            ZetaHaptics.selection();
            provider.updateSettings(settings.copyWith(countUp: idx == 1));
          },
          actions: const [
            M3EButtonGroupAction(label: Text('Down')),
            M3EButtonGroupAction(label: Text('Up')),
          ],
        ),
      ),
    ];

    final notificationItems = <Widget>[
      SettingsSwitchTile(
        icon: Icons.notifications_active_outlined,
        title: 'Sound alerts',
        subtitle: 'Play chime and vibrate when a session ends',
        value: settings.soundNotification,
        onChanged: (v) =>
            provider.updateSettings(settings.copyWith(soundNotification: v)),
      ),
      SettingsSwitchTile(
        icon: Icons.view_stream_rounded,
        title: 'Progress notification',
        subtitle: 'Show live timer progress in notifications',
        value: settings.progressNotificationEnabled,
        onChanged: (v) => provider.updateSettings(
          settings.copyWith(progressNotificationEnabled: v),
        ),
      ),
    ];

    final isSessionProgress =
        settings.notificationProgressMode ==
        PomodoroNotificationProgressMode.session;

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          ExcludeSemantics(
            child: Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 6),
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.60),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),

          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top 3 Connected Duration Tiles (Focus | Short break | Long break)
                  Row(
                    children: [
                      Expanded(
                        child: _DurationTile(
                          label: 'Focus',
                          minutes: settings.focusDuration,
                          selected:
                              _activeDurationField == _DurationField.focus,
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(20),
                            right: Radius.circular(6),
                          ),
                          backgroundColor:
                              _activeDurationField == _DurationField.focus
                              ? selectedSegmentColor
                              : segmentColor,
                          border: segmentBorder,
                          onTap: () =>
                              _toggleDurationField(_DurationField.focus),
                        ),
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: _DurationTile(
                          label: 'Short break',
                          minutes: settings.shortBreakDuration,
                          dimmed: settings.skipBreaks,
                          selected:
                              _activeDurationField ==
                              _DurationField.shortBreak,
                          borderRadius: BorderRadius.circular(6),
                          backgroundColor:
                              _activeDurationField ==
                                  _DurationField.shortBreak
                              ? selectedSegmentColor
                              : segmentColor,
                          border: segmentBorder,
                          onTap: () =>
                              _toggleDurationField(_DurationField.shortBreak),
                        ),
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: _DurationTile(
                          label: 'Long break',
                          minutes: settings.longBreakDuration,
                          dimmed: settings.skipBreaks,
                          selected:
                              _activeDurationField == _DurationField.longBreak,
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(6),
                            right: Radius.circular(20),
                          ),
                          backgroundColor:
                              _activeDurationField == _DurationField.longBreak
                              ? selectedSegmentColor
                              : segmentColor,
                          border: segmentBorder,
                          onTap: () =>
                              _toggleDurationField(_DurationField.longBreak),
                        ),
                      ),
                    ],
                  ),

                  // Expandable inline slider when one of the 3 top tiles is tapped
                  AnimatedSize(
                    duration: M3MotionDuration.medium1,
                    curve: M3MotionEasing.emphasizedDecelerate,
                    child: _activeDurationField == null
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: M3EList(
                              color: segmentColor,
                              border: segmentBorder,
                              outerRadius: 20,
                              innerRadius: 6,
                              gap: 3,
                              itemCount: 1,
                              itemBuilder: (context, index) =>
                                  _buildActiveDurationSlider(
                                    settings,
                                    provider,
                                  ),
                            ),
                          ),
                  ),

                  const SizedBox(height: 14),

                  // Session length card
                  if (!settings.skipBreaks) ...[
                    Container(
                      decoration: BoxDecoration(
                        color: segmentColor,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.fromBorderSide(segmentBorder),
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.timelapse_rounded,
                                size: 22,
                                color: colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Session length',
                                      style: textTheme.bodyLarge?.copyWith(
                                        fontWeight: FontWeight.w500,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                    Text(
                                      'Focus intervals in one session: ${settings.longBreakInterval}',
                                      style: textTheme.bodySmall?.copyWith(
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          M3ESlider(
                            value: settings.longBreakInterval.toDouble().clamp(
                              2,
                              8,
                            ),
                            min: 2,
                            max: 8,
                            divisions: 6,
                            label: '${settings.longBreakInterval} intervals',
                            onChanged: (v) => provider.updateSettings(
                              settings.copyWith(longBreakInterval: v.round()),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Flow & Automation segmented list
                  M3EList(
                    color: segmentColor,
                    border: segmentBorder,
                    outerRadius: 20,
                    innerRadius: 6,
                    gap: 3,
                    itemCount: flowItems.length,
                    itemBuilder: (context, index) => flowItems[index],
                  ),
                  const SizedBox(height: 14),

                  // Sound & Notification segmented list
                  M3EList(
                    color: segmentColor,
                    border: segmentBorder,
                    outerRadius: 20,
                    innerRadius: 6,
                    gap: 3,
                    itemCount: notificationItems.length,
                    itemBuilder: (context, index) => notificationItems[index],
                  ),

                  // Progress style connected boxes (same design as top duration tiles)
                  if (settings.progressNotificationEnabled) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _ProgressModeTile(
                            label: 'Current session',
                            selected: isSessionProgress,
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(20),
                              right: Radius.circular(6),
                            ),
                            backgroundColor: isSessionProgress
                                ? selectedSegmentColor
                                : segmentColor,
                            border: segmentBorder,
                            svgData: _buildSessionProgressSvg(colorScheme),
                            onTap: () {
                              ZetaHaptics.selection();
                              provider.updateSettings(
                                settings.copyWith(
                                  notificationProgressMode:
                                      PomodoroNotificationProgressMode.session,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: _ProgressModeTile(
                            label: 'Full queue',
                            selected: !isSessionProgress,
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(6),
                              right: Radius.circular(20),
                            ),
                            backgroundColor: !isSessionProgress
                                ? selectedSegmentColor
                                : segmentColor,
                            border: segmentBorder,
                            svgData: _buildQueueProgressSvg(colorScheme),
                            onTap: () {
                              ZetaHaptics.selection();
                              provider.updateSettings(
                                settings.copyWith(
                                  notificationProgressMode:
                                      PomodoroNotificationProgressMode.queue,
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],

                  if (!isDefault) ...[
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerRight,
                      child: GlassButton(
                        size: M3EButtonSize.md,
                        backgroundColor: segmentColor,
                        borderColor: colorScheme.outlineVariant.withValues(
                          alpha: 0.14,
                        ),
                        icon: Icon(
                          Icons.restore_rounded,
                          size: 18,
                          color: colorScheme.primary,
                        ),
                        onPressed: () {
                          ZetaHaptics.medium();
                          provider.resetToDefaultSettings();
                        },
                        child: const Text('Reset to defaults'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _buildSessionProgressSvg(ColorScheme colorScheme) {
    final primary = _hex(colorScheme.primary);
    final onPrimary = _hex(colorScheme.onPrimary);
    final variant = _hex(colorScheme.onSurfaceVariant);

    return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 132 48" fill="none">
  <!-- Header lines -->
  <circle cx="14" cy="14" r="5" fill="$primary" fill-opacity="0.22"/>
  <circle cx="14" cy="14" r="2.2" fill="$primary"/>
  <rect x="24" y="11" width="44" height="4.5" rx="2.25" fill="$variant" fill-opacity="0.45"/>
  <rect x="96" y="11.5" width="24" height="3.5" rx="1.75" fill="$variant" fill-opacity="0.22"/>

  <!-- Single continuous session track + active progress -->
  <rect x="12" y="31" width="108" height="6" rx="3" fill="$variant" fill-opacity="0.24"/>
  <rect x="12" y="31" width="66" height="6" rx="3" fill="$primary"/>
  <circle cx="78" cy="34" r="5" fill="$primary"/>
  <circle cx="78" cy="34" r="2" fill="$onPrimary"/>
</svg>
''';
  }

  String _buildQueueProgressSvg(ColorScheme colorScheme) {
    final primary = _hex(colorScheme.primary);
    final onPrimary = _hex(colorScheme.onPrimary);
    final secondary = _hex(colorScheme.tertiary);
    final variant = _hex(colorScheme.onSurfaceVariant);

    return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 132 48" fill="none">
  <!-- Header lines -->
  <circle cx="14" cy="14" r="5" fill="$primary" fill-opacity="0.22"/>
  <circle cx="14" cy="14" r="2.2" fill="$primary"/>
  <rect x="24" y="11" width="52" height="4.5" rx="2.25" fill="$variant" fill-opacity="0.45"/>
  <rect x="96" y="11.5" width="24" height="3.5" rx="1.75" fill="$variant" fill-opacity="0.22"/>

  <!-- Multi-segment Android ProgressStyle queue bar -->
  <!-- Focus 1 (done) -->
  <rect x="12" y="31" width="24" height="6" rx="3" fill="$primary"/>
  <!-- Short break 1 (done) -->
  <rect x="39" y="31" width="10" height="6" rx="3" fill="$secondary"/>
  <!-- Focus 2 (in progress) -->
  <rect x="52" y="31" width="26" height="6" rx="3" fill="$variant" fill-opacity="0.24"/>
  <rect x="52" y="31" width="15" height="6" rx="3" fill="$primary"/>
  <!-- Short break 2 (upcoming) -->
  <rect x="81" y="31" width="10" height="6" rx="3" fill="$variant" fill-opacity="0.24"/>
  <!-- Long break (upcoming) -->
  <rect x="94" y="31" width="26" height="6" rx="3" fill="$variant" fill-opacity="0.24"/>

  <!-- Segment junction dots + current tracker -->
  <circle cx="37.5" cy="34" r="1.5" fill="$onPrimary"/>
  <circle cx="50.5" cy="34" r="1.5" fill="$onPrimary"/>
  <circle cx="67" cy="34" r="5" fill="$primary"/>
  <circle cx="67" cy="34" r="2" fill="$onPrimary"/>
</svg>
''';
  }

  Widget _buildActiveDurationSlider(
    PomodoroSettings settings,
    PomodoroProvider provider,
  ) {
    return switch (_activeDurationField!) {
      _DurationField.focus => SettingsSliderTile(
        icon: Icons.timelapse_rounded,
        title: 'Focus Duration',
        value: settings.focusDuration.toDouble(),
        min: 5,
        max: 90,
        divisions: 17,
        label: '${settings.focusDuration}m',
        currentLabel: '${settings.focusDuration} min',
        onChanged: (v) =>
            provider.updateSettings(settings.copyWith(focusDuration: v.round())),
      ),
      _DurationField.shortBreak => SettingsSliderTile(
        icon: Icons.coffee_rounded,
        title: 'Short Break',
        value: settings.shortBreakDuration.toDouble(),
        min: 1,
        max: 30,
        divisions: 29,
        label: '${settings.shortBreakDuration}m',
        currentLabel: '${settings.shortBreakDuration} min',
        onChanged: (v) => provider.updateSettings(
          settings.copyWith(shortBreakDuration: v.round()),
        ),
      ),
      _DurationField.longBreak => SettingsSliderTile(
        icon: Icons.weekend_rounded,
        title: 'Long Break',
        value: settings.longBreakDuration.toDouble(),
        min: 5,
        max: 60,
        divisions: 11,
        label: '${settings.longBreakDuration}m',
        currentLabel: '${settings.longBreakDuration} min',
        onChanged: (v) => provider.updateSettings(
          settings.copyWith(longBreakDuration: v.round()),
        ),
      ),
    };
  }
}

class _DurationTile extends StatelessWidget {
  final String label;
  final int minutes;
  final bool selected;
  final bool dimmed;
  final BorderRadius borderRadius;
  final Color backgroundColor;
  final BorderSide border;
  final VoidCallback onTap;

  const _DurationTile({
    required this.label,
    required this.minutes,
    required this.selected,
    this.dimmed = false,
    required this.borderRadius,
    required this.backgroundColor,
    required this.border,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final alpha = dimmed ? 0.42 : 1.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelLarge?.copyWith(
            color: (selected ? colorScheme.primary : colorScheme.onSurface)
                .withValues(alpha: alpha),
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: backgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: borderRadius,
            side: selected
                ? BorderSide(
                    color: colorScheme.primary.withValues(alpha: 0.45),
                    width: 1.5,
                  )
                : border,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: 82,
              alignment: Alignment.center,
              child: Text(
                '$minutes',
                style: textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: (selected
                          ? colorScheme.onPrimaryContainer
                          : colorScheme.onSurface)
                      .withValues(alpha: alpha),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProgressModeTile extends StatelessWidget {
  final String label;
  final bool selected;
  final BorderRadius borderRadius;
  final Color backgroundColor;
  final BorderSide border;
  final String svgData;
  final VoidCallback onTap;

  const _ProgressModeTile({
    required this.label,
    required this.selected,
    required this.borderRadius,
    required this.backgroundColor,
    required this.border,
    required this.svgData,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelLarge?.copyWith(
            color: selected ? colorScheme.primary : colorScheme.onSurface,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: backgroundColor,
          shape: RoundedRectangleBorder(
            borderRadius: borderRadius,
            side: selected
                ? BorderSide(
                    color: colorScheme.primary.withValues(alpha: 0.45),
                    width: 1.5,
                  )
                : border,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: 76,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              alignment: Alignment.center,
              child: SvgPicture.string(
                svgData,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
