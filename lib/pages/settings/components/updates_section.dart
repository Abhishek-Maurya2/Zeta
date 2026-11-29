import 'package:zeta/core/core.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../components/zeta_logo.dart';
import '../../../models/update_model.dart';
import '../../../providers/update_provider.dart';
import '../../../theme/motion_tokens.dart';
import '../../../utils/haptics.dart';
import 'settings_section_heading.dart';

/// Material 3 Expressive About & Updates section.
///
/// Presents app identity, live update status with expressive motion/progress,
/// a persistent option to redownload and install the latest package, release
/// notes, and developer/repository links.
class UpdatesSection extends StatelessWidget {
  final void Function(String message)? onToast;

  const UpdatesSection({super.key, this.onToast});

  static String formatDisplayVersion(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return 'v1.0.5';
    if (clean.contains('+')) {
      final parts = clean.split('+');
      final semver = parts[0].startsWith('v') ? parts[0] : 'v${parts[0]}';
      final build = parts.length > 1 ? parts[1].trim() : '';
      if (build.isNotEmpty && build != '0') {
        return '$semver (#$build)';
      }
      return semver;
    }
    return clean.startsWith('v') ? clean : 'v$clean';
  }

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    try {
      bool launched = false;
      try {
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        launched = false;
      }
      if (!launched) {
        launched = await launchUrl(uri);
      }
      if (!launched) onToast?.call('Could not open link');
    } catch (_) {
      try {
        final fallback = await launchUrl(uri);
        if (!fallback) onToast?.call('Could not open link');
      } catch (_) {
        onToast?.call('Could not open link');
      }
    }
  }

  Future<void> _handleCheckForUpdates(UpdateProvider provider) async {
    ZetaHaptics.light();
    await provider.checkForUpdates();
    if (provider.isUpToDate) {
      onToast?.call('Zeta is up-to-date');
    } else if (provider.hasError) {
      onToast?.call(provider.errorMessage ?? 'Could not check for updates');
    }
  }

  Future<void> _handleRedownloadAndInstall(UpdateProvider provider) async {
    ZetaHaptics.medium();
    onToast?.call('Preparing app package download...');
    await provider.redownloadAndInstall();
    if (provider.hasError) {
      onToast?.call(provider.errorMessage ?? 'Redownload failed');
    }
  }

  @override
  Widget build(BuildContext context) {
    final updateProvider = context.watch<UpdateProvider>();
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final info = updateProvider.updateInfo;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ─── Hero Identity & Live Status ──────────────────────────
              _UpdateSectionHeader(
                updateProvider: updateProvider,
                onCheckForUpdates: () => _handleCheckForUpdates(updateProvider),
                onRedownloadAndInstall: () =>
                    _handleRedownloadAndInstall(updateProvider),
              ),

              // ─── Release Notes (when available) ───────────────────────
              if (info != null) ...[
                const SizedBox(height: 28),
                SettingsSectionHeading(
                  updateProvider.isUpdateAvailable
                      ? "What's New in v${info.latestVersion}"
                      : 'Latest Release (v${info.latestVersion})',
                ),
                const SizedBox(height: 12),
                _buildReleaseNotes(info, colorScheme, textTheme),
              ],

              const SizedBox(height: 28),

              // ─── Updates & Reinstall Options ──────────────────────────
              const SettingsSectionHeading('Updates & Installation'),
              const SizedBox(height: 12),
              _buildUpdatesList(context, updateProvider, colorScheme),

              const SizedBox(height: 28),

              // ─── Developer & Source ───────────────────────────────────
              const SettingsSectionHeading('Developer'),
              const SizedBox(height: 12),
              _buildDeveloperSection(colorScheme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUpdatesList(
    BuildContext context,
    UpdateProvider updateProvider,
    ColorScheme colorScheme,
  ) {
    final isBusy = updateProvider.isDownloading || updateProvider.isChecking;
    final info = updateProvider.updateInfo;
    final assetSize = info?.platformAsset?.formattedSize ?? '';
    final redownloadSubtitle = info != null
        ? 'Reinstall v${info.latestVersion}${assetSize.isNotEmpty ? ' ($assetSize)' : ''} from latest release'
        : 'Fetch and reinstall the latest Zeta package';

    return M3EList(
      itemCount: 2,
      color: colorScheme.surfaceContainerLowest,
      gap: 3,
      onTap: (index) {
        if (index == 0) {
          if (!isBusy) {
            _handleRedownloadAndInstall(updateProvider);
          }
        } else if (index == 1) {
          ZetaHaptics.light();
          final next = !updateProvider.autoCheck;
          updateProvider.saveSettings(autoCheck: next);
          onToast?.call(
            next
                ? 'Automatic update checks enabled'
                : 'Automatic update checks disabled',
          );
        }
      },
      itemBuilder: (context, index) {
        if (index == 0) {
          return M3EListItem(
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.downloading_rounded,
                size: 20,
                color: colorScheme.onPrimaryContainer,
              ),
            ),
            headline: 'Redownload & Install',
            supportingText: isBusy
                ? 'Update operation currently in progress...'
                : redownloadSubtitle,
            trailing: Icon(
              Icons.arrow_forward_rounded,
              size: 20,
              color: isBusy
                  ? colorScheme.outlineVariant
                  : colorScheme.onSurfaceVariant,
            ),
            onTap: isBusy
                ? null
                : () => _handleRedownloadAndInstall(updateProvider),
          );
        }

        return M3EListItem(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colorScheme.secondaryContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.update_rounded,
              size: 20,
              color: colorScheme.onSecondaryContainer,
            ),
          ),
          headline: 'Check Automatically',
          supportingText: 'Look for new Zeta releases in the background',
          onTap: () async {
            ZetaHaptics.light();
            final next = !updateProvider.autoCheck;
            await updateProvider.saveSettings(autoCheck: next);
            onToast?.call(
              next
                  ? 'Automatic update checks enabled'
                  : 'Automatic update checks disabled',
            );
          },
          trailing: M3ESwitch(
            value: updateProvider.autoCheck,
            selectedIcon: const Icon(Icons.check_rounded),
            unselectedIcon: const Icon(Icons.close_rounded),
            onChanged: (val) async {
              ZetaHaptics.light();
              await updateProvider.saveSettings(autoCheck: val);
              onToast?.call(
                val
                    ? 'Automatic update checks enabled'
                    : 'Automatic update checks disabled',
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildReleaseNotes(
    AppUpdateInfo info,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    return M3EList(
      itemCount: 1,
      color: colorScheme.surfaceContainerLowest,
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Release Notes',
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (info.tagName.isNotEmpty)
                    _StatusPill(
                      label: info.tagName,
                      backgroundColor: colorScheme.secondaryContainer,
                      foregroundColor: colorScheme.onSecondaryContainer,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              info.releaseNotes.trim().isNotEmpty
                  ? info.releaseNotes.trim()
                  : 'Performance improvements, bug fixes, and stability updates.',
              style: textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeveloperSection(ColorScheme colorScheme) {
    return M3EList(
      itemCount: 2,
      color: colorScheme.surfaceContainerLowest,
      gap: 3,
      onTap: (index) {
        ZetaHaptics.light();
        if (index == 0) {
          _launchUrl('https://github.com/Abhishek-Maurya2');
        } else {
          _launchUrl('https://github.com/Abhishek-Maurya2/Zeta');
        }
      },
      itemBuilder: (context, index) {
        if (index == 0) {
          return M3EListItem(
            leading: CircleAvatar(
              radius: 20,
              backgroundColor: colorScheme.primaryContainer,
              child: ClipOval(
                child: Image.network(
                  'https://github.com/Abhishek-Maurya2.png',
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Text(
                    'AM',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
            ),
            headline: 'Abhishek Maurya',
            supportingText: 'Creator & Maintainer',
            trailing: Icon(
              Icons.open_in_new_rounded,
              size: 18,
              color: colorScheme.outline,
            ),
            onTap: () {
              ZetaHaptics.light();
              _launchUrl('https://github.com/Abhishek-Maurya2');
            },
          );
        }

        return M3EListItem(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHigh,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.code_rounded,
              size: 20,
              color: colorScheme.primary,
            ),
          ),
          headline: 'Zeta on GitHub',
          supportingText: 'Abhishek-Maurya2/Zeta',
          trailing: Icon(
            Icons.open_in_new_rounded,
            size: 18,
            color: colorScheme.outline,
          ),
          onTap: () {
            ZetaHaptics.light();
            _launchUrl('https://github.com/Abhishek-Maurya2/Zeta');
          },
        );
      },
    );
  }
}

/// Material 3 Expressive header for [UpdatesSection].
///
/// Separates app identity, semantic update state, and the primary action/progress
/// dock into a cohesive two-level tonal hierarchy with adaptive layout and
/// reduced-motion support.
class _UpdateSectionHeader extends StatelessWidget {
  final UpdateProvider updateProvider;
  final VoidCallback onCheckForUpdates;
  final VoidCallback onRedownloadAndInstall;

  const _UpdateSectionHeader({
    required this.updateProvider,
    required this.onCheckForUpdates,
    required this.onRedownloadAndInstall,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final successColors = context.theme.successColors;
    final textTheme = context.textTheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final presentation = _UpdateHeaderPresentation.resolve(
      provider: updateProvider,
      colorScheme: colorScheme,
      successColors: successColors,
    );

    final borderSide = presentation.accentBorderColor != null
        ? BorderSide(color: presentation.accentBorderColor!, width: 1)
        : BorderSide.none;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompactLayout = constraints.maxWidth < 380;
        final outerPadding = isCompactLayout ? 18.0 : 22.0;
        final dockHorizontalPadding = isCompactLayout ? 16.0 : 20.0;
        final animDuration =
            reduceMotion ? Duration.zero : M3MotionDuration.medium1;
        const outerRadius = Radius.circular(28);
        const innerRadius = Radius.circular(6);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Top Segment: Expressive Identity & Live Status ─────────
            M3ECard(
              variant: M3ECardVariant.filled,
              color: colorScheme.surfaceContainerLowest,
              border: borderSide,
              borderRadius: const BorderRadius.vertical(
                top: outerRadius,
                bottom: innerRadius,
              ),
              padding: EdgeInsets.all(outerPadding),
              animationDuration: animDuration,
              animationCurve: M3MotionEasing.emphasized,
              child: _UpdateIdentityRow(
                isCompactLayout: isCompactLayout,
                reduceMotion: reduceMotion,
                presentation: presentation,
                displayVersion: UpdatesSection.formatDisplayVersion(
                  updateProvider.currentVersion,
                ),
                textTheme: textTheme,
                colorScheme: colorScheme,
              ),
            ),

            const SizedBox(height: 3),

            // ── Bottom Segment: Connected Action & Progress Dock ─────────
            _UpdateActionDock(
              updateProvider: updateProvider,
              reduceMotion: reduceMotion,
              horizontalPadding: dockHorizontalPadding,
              outerRadius: outerRadius,
              innerRadius: innerRadius,
              onCheckForUpdates: onCheckForUpdates,
              onRedownloadAndInstall: onRedownloadAndInstall,
            ),
          ],
        );
      },
    );
  }
}

class _UpdateIdentityRow extends StatelessWidget {
  final bool isCompactLayout;
  final bool reduceMotion;
  final _UpdateHeaderPresentation presentation;
  final String displayVersion;
  final TextTheme textTheme;
  final ColorScheme colorScheme;

  const _UpdateIdentityRow({
    required this.isCompactLayout,
    required this.reduceMotion,
    required this.presentation,
    required this.displayVersion,
    required this.textTheme,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    final emblem = _UpdateBrandEmblem(
      status: presentation.status,
      shapeKind: presentation.emblemShape,
      containerColor: presentation.emblemContainerColor,
      reduceMotion: reduceMotion,
    );

    final details = _UpdateIdentityDetails(
      centered: isCompactLayout,
      presentation: presentation,
      displayVersion: displayVersion,
      textTheme: textTheme,
      colorScheme: colorScheme,
    );

    if (isCompactLayout) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          emblem,
          const SizedBox(height: 14),
          details,
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        emblem,
        const SizedBox(width: 18),
        Expanded(child: details),
      ],
    );
  }
}

class _UpdateBrandEmblem extends StatelessWidget {
  final UpdateStatus status;
  final M3EShapeKind shapeKind;
  final Color containerColor;
  final bool reduceMotion;

  const _UpdateBrandEmblem({
    required this.status,
    required this.shapeKind,
    required this.containerColor,
    required this.reduceMotion,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final successColors = context.theme.successColors;
    final showAttentionDot =
        status == UpdateStatus.updateAvailable ||
        status == UpdateStatus.downloaded;
    final badgeColor = status == UpdateStatus.downloaded
        ? successColors.success
        : colorScheme.tertiary;

    return ExcludeSemantics(
      child: M3EBadge(
        showDot: showAttentionDot,
        backgroundColor: badgeColor,
        offset: const Offset(6, 6),
        child: SizedBox(
          width: 92,
          height: 92,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedSwitcher(
                duration: reduceMotion ? Duration.zero : M3MotionDuration.medium2,
                switchInCurve: M3MotionEasing.emphasizedDecelerate,
                switchOutCurve: M3MotionEasing.emphasizedAccelerate,
                child: M3EShapeContainer(
                  key: ValueKey<String>('${status.name}_${shapeKind.name}'),
                  kind: shapeKind,
                  width: 92,
                  height: 92,
                  color: containerColor,
                ),
              ),
              const ZetaLogo(
                size: 58,
                borderRadius: M3EShapes.radiusLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpdateIdentityDetails extends StatelessWidget {
  final bool centered;
  final _UpdateHeaderPresentation presentation;
  final String displayVersion;
  final TextTheme textTheme;
  final ColorScheme colorScheme;

  const _UpdateIdentityDetails({
    required this.centered,
    required this.presentation,
    required this.displayVersion,
    required this.textTheme,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    final crossAlign =
        centered ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final wrapAlign = centered ? WrapAlignment.center : WrapAlignment.start;
    final textAlign = centered ? TextAlign.center : TextAlign.start;

    return Column(
      crossAxisAlignment: crossAlign,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: wrapAlign,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(
              'Zeta',
              style: textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurface,
                letterSpacing: -0.5,
                height: 1.1,
              ),
            ),
            _VersionTag(label: displayVersion),
          ],
        ),
        const SizedBox(height: 8),
        _StatusPill(
          icon: presentation.badgeIcon,
          label: presentation.badgeLabel,
          backgroundColor: presentation.badgeBackground,
          foregroundColor: presentation.badgeForeground,
        ),
        const SizedBox(height: 10),
        Semantics(
          liveRegion: true,
          child: Text(
            presentation.statusHeadline,
            textAlign: textAlign,
            style: textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          presentation.supportingMeta,
          textAlign: textAlign,
          style: textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _UpdateActionDock extends StatelessWidget {
  final UpdateProvider updateProvider;
  final bool reduceMotion;
  final double horizontalPadding;
  final Radius outerRadius;
  final Radius innerRadius;
  final VoidCallback onCheckForUpdates;
  final VoidCallback onRedownloadAndInstall;

  const _UpdateActionDock({
    required this.updateProvider,
    required this.reduceMotion,
    required this.horizontalPadding,
    required this.outerRadius,
    required this.innerRadius,
    required this.onCheckForUpdates,
    required this.onRedownloadAndInstall,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final successColors = context.theme.successColors;
    final textTheme = context.textTheme;
    final animDuration = reduceMotion ? Duration.zero : M3MotionDuration.short4;

    final Color dockColor;
    if (updateProvider.hasError) {
      dockColor = colorScheme.errorContainer;
    } else if (updateProvider.isDownloaded) {
      dockColor = successColors.successContainer.withValues(alpha: 0.45);
    } else if (updateProvider.isUpdateAvailable) {
      dockColor = colorScheme.tertiaryContainer.withValues(alpha: 0.50);
    } else {
      dockColor = colorScheme.surfaceContainerLowest;
    }

    return AnimatedSize(
      duration: reduceMotion ? Duration.zero : M3MotionDuration.medium2,
      curve: M3MotionEasing.emphasized,
      alignment: Alignment.topCenter,
      child: M3ECard(
        variant: M3ECardVariant.filled,
        color: dockColor,
        borderRadius: BorderRadius.vertical(
          top: innerRadius,
          bottom: outerRadius,
        ),
        padding: EdgeInsets.symmetric(
          horizontal: horizontalPadding,
          vertical: 14,
        ),
        animationDuration: animDuration,
        animationCurve: M3MotionEasing.standard,
        child: AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : M3MotionDuration.medium1,
          switchInCurve: M3MotionEasing.emphasizedDecelerate,
          switchOutCurve: M3MotionEasing.emphasizedAccelerate,
          child: _buildDockContent(context, colorScheme, textTheme),
        ),
      ),
    );
  }

  Widget _buildDockContent(
    BuildContext context,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    final info = updateProvider.updateInfo;

    if (updateProvider.isDownloading) {
      final dp = updateProvider.downloadProgress;
      final progress = dp != null && dp.progress > 0 ? dp.progress : null;
      final percentText =
          dp != null ? '${(dp.progress * 100).toStringAsFixed(0)}%' : '…';

      return Column(
        key: const ValueKey('dock_downloading'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  info != null
                      ? 'Downloading v${info.latestVersion}'
                      : 'Downloading package',
                  style: textTheme.labelLarge?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                percentText,
                style: textTheme.titleMedium?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w800,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: M3EShapes.radiusSmall,
            child: SizedBox(
              height: 14,
              child: M3EProgressIndicator.linearWavy(
                value: progress,
                color: colorScheme.primary,
                trackColor: colorScheme.primaryContainer,
                semanticsLabel: 'Update download progress',
                semanticsValue: percentText,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                dp != null
                    ? '${dp.transferredText} • ${dp.speedText}'
                    : 'Preparing package transfer…',
                style: textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              M3EButton.icon(
                icon: const Icon(Icons.close_rounded, size: 18),
                label: const Text('Cancel'),
                style: M3EButtonStyle.tonal,
                size: M3EButtonSize.sm.copyWith(height: 48),
                onPressed: () {
                  ZetaHaptics.light();
                  updateProvider.cancelDownload();
                },
              ),
            ],
          ),
        ],
      );
    }

    if (updateProvider.isDownloaded) {
      return SizedBox(
        key: const ValueKey('dock_downloaded'),
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            M3EButton.icon(
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Redownload'),
              style: M3EButtonStyle.outlined,
              size: M3EButtonSize.md,
              onPressed: onRedownloadAndInstall,
            ),
            M3EButton.icon(
              icon: const Icon(Icons.system_update_alt_rounded),
              label: Text(
                info != null
                    ? 'Install v${info.latestVersion}'
                    : 'Install Update',
              ),
              style: M3EButtonStyle.filled,
              size: M3EButtonSize.md,
              onPressed: () {
                ZetaHaptics.medium();
                updateProvider.install();
              },
            ),
          ],
        ),
      );
    }

    if (updateProvider.isUpdateAvailable && info != null) {
      final assetSize = info.platformAsset?.formattedSize ?? '';
      final sizeSuffix = assetSize.isNotEmpty ? ' ($assetSize)' : '';

      return SizedBox(
        key: const ValueKey('dock_available'),
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Text(
              assetSize.isNotEmpty
                  ? 'Release package • $assetSize'
                  : 'New release ready to download',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
            M3EButton.icon(
              icon: const Icon(Icons.download_rounded),
              label: Text('Update to v${info.latestVersion}$sizeSuffix'),
              style: M3EButtonStyle.filled,
              size: M3EButtonSize.md,
              onPressed: () {
                ZetaHaptics.medium();
                updateProvider.startDownload();
              },
            ),
          ],
        ),
      );
    }

    if (updateProvider.isChecking) {
      return Padding(
        key: const ValueKey('dock_checking'),
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const M3ELoadingIndicator(
              variant: M3ELoadingIndicatorVariant.contained,
              size: 40,
              semanticLabel: 'Checking for updates',
            ),
            const SizedBox(width: 14),
            Flexible(
              child: Text(
                'Checking GitHub releases…',
                style: textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (updateProvider.hasError) {
      return Column(
        key: const ValueKey('dock_error'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.error_outline_rounded,
                  size: 18,
                  color: colorScheme.onErrorContainer,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  updateProvider.errorMessage ?? 'Update check failed',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: M3EButton.icon(
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try Again'),
              style: M3EButtonStyle.filled,
              size: M3EButtonSize.md,
              onPressed: onCheckForUpdates,
            ),
          ),
        ],
      );
    }

    return SizedBox(
      key: const ValueKey('dock_idle_or_current'),
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Text(
            updateProvider.isUpToDate
                ? 'All fixes and improvements installed'
                : 'Check GitHub for the latest release',
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          M3EButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Check for Updates'),
            style: M3EButtonStyle.tonal,
            size: M3EButtonSize.md,
            onPressed: onCheckForUpdates,
          ),
        ],
      ),
    );
  }
}

class _UpdateHeaderPresentation {
  final UpdateStatus status;
  final M3EShapeKind emblemShape;
  final Color emblemContainerColor;
  final Color? accentBorderColor;
  final IconData badgeIcon;
  final String badgeLabel;
  final Color badgeBackground;
  final Color badgeForeground;
  final String statusHeadline;
  final String supportingMeta;

  const _UpdateHeaderPresentation({
    required this.status,
    required this.emblemShape,
    required this.emblemContainerColor,
    this.accentBorderColor,
    required this.badgeIcon,
    required this.badgeLabel,
    required this.badgeBackground,
    required this.badgeForeground,
    required this.statusHeadline,
    required this.supportingMeta,
  });

  factory _UpdateHeaderPresentation.resolve({
    required UpdateProvider provider,
    required ColorScheme colorScheme,
    required SuccessColors successColors,
  }) {
    final info = provider.updateInfo;
    final lastCheckedText = provider.lastCheckedAt != null
        ? 'Last checked ${_formatLastChecked(provider.lastCheckedAt!)}'
        : 'Updates via GitHub Releases';

    if (provider.isDownloading) {
      final dp = provider.downloadProgress;
      return _UpdateHeaderPresentation(
        status: UpdateStatus.downloading,
        emblemShape: M3EShapeKind.cookie9Sided,
        emblemContainerColor: colorScheme.primaryContainer,
        accentBorderColor: colorScheme.primary.withValues(alpha: 0.28),
        badgeIcon: Icons.downloading_rounded,
        badgeLabel: 'Downloading',
        badgeBackground: colorScheme.primaryContainer,
        badgeForeground: colorScheme.onPrimaryContainer,
        statusHeadline: info != null
            ? 'Downloading v${info.latestVersion}'
            : 'Downloading update',
        supportingMeta: dp != null
            ? '${dp.transferredText} • ${dp.speedText}'
            : 'Preparing package download…',
      );
    }

    if (provider.isDownloaded) {
      return _UpdateHeaderPresentation(
        status: UpdateStatus.downloaded,
        emblemShape: M3EShapeKind.flower,
        emblemContainerColor: successColors.successContainer,
        accentBorderColor: successColors.success.withValues(alpha: 0.35),
        badgeIcon: Icons.system_update_alt_rounded,
        badgeLabel: 'Ready to install',
        badgeBackground: successColors.successContainer,
        badgeForeground: successColors.onSuccessContainer,
        statusHeadline: info != null
            ? 'v${info.latestVersion} is ready to install'
            : 'Update ready to install',
        supportingMeta: 'Package downloaded — launch installer to finish',
      );
    }

    if (provider.isUpdateAvailable && info != null) {
      final assetSize = info.platformAsset?.formattedSize ?? '';
      return _UpdateHeaderPresentation(
        status: UpdateStatus.updateAvailable,
        emblemShape: M3EShapeKind.sunny,
        emblemContainerColor: colorScheme.tertiaryContainer,
        accentBorderColor: colorScheme.tertiary.withValues(alpha: 0.35),
        badgeIcon: Icons.new_releases_rounded,
        badgeLabel: 'Update available',
        badgeBackground: colorScheme.tertiaryContainer,
        badgeForeground: colorScheme.onTertiaryContainer,
        statusHeadline: 'Version ${info.latestVersion} is available',
        supportingMeta: assetSize.isNotEmpty
            ? 'Package size $assetSize • $lastCheckedText'
            : lastCheckedText,
      );
    }

    if (provider.isChecking) {
      return _UpdateHeaderPresentation(
        status: UpdateStatus.checking,
        emblemShape: M3EShapeKind.cookie6Sided,
        emblemContainerColor: colorScheme.secondaryContainer,
        badgeIcon: Icons.sync_rounded,
        badgeLabel: 'Checking',
        badgeBackground: colorScheme.secondaryContainer,
        badgeForeground: colorScheme.onSecondaryContainer,
        statusHeadline: 'Looking for new releases…',
        supportingMeta: 'Contacting GitHub Releases',
      );
    }

    if (provider.hasError) {
      return _UpdateHeaderPresentation(
        status: UpdateStatus.error,
        emblemShape: M3EShapeKind.square,
        emblemContainerColor: colorScheme.errorContainer,
        accentBorderColor: colorScheme.error.withValues(alpha: 0.35),
        badgeIcon: Icons.error_outline_rounded,
        badgeLabel: 'Check failed',
        badgeBackground: colorScheme.errorContainer,
        badgeForeground: colorScheme.onErrorContainer,
        statusHeadline: 'Couldn’t check for updates',
        supportingMeta: lastCheckedText,
      );
    }

    if (provider.isUpToDate) {
      return _UpdateHeaderPresentation(
        status: UpdateStatus.upToDate,
        emblemShape: M3EShapeKind.clover4Leaf,
        emblemContainerColor: successColors.successContainer,
        badgeIcon: Icons.verified_rounded,
        badgeLabel: 'Up to date',
        badgeBackground: successColors.successContainer,
        badgeForeground: successColors.onSuccessContainer,
        statusHeadline: 'You’re on the latest version',
        supportingMeta: lastCheckedText,
      );
    }

    return _UpdateHeaderPresentation(
      status: UpdateStatus.idle,
      emblemShape: M3EShapeKind.cookie4Sided,
      emblemContainerColor: colorScheme.primaryContainer,
      badgeIcon: Icons.info_outline_rounded,
      badgeLabel: 'Ready',
      badgeBackground: colorScheme.surfaceContainerHigh,
      badgeForeground: colorScheme.onSurfaceVariant,
      statusHeadline: 'Software updates & release info',
      supportingMeta: lastCheckedText,
    );
  }

  static String _formatLastChecked(DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}

class _VersionTag extends StatelessWidget {
  final String label;

  const _VersionTag({required this.label});

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: M3EShapes.radiusSmall,
      ),
      child: Text(
        label,
        style: textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: colorScheme.onSurfaceVariant,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  const _StatusPill({
    this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: foregroundColor),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              style: textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: foregroundColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
