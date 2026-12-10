import 'dart:math' as math;

import 'package:zeta/core/core.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:provider/provider.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import '../../utils/haptics.dart';
import '../../providers/pomodoro_provider.dart';
import '../../theme/breakpoints.dart';
import '../../navigation/app_scaffold.dart';
import '../../components/m3e_split_pane.dart';
import '../../services/preferences_service.dart';
import 'pomodoro_timer_pane.dart';
import 'pomodoro_queue_pane.dart';
import 'pomodoro_analysis_pane.dart';
import 'pomodoro_ambient_page.dart';

enum PomodoroTab {
  timer,
  queue,
  analysis;

  String get label {
    switch (this) {
      case PomodoroTab.timer:
        return 'Timer';
      case PomodoroTab.queue:
        return 'Up next';
      case PomodoroTab.analysis:
        return 'Analysis';
    }
  }
}

enum SecondaryPaneTab {
  queue,
  analysis;

  String get label {
    switch (this) {
      case SecondaryPaneTab.queue:
        return 'Up next';
      case SecondaryPaneTab.analysis:
        return 'Analysis';
    }
  }
}

class PomodoroPage extends StatefulWidget {
  const PomodoroPage({super.key});

  @override
  State<PomodoroPage> createState() => _PomodoroPageState();
}

class _PomodoroPageState extends State<PomodoroPage> {
  static const double _defaultSupportingPaneWidth =
      ZetaBreakpoints.paneFixedExpanded;
  static const double _largeSupportingPaneWidth =
      ZetaBreakpoints.paneFixedLarge;
  static const double _minSupportingPaneWidth =
      ZetaBreakpoints.paneMinSupporting;
  static const double _minFocusPaneWidth = ZetaBreakpoints.paneMinContent;
  static const double _collapseThreshold = 180.0;
  static const String _prefKeyPaneWidth = 'pomodoro_supporting_pane_width';
  static const String _prefKeyPaneCollapsed =
      'pomodoro_supporting_pane_collapsed';

  PomodoroTab _activeTab = PomodoroTab.timer;
  SecondaryPaneTab _secondaryTab = SecondaryPaneTab.queue;
  double _supportingPaneWidth = _largeSupportingPaneWidth;
  bool _hasCustomWidth = false;
  bool _isSupportingPaneCollapsed = false;
  late final PageController _tabPageController;
  bool _isAnimatingTab = false;

  @override
  void initState() {
    super.initState();
    final initialTabName = context.read<PomodoroProvider>().activeTab;
    _activeTab = switch (initialTabName) {
      'queue' => PomodoroTab.queue,
      'analysis' => PomodoroTab.analysis,
      _ => PomodoroTab.timer,
    };
    if (_activeTab == PomodoroTab.queue) {
      _secondaryTab = SecondaryPaneTab.queue;
    } else if (_activeTab == PomodoroTab.analysis) {
      _secondaryTab = SecondaryPaneTab.analysis;
    }
    _tabPageController = PageController(initialPage: _activeTab.index);
    _loadSavedPaneSettings();
  }

  @override
  void dispose() {
    _tabPageController.dispose();
    super.dispose();
  }

