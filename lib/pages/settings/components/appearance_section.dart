import 'package:zeta/core/core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../theme/color_variant.dart';

import 'package:material_3_expressive/material_3_expressive.dart';

import '../../../utils/haptics.dart';
import '../../../providers/theme_provider.dart';
import '../../../components/settings_slider_tile.dart';
import 'seed_color_picker_sheet.dart';
import 'settings_section_heading.dart';

class AppearanceSection extends StatelessWidget {
  final void Function(String message)? onToast;

  const AppearanceSection({super.key, this.onToast});

  void _showColorSheet(BuildContext context, ThemeProvider themeProvider) {
    if (themeProvider.useSystemColor) return;
    SeedColorPickerSheet.show(
      context,
      themeProvider: themeProvider,
      onToast: onToast,
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;

    final themeModeIndex = themeProvider.themeMode == ThemeMode.light
        ? 0
        : themeProvider.themeMode == ThemeMode.dark
        ? 1
        : 2;

    final variantIndex = themeProvider.variant == M3EColorVariant.expressive
        ? 0
        : themeProvider.variant == M3EColorVariant.tonalSpot
        ? 1
        : 2;

    final currentPreset = kSeedPresets.firstWhere(
      (p) => p.color.toARGB32() == themeProvider.seedColor.toARGB32(),
      orElse: () => SeedPreset(
        id: 'custom',
        name: 'Custom Palette',
        color: themeProvider.seedColor,
        hex:
            '#${themeProvider.seedColor.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
        desc: 'Custom tone',
      ),
    );

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SettingsSectionHeading('Theme'),
            const SizedBox(height: 12),

            // ─── Theme & Scheme Selection ─────────────────────────────────────
            Builder(
              builder: (context) {
                final themeItems = <Widget>[
                  // Theme Mode
                  Padding(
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
                              Icons.brightness_6_rounded,
                              size: 24,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Theme Mode',
                                    style: textTheme.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: M3EButtonGroup(
                              type: M3EButtonGroupType.connected,
                              size: M3EButtonSize.sm,
                              decoration: M3EButtonDecoration(
                                backgroundColor:
                                    WidgetStateProperty.resolveWith((states) {
                                      if (states.contains(
                                        WidgetState.selected,
                                      )) {
                                        return colorScheme.primary;
                                      }
                                      return colorScheme.tertiaryContainer;
                                    }),
                                foregroundColor:
                                    WidgetStateProperty.resolveWith((states) {
                                      if (states.contains(
                                        WidgetState.selected,
                                      )) {
                                        return colorScheme.onPrimary;
                                      }
                                      return colorScheme.onTertiaryContainer;
                                    }),
                              ),
                              selectedIndex: themeModeIndex,
                              onSelectedIndexChanged: (index) {
                                if (index != null) ZetaHaptics.selection();
                                if (index == 0) {
                                  themeProvider.setThemeMode(ThemeMode.light);
                                  onToast?.call('Theme set to Light');
                                } else if (index == 1) {
                                  themeProvider.setThemeMode(ThemeMode.dark);
                                  onToast?.call('Theme set to Dark');
                                } else if (index == 2) {
                                  themeProvider.setThemeMode(ThemeMode.system);
                                  onToast?.call(
                                    'Theme set to Auto (System preference)',
                                  );
                                }
                              },
                              actions: const [
                                M3EButtonGroupAction(
                                  icon: Icon(
                                    Icons.light_mode_outlined,
                                    size: 16,
                                  ),
                                  label: Text('Light'),
                                ),
                                M3EButtonGroupAction(
                                  icon: Icon(
                                    Icons.dark_mode_outlined,
                                    size: 16,
                                  ),
                                  label: Text('Dark'),
                                ),
                                M3EButtonGroupAction(
                                  icon: Icon(
                                    Icons.brightness_auto_outlined,
                                    size: 16,
                                  ),
                                  label: Text('Auto'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Color Scheme Algorithm
                  Padding(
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
                              Icons.auto_awesome_rounded,
                              size: 24,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Color Scheme Algorithm',
                                    style: textTheme.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: M3EButtonGroup(
                              type: M3EButtonGroupType.connected,
                              size: M3EButtonSize.sm,
                              decoration: M3EButtonDecoration(
                                backgroundColor:
                                    WidgetStateProperty.resolveWith((states) {
                                      if (states.contains(
                                        WidgetState.selected,
                                      )) {
                                        return colorScheme.primary;
                                      }
                                      return colorScheme.tertiaryContainer;
                                    }),
                                foregroundColor:
                                    WidgetStateProperty.resolveWith((states) {
                                      if (states.contains(
                                        WidgetState.selected,
                                      )) {
                                        return colorScheme.onPrimary;
                                      }
                                      return colorScheme.onTertiaryContainer;
                                    }),
                              ),
                              selectedIndex: variantIndex,
                              onSelectedIndexChanged: (index) {
                                if (index != null) ZetaHaptics.selection();
                                if (index == 0) {
                                  themeProvider.setVariant(
                                    M3EColorVariant.expressive,
                                  );
                                  onToast?.call('Applied Expressive algorithm');
                                } else if (index == 1) {
                                  themeProvider.setVariant(
                                    M3EColorVariant.tonalSpot,
                                  );
                                  onToast?.call('Applied Tonal Spot algorithm');
                                } else if (index == 2) {
                                  themeProvider.setVariant(
                                    M3EColorVariant.vibrant,
                                  );
                                  onToast?.call('Applied Vibrant algorithm');
                                }
                              },
                              actions: const [
                                M3EButtonGroupAction(label: Text('Expressive')),
                                M3EButtonGroupAction(label: Text('Tonal Spot')),
                                M3EButtonGroupAction(label: Text('Vibrant')),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Use System Colour (Accent Colour)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.palette_outlined,
                          size: 24,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Use system colour (accent colour)',
                                style: textTheme.bodyLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                              Text(
                                'Derive app theme from system accent color',
                                style: textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        M3ESwitch(
                          value: themeProvider.useSystemColor,
                          selectedIcon: const Icon(Icons.check_rounded),
                          unselectedIcon: const Icon(Icons.close_rounded),
                          onChanged: (val) {
                            themeProvider.setUseSystemColor(val);
                            onToast?.call(
                              val
                                  ? 'Using system accent colour'
                                  : 'Using palette seed preset',
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  // Palette Seed Preset
                  InkWell(
                    onTap: themeProvider.useSystemColor
                        ? null
                        : () => _showColorSheet(context, themeProvider),
                    child: Opacity(
                      opacity: themeProvider.useSystemColor ? 0.38 : 1.0,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.color_lens_rounded,
                              size: 24,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Palette Seed Preset',
                                    style: textTheme.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                  Text(
                                    themeProvider.useSystemColor
                                        ? 'Disabled (using system accent colour)'
                                        : '${currentPreset.name} • ${currentPreset.desc}',
                                    style: textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              width: 35,
                              height: 35,
                              decoration: BoxDecoration(
                                color: themeProvider.useSystemColor
                                    ? colorScheme.outlineVariant
                                    : themeProvider.seedColor,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ];
                return M3EList(
                  color: colorScheme.surfaceContainerLowest,
                  itemCount: themeItems.length,
                  gap: 3,
                  onTap: (index) {
                    if (index == 0) {
                      final val = !themeProvider.useSystemColor;
                      themeProvider.setUseSystemColor(val);
                      onToast?.call(
                        val
                            ? 'Using system accent colour'
                            : 'Using palette seed preset',
                      );
                    } else if (index == 1 && !themeProvider.useSystemColor) {
                      _showColorSheet(context, themeProvider);
                    }
                  },
                  itemBuilder: (context, index) => themeItems[index],
                );
              },
            ),

            const SizedBox(height: 20),

            // ─── Display & Visual Effects Switches ───────────────────────────
            const SettingsSectionHeading('Display & Motion'),
            const SizedBox(height: 12),

            M3EList(
              color: colorScheme.surfaceContainerLowest,
              itemCount: 3,
              gap: 3,
              onTap: (index) {
                switch (index) {
                  case 0:
                    final val = !themeProvider.animations;
                    themeProvider.setAnimations(val);
                    onToast?.call(
                      val ? 'Animations enabled' : 'Animations disabled',
                    );
                    break;
                  case 1:
                    final val = !themeProvider.highContrast;
                    themeProvider.setHighContrast(val);
                    onToast?.call(
                      val
                          ? 'High contrast enabled'
                          : 'High contrast disabled',
                    );
                    break;
                  case 2:
                    final val = !themeProvider.compactDensity;
                    themeProvider.setCompactDensity(val);
                    onToast?.call(
                      val
                          ? 'Compact density enabled'
                          : 'Compact density disabled',
                    );
                    break;
                }
              },
              itemBuilder: (context, index) {
                switch (index) {
                  case 0:
                    return M3EListItem(
                      leading: Icon(
                        Icons.motion_photos_on_rounded,
                        size: 24,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      headline: 'Motion & Fluid Animations',
                      supportingText:
                          'Enable Material 3 spring curves and transitions',
                      trailing: M3ESwitch(
                        value: themeProvider.animations,
                        selectedIcon: const Icon(Icons.check_rounded),
                        unselectedIcon: const Icon(Icons.close_rounded),
                        onChanged: (val) {
                          themeProvider.setAnimations(val);
                          onToast?.call(
                            val ? 'Animations enabled' : 'Animations disabled',
                          );
                        },
                      ),
                    );
                  case 1:
                    return M3EListItem(
                      leading: Icon(
                        Icons.contrast_rounded,
                        size: 24,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      headline: 'High Contrast Mode',
                      supportingText: 'Increase contrast distinction for borders and indicators',
                      trailing: M3ESwitch(
                        value: themeProvider.highContrast,
                        selectedIcon: const Icon(Icons.check_rounded),
                        unselectedIcon: const Icon(Icons.close_rounded),
                        onChanged: (val) {
                          themeProvider.setHighContrast(val);
                          onToast?.call(
                            val
                                ? 'High contrast enabled'
                                : 'High contrast disabled',
                          );
                        },
                      ),
                    );
                  case 2:
                  default:
                    return M3EListItem(
                      leading: Icon(
                        Icons.density_medium_rounded,
                        size: 24,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      headline: 'Compact Density Layout',
                      supportingText:
                          'Decrease row heights for high-density information',
                      trailing: M3ESwitch(
                        value: themeProvider.compactDensity,
                        selectedIcon: const Icon(Icons.check_rounded),
                        unselectedIcon: const Icon(Icons.close_rounded),
                        onChanged: (val) {
                          themeProvider.setCompactDensity(val);
                          onToast?.call(
                            val
                                ? 'Compact density enabled'
                                : 'Compact density disabled',
                          );
                        },
                      ),
                    );
                }
              },
            ),
            const SizedBox(height: 20),

            // ─── Window & Top Safe Area ─────────────────────────────────────
            const SettingsSectionHeading('Window & Safe Area'),
            const SizedBox(height: 12),

            Builder(
              builder: (context) {
                final safeAreaModeIndex = switch (themeProvider.topSafeAreaMode) {
                  'off' => 1,
                  'custom' => 2,
                  _ => 0,
                };
                final safeAreaSubtitle = switch (themeProvider.topSafeAreaMode) {
                  'off' => 'Remove top SafeArea padding (0 dp)',
                  'custom' =>
                    'Use fixed ${themeProvider.customTopSafeArea} dp top padding',
                  _ => 'Match system status & window caption bar automatically',
                };
                final safeAreaItems = <Widget>[
                  Padding(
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
                              Icons.space_bar_rounded,
                              size: 24,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Top Safe Area',
                                    style: textTheme.bodyLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                  Text(
                                    safeAreaSubtitle,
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
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: M3EButtonGroup(
                              type: M3EButtonGroupType.connected,
                              size: M3EButtonSize.sm,
                              decoration: M3EButtonDecoration(
                                backgroundColor:
                                    WidgetStateProperty.resolveWith((states) {
                                      if (states.contains(
                                        WidgetState.selected,
                                      )) {
                                        return colorScheme.primary;
                                      }
                                      return colorScheme.tertiaryContainer;
                                    }),
                                foregroundColor:
                                    WidgetStateProperty.resolveWith((states) {
                                      if (states.contains(
                                        WidgetState.selected,
                                      )) {
                                        return colorScheme.onPrimary;
                                      }
                                      return colorScheme.onTertiaryContainer;
                                    }),
                              ),
                              selectedIndex: safeAreaModeIndex,
                              onSelectedIndexChanged: (index) {
                                if (index != null) ZetaHaptics.selection();
                                if (index == 0) {
                                  themeProvider.setTopSafeAreaMode('auto');
                                  onToast?.call('Top Safe Area set to Auto');
                                } else if (index == 1) {
                                  themeProvider.setTopSafeAreaMode('off');
                                  onToast?.call('Top Safe Area turned Off');
                                } else if (index == 2) {
                                  themeProvider.setTopSafeAreaMode('custom');
                                  onToast?.call(
                                    'Top Safe Area set to ${themeProvider.customTopSafeArea} dp',
                                  );
                                }
                              },
                              actions: const [
                                M3EButtonGroupAction(
                                  icon: Icon(
                                    Icons.brightness_auto_outlined,
                                    size: 16,
                                  ),
                                  label: Text('Auto'),
                                ),
                                M3EButtonGroupAction(
                                  icon: Icon(
                                    Icons.layers_clear_outlined,
                                    size: 16,
                                  ),
                                  label: Text('Off'),
                                ),
                                M3EButtonGroupAction(
                                  icon: Icon(Icons.tune_rounded, size: 16),
                                  label: Text('Custom'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (themeProvider.topSafeAreaMode == 'custom')
                    SettingsSliderTile(
                      icon: Icons.height_rounded,
                      title: 'Top Safe Area Height',
                      currentLabel: '${themeProvider.customTopSafeArea} dp',
                      value: themeProvider.customTopSafeArea.toDouble(),
                      min: 0,
                      max: 80,
                      divisions: 80,
                      label: '${themeProvider.customTopSafeArea} dp',
                      onChanged: themeProvider.setCustomTopSafeArea,
                    ),
                ];

                return M3EList(
                  color: colorScheme.surfaceContainerLowest,
                  itemCount: safeAreaItems.length,
                  gap: 3,
                  itemBuilder: (context, index) => safeAreaItems[index],
                );
              },
            ),
            const SizedBox(height: 25),
            const SettingsSectionHeading('Display'),
            const SizedBox(height: 12),
            M3EList(
              color: colorScheme.surfaceContainerLowest,
              itemCount: 1,
              gap: 3,
              itemBuilder: (context, index) => SettingsSliderTile(
                icon: Icons.aspect_ratio_rounded,
                title: 'Display Scale',
                currentLabel: '${(themeProvider.displayScale * 100).round()}%',
                value: (themeProvider.displayScale * 100).roundToDouble(),
                min: 75,
                max: 135,
                divisions: 12,
                label: '${(themeProvider.displayScale * 100).round()}%',
                onChanged: (v) => themeProvider.setDisplayScale(v / 100.0),
              ),
            ),
            const SizedBox(height: 25),
          ],
        ),
      ),
    );
  }
}
