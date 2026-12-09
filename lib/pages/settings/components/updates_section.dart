import 'package:zeta/core/core.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../components/zeta_logo.dart';
import '../../../models/update_model.dart';
import '../../../providers/update_provider.dart';
import '../../../theme/motion_tokens.dart';
import '../../../utils/haptics.dart';
import 'settings_section_heading.dart';

/// Material 3 Expressive Updates & About section.
class UpdatesSection extends StatelessWidget {
  final void Function(String message)? onToast;

  const UpdatesSection({super.key, this.onToast});

  static String formatDisplayVersion(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return 'v1.0.5';
    final (rawVersion, build) = switch (clean.split('+')) {
      [final v, final b, ...] => (v, b.trim()),
      _ => (clean, ''),
    };
    final semver = rawVersion.startsWith('v') ? rawVersion : 'v$rawVersion';
    return build.isNotEmpty && build != '0' ? '$semver (#$build)' : semver;
  }

  static String _assetSize(AppUpdateInfo? info) =>
      info?.platformAsset?.formattedSize ?? '';

  Future<void> _launchUrl(String url) async {
    final uri = Uri.parse(url);
    for (final mode in const [
      LaunchMode.externalApplication,
      LaunchMode.platformDefault,
    ]) {
      try {
        if (await launchUrl(uri, mode: mode)) return;
      } catch (_) {}
    }
    onToast?.call('Could not open link');
  }

  Future<void> _handleCheckForUpdates(UpdateProvider provider) async {
    ZetaHaptics.light();
    await provider.checkForUpdates();
    if (provider.isUpToDate) {
      onToast?.call('Zeta is up to date');
    } else if (provider.hasError) {
      onToast?.call(provider.errorMessage ?? 'Could not check for updates');
    }
  }

  Future<void> _handleRedownloadAndInstall(UpdateProvider provider) async {
    ZetaHaptics.medium();
    onToast?.call('Preparing download...');
    await provider.redownloadAndInstall();
    if (provider.hasError) {
      onToast?.call(provider.errorMessage ?? 'Download failed');
    }
  }

  Future<void> _handleInstall(UpdateProvider provider) async {
    ZetaHaptics.medium();
    final result = await provider.install();
    if (result?.type == ResultType.error) {
      onToast?.call(provider.errorMessage ?? 'Failed to launch installer');
    }
  }