  void _loadSavedPaneSettings() {
    try {
      final prefs = PreferencesService.instance;
      final savedWidth = prefs.getDouble(_prefKeyPaneWidth);
      final savedCollapsed = prefs.getBool(_prefKeyPaneCollapsed);
      if (mounted) {
        setState(() {
          if (savedWidth != null && savedWidth >= _minSupportingPaneWidth) {
            _supportingPaneWidth = savedWidth;
            _hasCustomWidth = true;
          }
          if (savedCollapsed != null) {
            _isSupportingPaneCollapsed = savedCollapsed;
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _persistPaneSettings() async {
    try {
      final prefs = PreferencesService.instance;
      await prefs.setDouble(_prefKeyPaneWidth, _supportingPaneWidth);
      await prefs.setBool(_prefKeyPaneCollapsed, _isSupportingPaneCollapsed);
    } catch (_) {}
  }

  void _handlePaneDoubleTap(double totalWidth) {
    final maxAllowed = (totalWidth - _minFocusPaneWidth - 16.0).clamp(
      _minSupportingPaneWidth,
      totalWidth * 0.75,
    );
    final currentWidth = _hasCustomWidth
        ? _supportingPaneWidth
        : (totalWidth >= 1200
              ? _largeSupportingPaneWidth
              : _defaultSupportingPaneWidth);
    final isNearStandard =
        (currentWidth - _defaultSupportingPaneWidth).abs() < 10.0;

    setState(() {
      _isSupportingPaneCollapsed = false;
      _hasCustomWidth = true;
      if (isNearStandard) {
        // Toggle to 50% split if already at canonical 360
        _supportingPaneWidth = (totalWidth * 0.5).clamp(
          _minSupportingPaneWidth,
          maxAllowed,
        );
      } else {
        // Reset to canonical standard 360
        _supportingPaneWidth = _defaultSupportingPaneWidth;
      }
    });
    HapticFeedback.mediumImpact();
    _persistPaneSettings();
  }

  void _enterAodMode() {
    PomodoroAmbientPage.open(context);
  }

  @override
  Widget build(BuildContext context) {
    final sizeClass = ZetaWindowSizeClass.of(context);
    final isTwoPane = sizeClass.isMultiPane;
    final provider = context.watch<PomodoroProvider>();
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;

    // Sync tab with provider.activeTab (e.g. from cross-device resume)
    PomodoroTab? syncedTab;
    if (provider.activeTab == 'queue' && _activeTab != PomodoroTab.queue) {
      syncedTab = PomodoroTab.queue;
      _secondaryTab = SecondaryPaneTab.queue;
      _isSupportingPaneCollapsed = false;
    } else if (provider.activeTab == 'analysis' &&
        _activeTab != PomodoroTab.analysis) {
      syncedTab = PomodoroTab.analysis;
      _secondaryTab = SecondaryPaneTab.analysis;
      _isSupportingPaneCollapsed = false;
    } else if (provider.activeTab == 'timer' &&
        _activeTab != PomodoroTab.timer) {
      syncedTab = PomodoroTab.timer;
    }
    if (syncedTab != null) {
      _activeTab = syncedTab;
      if (_tabPageController.hasClients &&
          _tabPageController.page?.round() != _activeTab.index) {
        final targetIndex = _activeTab.index;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _tabPageController.hasClients) {
            _tabPageController.jumpToPage(targetIndex);
          }
        });
      }
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: isTwoPane
          ? _buildTwoPaneLayout(context, provider, colorScheme, textTheme)
          : _buildSinglePaneLayout(context, provider, colorScheme, textTheme),
    );
  }

  // ─── Desktop / Wide (≥ 840px) Material 3 Supporting Pane Layout ──────────
  Widget _buildTwoPaneLayout(
    BuildContext context,
    PomodoroProvider provider,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    final topBarHeight = ScaffoldAppBarScope.of(context);
    return Padding(
      padding: EdgeInsets.only(top: topBarHeight),
      child: LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;

        final upperBound = math.max(_minSupportingPaneWidth, totalWidth * 0.75);
        final maxAllowedWidth = (totalWidth - _minFocusPaneWidth - 16.0).clamp(
          _minSupportingPaneWidth,
          upperBound,
        );
        final currentWidth = _hasCustomWidth
            ? _supportingPaneWidth
            : (totalWidth >= 1200
                  ? _largeSupportingPaneWidth
                  : _defaultSupportingPaneWidth);
        final effectiveWidth = currentWidth.clamp(
          _minSupportingPaneWidth,
          maxAllowedWidth,
        );
        if (_isSupportingPaneCollapsed) {
          return Row(
            children: [
              Expanded(child: PomodoroTimerPane(onToggleAod: _enterAodMode)),
              _buildCollapsedExpandAffordance(colorScheme),
            ],
          );
        }

        final startSize = totalWidth - effectiveWidth - 24;
        final currentPercentage = totalWidth > 0
            ? (startSize / totalWidth) * 100
            : 0.0;
        final minPercent = totalWidth > 0
            ? ((totalWidth - maxAllowedWidth - 24) / totalWidth) * 100
            : 0.0;
        final maxPercent = totalWidth > 0
            ? ((totalWidth - _minSupportingPaneWidth - 24) / totalWidth) * 100
            : 100.0;

        final snapPointsPercent = <double>[
          ((totalWidth - _defaultSupportingPaneWidth - 24) / totalWidth) * 100,
          ((totalWidth - _largeSupportingPaneWidth - 24) / totalWidth) * 100,
          ((totalWidth - (totalWidth * 0.5) - 24) / totalWidth) * 100,
        ];

        return M3ESplitPane(
          value: currentPercentage.clamp(
            math.min(minPercent, maxPercent),
            math.max(minPercent, maxPercent),
          ),
          min: math.min(minPercent, maxPercent),
          max: math.max(minPercent, maxPercent),
          detents: snapPointsPercent,
          onChanged: (val) {
            final newEffective = totalWidth - (totalWidth * (val / 100)) - 24;
            if (newEffective < _collapseThreshold) {
              setState(() {
                _isSupportingPaneCollapsed = true;
                _hasCustomWidth = true;
              });
              HapticFeedback.lightImpact();
            } else {
              setState(() {
                _supportingPaneWidth = newEffective;
                _hasCustomWidth = true;
                _isSupportingPaneCollapsed = false;
              });
            }
          },
          onChangeEnd: (val) => _persistPaneSettings(),
          onDoubleTap: () => _handlePaneDoubleTap(totalWidth),
          start: PomodoroTimerPane(onToggleAod: _enterAodMode),
          end: Container(
            margin: const EdgeInsets.fromLTRB(0, 5, 5, 5),
            decoration: BoxDecoration(
              color: colorScheme.tertiaryContainer,
              borderRadius: BorderRadius.circular(25),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Secondary Toolbar
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 5,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: M3EButtonGroup(
                            type: M3EButtonGroupType.connected,
                            size: M3EButtonSize.sm,
                            style: M3EButtonStyle.filled,
                            decoration: M3EButtonDecoration(
                              backgroundColor: WidgetStateProperty.resolveWith((
                                states,
                              ) {
                                if (states.contains(WidgetState.selected)) {
                                  return colorScheme.primary;
                                }
                                return colorScheme.surfaceContainerLowest
                                    .withValues(alpha: 0.5);
                              }),
                              foregroundColor: WidgetStateProperty.resolveWith((
                                states,
                              ) {
                                if (states.contains(WidgetState.selected)) {
                                  return colorScheme.onPrimary;
                                }
                                return colorScheme.onTertiaryContainer;
                              }),
                            ),
                            selectedIndex: _secondaryTab.index,
                            onSelectedIndexChanged: (idx) {
                              if (idx != null) {
                                ZetaHaptics.selection();
                                setState(() {
                                  _secondaryTab = SecondaryPaneTab.values[idx];
                                  provider.setActiveTab(
                                    SecondaryPaneTab.values[idx].name,
                                  );
                                });
                              }
                            },
                            actions:const [
                              M3EButtonGroupAction(
                                icon: Icon(Icons.hourglass_bottom_rounded),
                                label: Text('Queue'),
                              ),
                              M3EButtonGroupAction(
                                icon: Icon(Icons.bar_chart_rounded),
                                label: Text('Stats'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                  
                    ],
                  ),
                ),

                // Pane Body
                Expanded(
                  child: _secondaryTab == SecondaryPaneTab.queue
                      ? const PomodoroQueuePane(isSplitPane: true)
                      : const PomodoroAnalysisPane(isSplitPane: true),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

  /// Compact vertical strip affordance on the edge to re-expand the supporting pane
  Widget _buildCollapsedExpandAffordance(ColorScheme colorScheme) {
    return M3ETooltip(
      message: 'Expand ${_secondaryTab.label} pane',
      child: InkWell(
        onTap: () {
          setState(() {
            _isSupportingPaneCollapsed = false;
            if (_supportingPaneWidth < _minSupportingPaneWidth) {
              _supportingPaneWidth = _defaultSupportingPaneWidth;
            }
          });
          HapticFeedback.lightImpact();
          _persistPaneSettings();
        },
        child: Container(
          width: 28,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLow,
            border: Border(
              left: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.3),
                width: 1,
              ),
            ),
          ),
          child: Center(
            child: Icon(
              Icons.chevron_left_rounded,
              size: 20,
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  // ─── Compact (< 840px) Tabbed Single-Pane Layout ─────────────────────────
  Widget _buildSinglePaneLayout(
    BuildContext context,
    PomodoroProvider provider,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    final topBarHeight = ScaffoldAppBarScope.of(context);
    final floatingTabTopInset = topBarHeight + 56.0;
    return Stack(
      children: [
        // Active Tab View (Swipeable, scrolls behind floating tab selector)
        Positioned.fill(
          child: PageView(
            controller: _tabPageController,
            onPageChanged: (idx) {
              if (_isAnimatingTab) return;
              final nextTab = PomodoroTab.values[idx];
              if (_activeTab != nextTab) {
                ZetaHaptics.selection();
                setState(() {
                  _activeTab = nextTab;
                  provider.setActiveTab(nextTab.name);
                });
              }
            },
            children: [
              _KeepAliveTab(
                child: PomodoroTimerPane(
                  onToggleAod: _enterAodMode,
                  topInset: floatingTabTopInset,
                ),
              ),
              _KeepAliveTab(
                child: PomodoroQueuePane(topInset: floatingTabTopInset),
              ),
              _KeepAliveTab(
                child: PomodoroAnalysisPane(topInset: floatingTabTopInset),
              ),
            ],
          ),
        ),

        // Floating Connected Tab Selector with transparent surroundings & soft shadow
        Positioned(
          top: topBarHeight + 8,
          left: 16,
          right: 16,
          child: Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                boxShadow: [
                  BoxShadow(
                    color: (Theme.of(context).brightness == Brightness.dark
                            ? Colors.white
                            : Colors.black)
                        .withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: M3EButtonGroup(
                  type: M3EButtonGroupType.connected,
                  size: M3EButtonSize.sm,
                  decoration: M3EButtonDecoration(
                    backgroundColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.selected)) {
                        return colorScheme.primary;
                      }
                      return colorScheme.tertiaryContainer;
                    }),
                    foregroundColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.selected)) {
                        return colorScheme.onPrimary;
                      }
                      return colorScheme.onTertiaryContainer;
                    }),
                  ),
                  selectedIndex: _activeTab.index,
                  onSelectedIndexChanged: (idx) {
                    if (idx != null && idx != _activeTab.index) {
                      ZetaHaptics.selection();
                      setState(() {
                        _activeTab = PomodoroTab.values[idx];
                        provider.setActiveTab(PomodoroTab.values[idx].name);
                      });
                      if (_tabPageController.hasClients) {
                        _isAnimatingTab = true;
                        _tabPageController
                            .animateToPage(
                              idx,
                              duration: const Duration(milliseconds: 280),
                              curve: Curves.easeOutCubic,
                            )
                            .whenComplete(() {
                              if (mounted) _isAnimatingTab = false;
                            });
                      }
                    }
                  },
                  actions: [
                    M3EButtonGroupAction(
                      icon: _activeTab == PomodoroTab.timer
                          ? Icon(
                              Symbols.timer_rounded,
                              size: 18,
                              fill: 1.0,
                              weight: 700,
                            )
                          : null,
                      label: const Text(
                        'Timer',
                        style: TextStyle(fontSize: 15),
                      ),
                    ),
                    M3EButtonGroupAction(
                      icon: _activeTab == PomodoroTab.queue
                          ? Icon(
                              Symbols.playlist_play_rounded,
                              size: 18,
                              fill: 1.0,
                              weight: 700,
                            )
                          : null,
                      label: const Text(
                        'Queue',
                        style: TextStyle(fontSize: 15),
                      ),
                    ),
                    M3EButtonGroupAction(
                      icon: _activeTab == PomodoroTab.analysis
                          ? Icon(
                              Symbols.bar_chart_rounded,
                              size: 18,
                              fill: 1.0,
                              weight: 700,
                            )
                          : null,
                      label: const Text(
                        'Stats',
                        style: TextStyle(fontSize: 15),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _KeepAliveTab extends StatefulWidget {
  final Widget child;

  const _KeepAliveTab({required this.child});

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
