import 'package:flutter/widgets.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import 'm3e_interactive_surface.dart';

/// A custom wrapper that tricks [M3EList] into applying its native 
/// swipe/expand physics to any arbitrary custom widget.
class M3ECustomListItem extends M3EListItem {
  final Widget customChild;
  final VoidCallback? customOnTap;
  final VoidCallback? customOnLongPress;
  final BorderRadius borderRadius;
  final double pressedScale;
  final Color? stateLayerColor;

  const M3ECustomListItem({
    super.key,
    required this.customChild,
    this.customOnTap,
    this.customOnLongPress,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.pressedScale = 0.985,
    this.stateLayerColor,
    super.swipe,
    super.expanded,
    super.transform,
  }) : super(
          // We must provide dummy values for required fields 
          // because we are extending M3EListItem.
          headline: '', 
        );

  @override
  Widget build(BuildContext context) {
    // 1. By extending M3EListItem, the parent M3EList extracts our `swipe` property.
    // 2. Wrap customChild in M3EInteractiveSurface when interactive so M3E
    //    hover/press/spring state layers are preserved.
    if (customOnTap == null && customOnLongPress == null) {
      return customChild;
    }
    return M3EInteractiveSurface(
      onTap: customOnTap,
      onLongPress: customOnLongPress,
      borderRadius: borderRadius,
      pressedScale: pressedScale,
      stateLayerColor: stateLayerColor,
      child: customChild,
    );
  }
}
