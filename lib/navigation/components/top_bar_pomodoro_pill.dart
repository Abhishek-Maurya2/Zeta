import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:zeta/core/core.dart';

import '../../components/m3e_interactive_surface.dart';
import '../../models/pomodoro.dart';
import '../../providers/navigation_provider.dart';
import '../../providers/pomodoro_provider.dart';
import '../../theme/breakpoints.dart';
import '../../theme/motion_tokens.dart';
import '../../utils/haptics.dart';

/// App bar pill shown next to the profile avatar when a Pomodoro timer is
/// actively running on non-compact viewports.
///
/// Displays a standard (non-filled) spinning [M3ELoadingIndicator] on the left
/// alongside the live Pomodoro time. Hovering hides the timer content and
/// reveals Pause, Stop, and Skip action buttons following M3E design tokens.
class TopBarPomodoroPill extends StatefulWidget {
  const TopBarPomodoroPill({super.key});

  @override
  State<TopBarPomodoroPill> createState() => _TopBarPomodoroPillState();
}

class _TopBarPomodoroPillState extends State<TopBarPomodoroPill> {
  bool _isHovering = false;

  (Color background, Color foreground) _resolveColors(
    ColorScheme colorScheme,
    PomodoroMode mode,
  ) {
    return switch (mode) {
      PomodoroMode.focus => (
        colorScheme.primaryContainer,
        colorScheme.onPrimaryContainer,
      ),
      PomodoroMode.shortBreak => (
        colorScheme.tertiaryContainer,
        colorScheme.onTertiaryContainer,
      ),
      PomodoroMode.longBreak => (
        colorScheme.secondaryContainer,
        colorScheme.onSecondaryContainer,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = ZetaWindowSizeClass.of(context).isCompact;
    final hasActiveSession = context.select<PomodoroProvider, bool>(
      (p) => p.hasActiveSession,
    );

    if (isCompact || !hasActiveSession) {
      _isHovering = false;
      return const SizedBox.shrink();
    }

    final isRunning = context.select<PomodoroProvider, bool>(
      (p) => p.isRunning,
    );
    final mode = context.select<PomodoroProvider, PomodoroMode>((p) => p.mode);
    context.select<PomodoroProvider, bool>((p) => p.isCountUp);
    final pomodoroProvider = context.read<PomodoroProvider>();
    final navProvider = Provider.of<NavigationProvider?>(
      context,
      listen: false,
    );

    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final (bgColor, fgColor) = _resolveColors(colorScheme, mode);

    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovering = true),
        onExit: (_) => setState(() => _isHovering = false),
        child: Material(
          color: Colors.transparent,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: AnimatedContainer(
            duration: M3MotionDuration.short4,
            curve: M3MotionEasing.emphasizedDecelerate,
            height: 40,
            padding: EdgeInsets.symmetric(horizontal: _isHovering ? 6 : 12),
            decoration: ShapeDecoration(
              color: bgColor,
              shape: const StadiumBorder(),
            ),
            child: AnimatedSwitcher(
              duration: M3MotionDuration.short3,
              switchInCurve: M3MotionEasing.emphasizedDecelerate,
              switchOutCurve: M3MotionEasing.emphasizedAccelerate,
              child: _isHovering
                  ? _buildControls(pomodoroProvider, isRunning, fgColor)
                  : _buildTimerContent(
                      pomodoroProvider,
                      navProvider,
                      textTheme,
                      isRunning,
                      fgColor,
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimerContent(
    PomodoroProvider pomodoroProvider,
    NavigationProvider? navProvider,
    TextTheme textTheme,
    bool isRunning,
    Color fgColor,
  ) {
    return M3EInteractiveSurface(
      key: const ValueKey('pomodoro_pill_timer'),
      borderRadius: BorderRadius.circular(50),
      pressedScale: 0.95,
      stateLayerColor: fgColor,
      onTap: navProvider == null
          ? null
          : () {
              ZetaHaptics.selection();
              navProvider.setActivePage(PageId.pomodoro);
            },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isRunning)
            M3ELoadingIndicator(
              variant: M3ELoadingIndicatorVariant.defaultStyle,
              size: 24,
              color: fgColor,
            )
          else
            Icon(Icons.pause_rounded, size: 18, color: fgColor),
          const SizedBox(width: 6),
          ValueListenableBuilder<int>(
            valueListenable: pomodoroProvider.tickNotifier,
            builder: (context, _, _) {
              return Text(
                pomodoroProvider.formattedTime,
                style: textTheme.labelLarge?.copyWith(
                  color: fgColor,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  letterSpacing: 0.4,
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildControls(
    PomodoroProvider pomodoroProvider,
    bool isRunning,
    Color fgColor,
  ) {
    return Row(
      key: const ValueKey('pomodoro_pill_controls'),
      mainAxisSize: MainAxisSize.min,
      children: [
        _PillActionButton(
          buttonKey: const Key('pomodoro_pill_pause_btn'),
          icon: isRunning ? Icons.pause_rounded : Icons.play_arrow_rounded,
          tooltip: isRunning ? 'Pause' : 'Resume',
          color: fgColor,
          onPressed: () {
            ZetaHaptics.medium();
            if (isRunning) {
              pomodoroProvider.pauseTimer();
            } else {
              pomodoroProvider.startTimer();
            }
          },
        ),
        _PillActionButton(
          buttonKey: const Key('pomodoro_pill_stop_btn'),
          icon: Icons.stop_rounded,
          tooltip: 'Stop',
          color: fgColor,
          onPressed: () {
            ZetaHaptics.medium();
            pomodoroProvider.resetTimer();
          },
        ),
        _PillActionButton(
          buttonKey: const Key('pomodoro_pill_skip_btn'),
          icon: Icons.skip_next_rounded,
          tooltip: 'Skip',
          color: fgColor,
          onPressed: () {
            ZetaHaptics.medium();
            pomodoroProvider.skipSession();
          },
        ),
      ],
    );
  }
}

class _PillActionButton extends StatelessWidget {
  final Key buttonKey;
  final IconData icon;
  final String tooltip;
  final Color color;
  final VoidCallback onPressed;

  const _PillActionButton({
    required this.buttonKey,
    required this.icon,
    required this.tooltip,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return M3EIconButton(
      key: buttonKey,
      variant: M3EIconButtonVariant.standard,
      size: M3EIconButtonSize.xs,
      width: M3EIconButtonWidth.narrow,
      inflateHitTarget: false,
      tooltip: tooltip,
      icon: Icon(icon, color: color),
      onPressed: onPressed,
    );
  }
}
