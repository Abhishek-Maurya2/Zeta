import 'package:zeta/core/core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:provider/provider.dart';

import '../../../providers/pomodoro_provider.dart';
import '../../../theme/breakpoints.dart';
import '../../../utils/haptics.dart';

/// Control buttons for Pomodoro timer (Play/Pause, Reset, Skip).
class PomodoroTimerControls extends StatelessWidget {
  const PomodoroTimerControls({super.key});

  @override
  Widget build(BuildContext context) {
    final isRunning = context.select<PomodoroProvider, bool>((p) => p.isRunning);
    final provider = context.read<PomodoroProvider>();
    final colorScheme = context.colorScheme;
    final isCompact = ZetaWindowSizeClass.of(context).isCompact;
    final buttonHeight = isCompact ? 88.0 : 96.0;

    return SizedBox(
      height: buttonHeight,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: M3EButtonGroup(
          type: M3EButtonGroupType.standard,
          style: M3EButtonStyle.tonal,
          size: M3EButtonSize.custom(
            height: buttonHeight,
            hPadding: 48,
            iconSize: 32,
            iconGap: 10,
          ),
          shape: M3EButtonShape.round,
          selectedIndex: isRunning ? 0 : null,
          onSelectedIndexChanged: (int? index) {
            ZetaHaptics.medium();
            switch (index) {
              case null:
              case 0:
                provider.toggleTimer();
              case 1:
                provider.resetTimer();
              case 2:
                provider.skipSession();
            }
          },
          actions: [
            M3EButtonGroupAction(
              minWidth: isCompact ? 120 :140,
              tooltip: isRunning ? 'Pause' : 'Start',
              icon: const Icon(
                Icons.play_arrow_rounded,
                fontWeight: FontWeight.bold,
                size: 35,
              ),
              selectedIcon: const Icon(
                Icons.pause_rounded,
                fontWeight: FontWeight.bold,
                size: 35,
              ),
              decoration: M3EButtonDecoration.styleFrom(
                backgroundColor: colorScheme.primaryContainer,
                foregroundColor: colorScheme.onPrimaryContainer,
              ),
            ),
            M3EButtonGroupAction(
              tooltip: 'Reset',
              icon: const Icon(
                Icons.restart_alt_rounded,
                fontWeight: FontWeight.bold,
                size: 35,
              ),
              minWidth: isCompact ? 90 : 96,
              decoration: M3EButtonDecoration.styleFrom(
                backgroundColor: colorScheme.secondaryContainer,
                foregroundColor: colorScheme.onSecondaryContainer,
              ),
            ),
            M3EButtonGroupAction(
              tooltip: 'Skip',
              icon: const Icon(
                Icons.skip_next_rounded,
                fontWeight: FontWeight.bold,
                size: 35,
              ),
              minWidth: 66,
              decoration: M3EButtonDecoration.styleFrom(
                backgroundColor: colorScheme.tertiaryContainer,
                foregroundColor: colorScheme.onTertiaryContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
