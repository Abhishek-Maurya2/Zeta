import 'package:flutter/material.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

/// Reusable M3E interactive wrapper combining [M3ETappable] (expressive
/// spring press-scale, hover/focus/press tracking, keyboard activation) with
/// [M3EStateLayerOverlay] (`InkSparkle` ripple + M3E 8%/10% state layers).
///
/// Respects [MediaQuery.disableAnimationsOf] by disabling press-scale when
/// reduced motion is requested, and avoids allocating an [M3ETappable] when
/// both [onTap] and [onLongPress] are null.
class M3EInteractiveSurface extends StatelessWidget {
  const M3EInteractiveSurface({
    super.key,
    this.child,
    this.builder,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.trackHover = true,
    this.focusOverlay = true,
    this.focusable = true,
    this.pressedScale = 0.985,
    this.stateLayerColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.hoveredBorderRadius,
    this.pressedBorderRadius,
    this.mouseCursor,
    this.semanticLabel,
    this.semanticButton = true,
    this.excludeSemantics = false,
    this.keepInteractiveWrapper = false,
  }) : assert(
         child != null || builder != null,
         'Either child or builder must be provided.',
       );

  final Widget? child;
  final Widget Function(
    BuildContext context,
    M3EInteractionState state,
    BorderRadius effectiveRadius,
  )?
  builder;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;
  final bool trackHover;
  final bool focusOverlay;
  final bool focusable;
  final double pressedScale;
  final Color? stateLayerColor;
  final BorderRadius borderRadius;
  final BorderRadius? hoveredBorderRadius;
  final BorderRadius? pressedBorderRadius;
  final MouseCursor? mouseCursor;
  final String? semanticLabel;
  final bool semanticButton;
  final bool excludeSemantics;
  final bool keepInteractiveWrapper;

  BorderRadius _resolveRadius(M3EInteractionState state) {
    if (state.pressed && pressedBorderRadius != null) {
      return pressedBorderRadius!;
    }
    if (state.hovered && hoveredBorderRadius != null) {
      return hoveredBorderRadius!;
    }
    return borderRadius;
  }

  @override
  Widget build(BuildContext context) {
    if (onTap == null && onLongPress == null && !keepInteractiveWrapper) {
      return builder != null
          ? builder!(
              context,
              const M3EInteractionState(),
              borderRadius,
            )
          : child!;
    }

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final effectiveColor =
        stateLayerColor ?? Theme.of(context).colorScheme.onSurface;

    return M3ETappable(
      onTap: onTap,
      onLongPress: onLongPress,
      enabled: enabled,
      focusable: focusable,
      trackHover: trackHover,
      focusOverlay: focusOverlay,
      pressedScale: disableAnimations ? 1.0 : pressedScale,
      spring: M3EMotion.expressiveSpatialPress,
      mouseCursor: mouseCursor,
      semanticLabel: semanticLabel,
      semanticButton: semanticButton,
      excludeSemantics: excludeSemantics,
      materialInk: true,
      builder: (context, state) {
        final effectiveRadius = _resolveRadius(state);
        final content =
            builder != null ? builder!(context, state, effectiveRadius) : child!;
        return M3EStateLayerOverlay(
          state: state,
          color: effectiveColor,
          shape: RoundedRectangleBorder(borderRadius: effectiveRadius),
          child: content,
        );
      },
    );
  }
}
