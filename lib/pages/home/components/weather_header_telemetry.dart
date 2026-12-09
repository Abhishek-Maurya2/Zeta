import 'package:zeta/core/core.dart';

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../components/weather_icon.dart';
import '../../../components/glass_surface.dart';
import '../../../providers/navigation_provider.dart';
import '../../../providers/weather_provider.dart';
import '../../settings/components/settings_category.dart';
import '../../../theme/motion_tokens.dart';
import '../../../utils/haptics.dart';

/// Weather telemetry widget in the Home page calendar header.
/// - Shows current weather condition, temperature, and SVG icon.
/// - Hovering (desktop/web/Android with mouse) or tapping/long-pressing on touch opens a rich weather flyout menu (matching profile_avatar_menu).
class WeatherHeaderTelemetry extends StatefulWidget {
  const WeatherHeaderTelemetry({super.key});

  @override
  State<WeatherHeaderTelemetry> createState() => _WeatherHeaderTelemetryState();
}

class _WeatherHeaderTelemetryState extends State<WeatherHeaderTelemetry>
    with SingleTickerProviderStateMixin {
  final OverlayPortalController _overlayController = OverlayPortalController();
  final LayerLink _layerLink = LayerLink();
  final GlobalKey _triggerKey = GlobalKey();
  final Object _tapRegionGroupId = Object();

  AnimationController? _animController;
  Animation<double>? _scaleAnimation;
  Animation<double>? _fadeAnimation;
  Animation<double>? _slideAnimation;
  Animation<double>? _radiusAnimation;

  Timer? _hoverTimer;
  Timer? _closeTimer;
  bool _isHoveringText = false;
  bool _isHoveringIcon = false;
  bool _isHoveringFlyout = false;
  bool _isOpen = false;

  @override
  void initState() {
    super.initState();
    _initAnimations();
  }

  void _initAnimations() {
    _animController?.dispose();
    final controller = AnimationController(
      vsync: this,
      duration:
          M3MotionDuration.medium3, // 350ms expressive container transform
      reverseDuration: M3MotionDuration.short4, // 200ms clean exit
    );
    _animController = controller;

    // Emphasized Decelerate for entry, Emphasized Accelerate for reverse
    final curvedAnimation = CurvedAnimation(
      parent: controller,
      curve: M3MotionEasing.emphasizedDecelerate,
      reverseCurve: M3MotionEasing.emphasizedAccelerate,
    );

    // Scale from pill dimensions into full card
    _scaleAnimation = Tween<double>(
      begin: 0.82,
      end: 1.0,
    ).animate(curvedAnimation);

    // Container transform vertical slide down into place
    _slideAnimation = Tween<double>(
      begin: -14.0,
      end: 0.0,
    ).animate(curvedAnimation);

    // Shape morph: transforms from a compact pill (radius 40) into the card (radius 24)
    _radiusAnimation = Tween<double>(
      begin: 40.0,
      end: 24.0,
    ).animate(curvedAnimation);

    // Fade-in with expressive ease
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: controller,
        curve: const Interval(0.0, 0.75, curve: Curves.easeOut),
        reverseCurve: const Interval(0.25, 1.0, curve: Curves.easeIn),
      ),
    );
  }

  @override
  void dispose() {
    _hoverTimer?.cancel();
    _closeTimer?.cancel();
    _animController?.dispose();
    super.dispose();
  }

  void _openFlyout() {
    _closeTimer?.cancel();
    if (_animController == null) {
      _initAnimations();
    }
    if (!_isOpen) {
      if (mounted) {
        setState(() {
          _isOpen = true;
        });
      }
      _overlayController.show();
    }
    _animController?.forward();
  }

  void _closeFlyout() {
    if (!_isOpen) return;
    _hoverTimer?.cancel();
    _closeTimer?.cancel();
    if (mounted) {
      setState(() {
        _isOpen = false;
      });
    }
    _animController?.reverse().then((_) {
      if (mounted && !_isOpen) {
        _overlayController.hide();
      }
    });
  }

  void _startCloseTimer() {
    _closeTimer?.cancel();
    _closeTimer = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      if (!_isHoveringText && !_isHoveringIcon && !_isHoveringFlyout) {
        _closeFlyout();
      }
    });
  }

  void _handleTextHoverEnter() {
    _isHoveringText = true;
    _closeTimer?.cancel();
    _hoverTimer?.cancel();

    // 3-second hover delay when hovered over text
    if (!_isOpen) {
      _hoverTimer = Timer(const Duration(seconds: 3), () {
        if (mounted && _isHoveringText && !_isOpen) {
          _openFlyout();
        }
      });
    }
  }

  void _handleTextHoverExit() {
    _isHoveringText = false;
    _hoverTimer?.cancel();
    _startCloseTimer();
  }

  void _handleIconHoverEnter() {
    _isHoveringIcon = true;
    _closeTimer?.cancel();
    _hoverTimer?.cancel();

    // Instant flyout when hovered over icon (no delay)
    if (!_isOpen) {
      _openFlyout();
    }
  }

  void _handleIconHoverExit() {
    _isHoveringIcon = false;
    _startCloseTimer();
  }

  void _handleFlyoutHoverEnter() {
    _isHoveringFlyout = true;
    _closeTimer?.cancel();
  }

  void _handleFlyoutHoverExit() {
    _isHoveringFlyout = false;
    _startCloseTimer();
  }

  void _navigateToWeatherSettings() {
    _closeFlyout();
    ZetaHaptics.light();
    final navProvider = context.read<NavigationProvider>();
    navProvider.setActivePage(PageId.settings);
    navProvider.setSettingsCategory(SettingsCategory.weather);
  }

  Widget _buildOverlayChild(BuildContext overlayContext) {
    final controller = _animController;
    if (controller == null) {
      return const SizedBox.shrink();
    }

    final mediaQuery = MediaQuery.of(overlayContext);
    final overlayBox =
        Overlay.maybeOf(overlayContext)?.context.findRenderObject()
            as RenderBox?;
    final viewportSize = (overlayBox != null && overlayBox.hasSize)
        ? overlayBox.size
        : mediaQuery.size;
    final safePadding = mediaQuery.padding;
    final cardWidth = math.min(
      370.0,
      math.max(240.0, viewportSize.width - 24.0),
    );
    final minWidth = math.min(320.0, cardWidth);

    double dx = 0.0;
    double maxHeight = math.max(
      180.0,
      viewportSize.height - safePadding.vertical - 32.0,
    );

    final triggerObject = _triggerKey.currentContext?.findRenderObject();
    if (triggerObject is RenderBox &&
        triggerObject.hasSize &&
        triggerObject.attached &&
        overlayBox != null &&
        overlayBox.hasSize) {
      final triggerTopLeft = triggerObject.localToGlobal(
        Offset.zero,
        ancestor: overlayBox,
      );
      const minLeft = 12.0;
      final maxLeft = math.max(
        minLeft,
        viewportSize.width - cardWidth - 12.0,
      );
      final clampedLeft = triggerTopLeft.dx.clamp(minLeft, maxLeft);
      dx = clampedLeft - triggerTopLeft.dx;

      final triggerBottom = triggerTopLeft.dy + triggerObject.size.height + 8.0;
      maxHeight = math.max(
        180.0,
        viewportSize.height - safePadding.bottom - triggerBottom - 16.0,
      );
    }

    return Align(
      alignment: Alignment.topLeft,
      child: CompositedTransformFollower(
        link: _layerLink,
        showWhenUnlinked: false,
        targetAnchor: Alignment.bottomLeft,
        followerAnchor: Alignment.topLeft,
        offset: Offset(dx, 8),
        child: TapRegion(
          groupId: _tapRegionGroupId,
          onTapOutside: (_) => _closeFlyout(),
          child: MouseRegion(
            onEnter: (_) => _handleFlyoutHoverEnter(),
            onExit: (_) => _handleFlyoutHoverExit(),
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, child) {
                final slide = _slideAnimation?.value ?? 0.0;
                final scale = _scaleAnimation?.value ?? 1.0;
                final fade = _fadeAnimation?.value ?? 1.0;
                final radius = _radiusAnimation?.value ?? 24.0;

                return Transform.translate(
                  offset: Offset(0, slide),
                  child: Transform.scale(
                    scale: scale,
                    alignment: Alignment.topLeft,
                    child: Opacity(
                      opacity: fade.clamp(0.0, 1.0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(radius),
                        child: child,
                      ),
                    ),
                  ),
                );
              },
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: minWidth,
                  maxWidth: cardWidth,
                  maxHeight: maxHeight,
                ),
                child: SingleChildScrollView(
                  child: _WeatherFlyoutCard(
                    onDismiss: _closeFlyout,
                    onOpenSettings: _navigateToWeatherSettings,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final weatherProvider = context.watch<WeatherProvider>();
    if (!weatherProvider.weatherEnabled ||
        !weatherProvider.showWeatherInHeader) {
      return const SizedBox.shrink();
    }

    final weather = weatherProvider.weatherData;
    final colorScheme = context.colorScheme;
    final isTouch =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;

    final tempStr = weather != null
        ? '${weather.temperature.round()}°C'
        : '24°C';

    final chipContent = InkWell(
      hoverColor: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        if (_isOpen) {
          _closeFlyout();
        } else if (isTouch) {
          _openFlyout();
        } else {
          _navigateToWeatherSettings();
        }
      },
      onLongPress: () {
        if (!_isOpen) {
          _openFlyout();
        }
      },
      child: Padding(
        padding: const EdgeInsets.only(left: 0, right: 8, top: 2, bottom: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MouseRegion(
              hitTestBehavior: HitTestBehavior.translucent,
              onEnter: (_) => _handleTextHoverEnter(),
              onExit: (_) => _handleTextHoverExit(),
              child: Text(
                tempStr,
                style: TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 26,
                  color: colorScheme.onSurfaceVariant,
                  fontVariations: const [
                    FontVariation('wght', 700),
                    FontVariation('wdth', 180),
                    FontVariation('GRAD', 180),
                    FontVariation('opsz', 220),
                    FontVariation('slnt', -10),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 15),
            MouseRegion(
              hitTestBehavior: HitTestBehavior.translucent,
              onEnter: (_) => _handleIconHoverEnter(),
              onExit: (_) => _handleIconHoverExit(),
              child: WeatherIcon(
                name:
                    weather?.iconName ??
                    (DateTime.now().hour < 6 || DateTime.now().hour >= 19
                        ? 'partly_cloudy_night'
                        : 'partly_cloudy_day'),
                size: 28,
                isDay: weather?.isEffectivelyDay,
              ),
            ),
          ],
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: OverlayPortal(
        controller: _overlayController,
        overlayChildBuilder: _buildOverlayChild,
        child: CompositedTransformTarget(
          key: _triggerKey,
          link: _layerLink,
          child: TapRegion(groupId: _tapRegionGroupId, child: chipContent),
        ),
      ),
    );
  }
}

/// Rich Weather Flyout Card mirroring profile_avatar_menu styling
class _WeatherFlyoutCard extends StatelessWidget {
  final VoidCallback onDismiss;
  final VoidCallback onOpenSettings;

  const _WeatherFlyoutCard({
    required this.onDismiss,
    required this.onOpenSettings,
  });

  String _formatTime(DateTime time) {
    final hour = time.hour;
    final isNow = DateTime.now().hour == hour && DateTime.now().day == time.day;
    if (isNow) return 'Now';

    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour);
    return '$displayHour $period';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final weatherProvider = context.watch<WeatherProvider>();
    final weather = weatherProvider.weatherData;
    final isDark = theme.brightness == Brightness.dark;

    final temp = weather?.temperature.round() ?? 24;
    final condition = weather?.displayCondition ?? 'Clear Sky';
    final city = weather?.cityName ?? weatherProvider.cityName;
    final humidity = weather?.humidity ?? 50;
    final wind = weather?.windSpeed.round() ?? 10;
    final minTemp = weather?.minTempToday?.round();
    final maxTemp = weather?.maxTempToday?.round();
    final hourly = weather?.next24Hours ?? const [];

    return GlassSurface(
      borderRadius: BorderRadius.circular(24),
      blurSigma: 12,
      child: Card(
        color: colorScheme.tertiaryContainer.withValues(alpha: 0.3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        elevation: 0,
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ─── Header: [Temp] ──── [Location, H/L, Wind, Humidity] ──── [Icon + Status] ──
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // 1. Expressive Large Temperature bounded cleanly within the header row
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 96),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '$temp°',
                        style: TextStyle(
                          fontFamily: 'GoogleSansFlex',
                          fontSize: 64,
                          height: 0.95,
                          color: colorScheme.onSurfaceVariant,
                          fontVariations: const [
                            FontVariation('wght', 600),
                            FontVariation('wdth', 82),
                            FontVariation('ROND', 10),
                            FontVariation('opsz', 144),
                            FontVariation('slnt', 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),

                  // 2. Middle Column: Location at top, H/L, Humidity, Wind Speed
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Location at top
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.location_on_rounded,
                              size: 15,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                city,
                                style: textTheme.labelMedium?.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.onSurface,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        if (minTemp != null && maxTemp != null) ...[
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 14,
                                  color: Color(0xFFFF7043),
                                ),
                                Text(
                                  '$maxTemp°',
                                  style: textTheme.labelMedium?.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                const Icon(
                                  Icons.arrow_downward_rounded,
                                  size: 14,
                                  color: Color(0xFF42A5F5),
                                ),
                                Text(
                                  '$minTemp°',
                                  style: textTheme.labelMedium?.copyWith(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: colorScheme.onSurface,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 5),

                        // Humidity
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.water_drop_rounded,
                              size: 15,
                              color: Colors.blue.shade400,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '$humidity%',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelMedium?.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),

                        // Wind Speed
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.air_rounded,
                              size: 15,
                              color: Colors.teal.shade300,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                '$wind km/h',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.labelMedium?.copyWith(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // 3. Right Side: Weather Icon + Status below icon
                  SizedBox(
                    width: 76,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        WeatherIcon(
                          name: weather?.iconName ?? 'clear_day',
                          size: 46,
                          isDay: weather?.isEffectivelyDay,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          condition,
                          textAlign: TextAlign.center,
                          style: textTheme.labelSmall?.copyWith(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 8),

              // ─── 24-Hour Forecast Horizontal Strip ───────────────────────
              if (hourly.isNotEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 108,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: hourly.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 4),
                    itemBuilder: (context, index) {
                      final item = hourly[index];
                      final isNow = index == 0;
                      return Container(
                        width: 52,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: isNow
                              ? colorScheme.primaryContainer
                              : isDark
                              ? colorScheme.tertiary.withValues(alpha: 0.1)
                              : colorScheme.surfaceContainerLowest.withValues(
                                  alpha: 0.4,
                                ),
                          borderRadius: isNow
                              ? BorderRadius.circular(30)
                              : BorderRadius.circular(8),
                           border: Border.all(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.1,
                            ),
                            width: 1,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _formatTime(item.time),
                                maxLines: 1,
                                style: textTheme.labelSmall?.copyWith(
                                  fontSize: 12,
                                  fontWeight: isNow
                                      ? FontWeight.w900
                                      : FontWeight.w700,
                                  color: isNow
                                      ? colorScheme.primary
                                      : colorScheme.tertiary,
                                ),
                              ),
                            ),
                            WeatherIcon(
                              name: item.iconName,
                              size: 28,
                              isDay: item.isDay,
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                '${item.temperature.round()}°',
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: isNow
                                      ? colorScheme.primary
                                      : colorScheme.tertiary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],

              const SizedBox(height: 12),

              // ─── Actions: Refresh & Settings ─────────────────────────────
              M3EList(
                color: isDark
                    ? colorScheme.tertiary.withValues(alpha: 0.1)
                    : colorScheme.surfaceContainerLowest.withValues(alpha: 0.4),
                itemCount: 2,
                 border: BorderSide(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.2),
                  width: 1,
                ),
                onTap: (index) async {
                  if (index == 0) {
                    if (!weatherProvider.isWeatherLoading) {
                      ZetaHaptics.light();
                      await weatherProvider.refreshWeather();
                    }
                  } else if (index == 1) {
                    onOpenSettings();
                  }
                },
                itemBuilder: (context, index) => index == 0
                    ? M3EListItem(
                        leading: weatherProvider.isWeatherLoading
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colorScheme.primary,
                                ),
                              )
                            : Icon(
                                Icons.refresh_rounded,
                                color: colorScheme.onSurfaceVariant,
                              ),
                        headline: weatherProvider.isWeatherLoading
                            ? 'Refreshing…'
                            : 'Refresh Weather',
                      )
                    : M3EListItem(
                        leading: Icon(
                          Icons.settings_outlined,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        headline: 'Weather Settings',
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