  Future<void> _toggleAutoCheck(UpdateProvider provider, bool next) async {
    ZetaHaptics.light();
    await provider.saveSettings(autoCheck: next);
    onToast?.call(
      next
          ? 'Automatic update checks enabled'
          : 'Automatic update checks disabled',
    );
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
              _UpdateHeroCard(
                updateProvider: updateProvider,
                onCheckForUpdates: () => _handleCheckForUpdates(updateProvider),
                onRedownloadAndInstall: () =>
                    _handleRedownloadAndInstall(updateProvider),
                onInstall: () => _handleInstall(updateProvider),
              ),

              if (info != null) ...[
                const SizedBox(height: 28),
                SettingsSectionHeading(
                  updateProvider.isUpdateAvailable
                      ? "What's New • v${info.latestVersion}"
                      : 'Release Notes • v${info.latestVersion}',
                ),
                const SizedBox(height: 12),
                M3ECard(
                  variant: M3ECardVariant.filled,
                  color: colorScheme.surfaceContainerLowest,
                  borderRadius: M3EShapes.radiusLarge,
                  padding: const EdgeInsets.all(16),
                  child: SelectableText(
                    info.releaseNotes.trim().isNotEmpty
                        ? info.releaseNotes.trim()
                        : 'Bug fixes and stability improvements.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 28),
              const SettingsSectionHeading('Preferences'),
              const SizedBox(height: 12),
              _buildPreferencesList(updateProvider, colorScheme),

              const SizedBox(height: 28),
              const SettingsSectionHeading('About'),
              const SizedBox(height: 12),
              _buildAboutList(colorScheme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreferencesList(
    UpdateProvider updateProvider,
    ColorScheme colorScheme,
  ) {
    final isBusy = updateProvider.isDownloading || updateProvider.isChecking;
    // Avoid duplicating download/install CTAs already shown in the hero dock.
    final showReinstall =
        !(updateProvider.isUpdateAvailable || updateProvider.isDownloaded);
    final info = updateProvider.updateInfo;
    final assetSize = _assetSize(info);
    final reinstallSubtitle = info != null
        ? 'v${info.latestVersion}${assetSize.isNotEmpty ? ' • $assetSize' : ''}'
        : 'Fetch the latest release package';

    return M3EList(
      itemCount: showReinstall ? 2 : 1,
      color: colorScheme.surfaceContainerLowest,
      gap: 3,
      onTap: (index) {
        if (index == 0) {
          _toggleAutoCheck(updateProvider, !updateProvider.autoCheck);
        } else if (index == 1 && !isBusy) {
          _handleRedownloadAndInstall(updateProvider);
        }
      },
      itemBuilder: (context, index) {
        if (index == 0) {
          return M3EListItem(
            leading: Icon(
              Icons.update_rounded,
              size: 24,
              color: colorScheme.onSurfaceVariant,
            ),
            headline: 'Check Automatically',
            supportingText: 'Check for new releases in the background',
            trailing: M3ESwitch(
              value: updateProvider.autoCheck,
              selectedIcon: const Icon(Icons.check_rounded),
              unselectedIcon: const Icon(Icons.close_rounded),
              onChanged: (val) => _toggleAutoCheck(updateProvider, val),
            ),
          );
        }

        return M3EListItem(
          enabled: !isBusy,
          leading: Icon(
            Icons.downloading_rounded,
            size: 24,
            color: colorScheme.onSurfaceVariant,
          ),
          headline: 'Reinstall Latest',
          supportingText: isBusy ? 'Operation in progress…' : reinstallSubtitle,
          trailing: Icon(
            Icons.arrow_forward_rounded,
            size: 20,
            color: colorScheme.onSurfaceVariant,
          ),
        );
      },
    );
  }

  Widget _buildAboutList(ColorScheme colorScheme) {
    final items = [
      (
        leading: CircleAvatar(
          radius: 18,
          backgroundColor: colorScheme.primaryContainer,
          child: ClipOval(
            child: Image.network(
              'https://github.com/Abhishek-Maurya2.png',
              width: 36,
              height: 36,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Text(
                'AM',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
            ),
          ),
        ),
        headline: 'Abhishek Maurya',
        supportingText: 'Creator & Maintainer',
        url: 'https://github.com/Abhishek-Maurya2',
      ),
      (
        leading: Icon(
          Icons.code_rounded,
          size: 24,
          color: colorScheme.onSurfaceVariant,
        ),
        headline: 'Source Code',
        supportingText: 'github.com/Abhishek-Maurya2/Zeta',
        url: 'https://github.com/Abhishek-Maurya2/Zeta',
      ),
    ];

    return M3EList(
      itemCount: items.length,
      color: colorScheme.surfaceContainerLowest,
      gap: 3,
      onTap: (index) {
        ZetaHaptics.light();
        _launchUrl(items[index].url);
      },
      itemBuilder: (context, index) {
        final item = items[index];
        return M3EListItem(
          leading: item.leading,
          headline: item.headline,
          supportingText: item.supportingText,
          trailing: Icon(
            Icons.open_in_new_rounded,
            size: 18,
            color: colorScheme.outline,
          ),
        );
      },
    );
  }
}

class _UpdateHeroCard extends StatelessWidget {
  final UpdateProvider updateProvider;
  final VoidCallback onCheckForUpdates;
  final VoidCallback onRedownloadAndInstall;
  final VoidCallback onInstall;

  const _UpdateHeroCard({
    required this.updateProvider,
    required this.onCheckForUpdates,
    required this.onRedownloadAndInstall,
    required this.onInstall,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final successColors = context.theme.successColors;
    final textTheme = context.textTheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final presentation = _UpdatePresentation.resolve(
      provider: updateProvider,
      colorScheme: colorScheme,
      successColors: successColors,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompact = constraints.maxWidth < 380;
        final animDuration =
            reduceMotion ? Duration.zero : M3MotionDuration.medium1;
        const outerRadius = Radius.circular(28);
        const innerRadius = Radius.circular(8);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            M3ECard(
              variant: M3ECardVariant.filled,
              color: colorScheme.surfaceContainerLow,
              borderRadius: const BorderRadius.vertical(
                top: outerRadius,
                bottom: innerRadius,
              ),
              padding: EdgeInsets.all(isCompact ? 18 : 22),
              animationDuration: animDuration,
              animationCurve: M3MotionEasing.emphasized,
              child: _IdentityHeader(
                isCompact: isCompact,
                reduceMotion: reduceMotion,
                presentation: presentation,
                displayVersion: UpdatesSection.formatDisplayVersion(
                  updateProvider.currentVersion,
                ),
                textTheme: textTheme,
                colorScheme: colorScheme,
              ),
            ),
            const SizedBox(height: 4),
            _ActionDock(
              updateProvider: updateProvider,
              dockColor: presentation.dockColor,
              reduceMotion: reduceMotion,
              horizontalPadding: isCompact ? 16 : 20,
              outerRadius: outerRadius,
              innerRadius: innerRadius,
              onCheckForUpdates: onCheckForUpdates,
              onRedownloadAndInstall: onRedownloadAndInstall,
              onInstall: onInstall,
            ),
          ],
        );
      },
    );
  }
}

class _IdentityHeader extends StatelessWidget {
  final bool isCompact;
  final bool reduceMotion;
  final _UpdatePresentation presentation;
  final String displayVersion;
  final TextTheme textTheme;
  final ColorScheme colorScheme;

  const _IdentityHeader({
    required this.isCompact,
    required this.reduceMotion,
    required this.presentation,
    required this.displayVersion,
    required this.textTheme,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    final emblem = ExcludeSemantics(
      child: M3EBadge(
        showDot: presentation.showAttentionDot,
        backgroundColor: presentation.attentionBadgeColor,
        offset: const Offset(4, 4),
        child: SizedBox(
          width: 72,
          height: 72,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedSwitcher(
                duration: reduceMotion ? Duration.zero : M3MotionDuration.medium2,
                switchInCurve: M3MotionEasing.emphasizedDecelerate,
                switchOutCurve: M3MotionEasing.emphasizedAccelerate,
                child: M3EShapeContainer(
                  key: ValueKey<String>(
                    '${presentation.status.name}_${presentation.emblemShape.name}',
                  ),
                  kind: presentation.emblemShape,
                  width: 72,
                  height: 72,
                  color: presentation.emblemContainerColor,
                ),
              ),
              const ZetaLogo(
                size: 44,
                borderRadius: M3EShapes.radiusMedium,
              ),
            ],
          ),
        ),
      ),
    );

    final crossAlign =
        isCompact ? CrossAxisAlignment.center : CrossAxisAlignment.start;
    final wrapAlign = isCompact ? WrapAlignment.center : WrapAlignment.start;
    final textAlign = isCompact ? TextAlign.center : TextAlign.start;

    final details = Column(
      crossAxisAlignment: crossAlign,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: wrapAlign,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              'Zeta',
              style: textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: colorScheme.onSurface,
                letterSpacing: -0.4,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                borderRadius: M3EShapes.radiusSmall,
              ),
              child: Text(
                displayVersion,
                style: textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Semantics(
          liveRegion: true,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                presentation.statusIcon,
                size: 16,
                color: presentation.statusColor,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  presentation.statusText,
                  textAlign: textAlign,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: presentation.statusColor,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (presentation.metaText != null) ...[
          const SizedBox(height: 3),
          Text(
            presentation.metaText!,
            textAlign: textAlign,
            style: textTheme.bodySmall?.copyWith(
              color: presentation.metaColor ?? colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );

    if (isCompact) {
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

class _ActionDock extends StatelessWidget {
  final UpdateProvider updateProvider;
  final Color dockColor;
  final bool reduceMotion;
  final double horizontalPadding;
  final Radius outerRadius;
  final Radius innerRadius;
  final VoidCallback onCheckForUpdates;
  final VoidCallback onRedownloadAndInstall;
  final VoidCallback onInstall;

  const _ActionDock({
    required this.updateProvider,
    required this.dockColor,
    required this.reduceMotion,
    required this.horizontalPadding,
    required this.outerRadius,
    required this.innerRadius,
    required this.onCheckForUpdates,
    required this.onRedownloadAndInstall,
    required this.onInstall,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final animDuration = reduceMotion ? Duration.zero : M3MotionDuration.short4;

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
          child: _buildContent(context, colorScheme, textTheme),
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    final info = updateProvider.updateInfo;

    switch (updateProvider.status) {
      case UpdateStatus.downloading:
        final dp = updateProvider.downloadProgress;
        final progress = dp != null && dp.progress > 0 ? dp.progress : null;
        final percentText =
            dp != null ? '${(dp.progress * 100).toStringAsFixed(0)}%' : '…';

        return Column(
          key: const ValueKey('dock_downloading'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: M3EShapes.radiusSmall,
              child: SizedBox(
                height: 16,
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
            Row(
              children: [
                Expanded(
                  child: Text(
                    dp != null
                        ? '$percentText • ${dp.transferredText} • ${dp.speedText}'
                        : 'Starting download…',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                M3EButton.icon(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Cancel'),
                  style: M3EButtonStyle.tonal,
                  size: M3EButtonSize.sm.copyWith(height: 44),
                  onPressed: () {
                    ZetaHaptics.light();
                    updateProvider.cancelDownload();
                  },
                ),
              ],
            ),
          ],
        );

      case UpdateStatus.downloaded:
        return Center(
          key: const ValueKey('dock_downloaded'),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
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
                onPressed: onInstall,
              ),
            ],
          ),
        );

      case UpdateStatus.updateAvailable when info != null:
        final assetSize = UpdatesSection._assetSize(info);
        final sizeSuffix = assetSize.isNotEmpty ? ' ($assetSize)' : '';

        return Center(
          key: const ValueKey('dock_available'),
          child: M3EButton.icon(
            icon: const Icon(Icons.download_rounded),
            label: Text('Update to v${info.latestVersion}$sizeSuffix'),
            style: M3EButtonStyle.filled,
            size: M3EButtonSize.md,
            onPressed: () {
              ZetaHaptics.medium();
              updateProvider.startDownload();
            },
          ),
        );

      case UpdateStatus.checking:
        return Center(
          key: const ValueKey('dock_checking'),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const M3ELoadingIndicator(
                  variant: M3ELoadingIndicatorVariant.contained,
                  size: 36,
                  semanticLabel: 'Checking for updates',
                ),
                const SizedBox(width: 12),
                Text(
                  'Checking…',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        );

      case UpdateStatus.error:
        return Center(
          key: const ValueKey('dock_error'),
          child: M3EButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try Again'),
            style: M3EButtonStyle.filled,
            size: M3EButtonSize.md,
            onPressed: onCheckForUpdates,
          ),
        );

      case UpdateStatus.idle:
      case UpdateStatus.upToDate:
      case UpdateStatus.updateAvailable:
        return Center(
          key: const ValueKey('dock_idle_or_current'),
          child: M3EButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Check for Updates'),
            style: M3EButtonStyle.tonal,
            size: M3EButtonSize.md,
            onPressed: onCheckForUpdates,
          ),
        );
    }
  }
}

class _UpdatePresentation {
  final UpdateStatus status;
  final M3EShapeKind emblemShape;
  final Color emblemContainerColor;
  final Color dockColor;
  final bool showAttentionDot;
  final Color attentionBadgeColor;
  final IconData statusIcon;
  final Color statusColor;
  final String statusText;
  final String? metaText;
  final Color? metaColor;

  const _UpdatePresentation({
    required this.status,
    required this.emblemShape,
    required this.emblemContainerColor,
    required this.dockColor,
    this.showAttentionDot = false,
    this.attentionBadgeColor = Colors.transparent,
    required this.statusIcon,
    required this.statusColor,
    required this.statusText,
    this.metaText,
    this.metaColor,
  });

  factory _UpdatePresentation.resolve({
    required UpdateProvider provider,
    required ColorScheme colorScheme,
    required SuccessColors successColors,
  }) {
    final info = provider.updateInfo;
    final lastChecked = provider.lastCheckedAt != null
        ? 'Last checked ${_formatLastChecked(provider.lastCheckedAt!)}'
        : null;
    final err = provider.errorMessage?.trim();
    final nonEmptyError = (err != null && err.isNotEmpty) ? err : null;

    return switch (provider.status) {
      UpdateStatus.downloading => _UpdatePresentation(
          status: UpdateStatus.downloading,
          emblemShape: M3EShapeKind.cookie9Sided,
          emblemContainerColor: colorScheme.primaryContainer,
          dockColor: colorScheme.surfaceContainerLowest,
          statusIcon: Icons.downloading_rounded,
          statusColor: colorScheme.primary,
          statusText: info != null
              ? 'Downloading v${info.latestVersion}'
              : 'Downloading update',
        ),
      UpdateStatus.downloaded => _UpdatePresentation(
          status: UpdateStatus.downloaded,
          emblemShape: M3EShapeKind.flower,
          emblemContainerColor: successColors.successContainer,
          dockColor: successColors.successContainer.withValues(alpha: 0.45),
          showAttentionDot: true,
          attentionBadgeColor: successColors.success,
          statusIcon: Icons.system_update_alt_rounded,
          statusColor: successColors.success,
          statusText: info != null
              ? 'v${info.latestVersion} ready to install'
              : 'Ready to install',
          metaText: nonEmptyError,
          metaColor: nonEmptyError != null ? colorScheme.error : null,
        ),
      UpdateStatus.updateAvailable when info != null => _UpdatePresentation(
          status: UpdateStatus.updateAvailable,
          emblemShape: M3EShapeKind.sunny,
          emblemContainerColor: colorScheme.tertiaryContainer,
          dockColor: colorScheme.tertiaryContainer.withValues(alpha: 0.45),
          showAttentionDot: true,
          attentionBadgeColor: colorScheme.tertiary,
          statusIcon: Icons.new_releases_rounded,
          statusColor: colorScheme.tertiary,
          statusText: 'v${info.latestVersion} available',
          metaText: lastChecked,
        ),
      UpdateStatus.checking => _UpdatePresentation(
          status: UpdateStatus.checking,
          emblemShape: M3EShapeKind.cookie6Sided,
          emblemContainerColor: colorScheme.secondaryContainer,
          dockColor: colorScheme.surfaceContainerLowest,
          statusIcon: Icons.sync_rounded,
          statusColor: colorScheme.secondary,
          statusText: 'Checking for updates',
        ),
      UpdateStatus.error => _UpdatePresentation(
          status: UpdateStatus.error,
          emblemShape: M3EShapeKind.square,
          emblemContainerColor: colorScheme.errorContainer,
          dockColor: colorScheme.errorContainer.withValues(alpha: 0.5),
          statusIcon: Icons.error_outline_rounded,
          statusColor: colorScheme.error,
          statusText: 'Update check failed',
          metaText: nonEmptyError,
          metaColor: colorScheme.error,
        ),
      UpdateStatus.upToDate => _UpdatePresentation(
          status: UpdateStatus.upToDate,
          emblemShape: M3EShapeKind.clover4Leaf,
          emblemContainerColor: successColors.successContainer,
          dockColor: colorScheme.surfaceContainerLowest,
          statusIcon: Icons.verified_rounded,
          statusColor: successColors.success,
          statusText: 'Up to date',
          metaText: lastChecked,
        ),
      UpdateStatus.idle || UpdateStatus.updateAvailable => _UpdatePresentation(
          status: UpdateStatus.idle,
          emblemShape: M3EShapeKind.cookie4Sided,
          emblemContainerColor: colorScheme.primaryContainer,
          dockColor: colorScheme.surfaceContainerLowest,
          statusIcon: Icons.info_outline_rounded,
          statusColor: colorScheme.onSurfaceVariant,
          statusText: 'Software updates',
          metaText: lastChecked ?? 'GitHub Releases',
        ),
    };
  }

  static String _formatLastChecked(DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
