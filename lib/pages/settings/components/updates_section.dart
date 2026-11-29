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
              _buildHeroCard(context, updateProvider, colorScheme, textTheme),

              const SizedBox(height: 28),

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

  Widget _buildHeroCard(
    BuildContext context,
    UpdateProvider updateProvider,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    final displayVersion = formatDisplayVersion(updateProvider.currentVersion);
    final statusBadge = _resolveStatusBadge(updateProvider, colorScheme);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Expressive layered shape halo behind the app logo
          Stack(
            alignment: Alignment.center,
            children: [
              M3EShapeContainer(
                kind: M3EShapeKind.cookie4Sided,
                width: 118,
                height: 118,
                color: colorScheme.primaryContainer.withValues(alpha: 0.45),
              ),
              ZetaLogo(
                size: 86,
                borderRadius: BorderRadius.circular(22),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // App Name
          Text(
            'Zeta',
            style: textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: colorScheme.onSurface,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 8),

          // Version & Semantic Status Pills
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatusPill(
                label: displayVersion,
                backgroundColor: colorScheme.secondaryContainer,
                foregroundColor: colorScheme.onSecondaryContainer,
              ),
              _StatusPill(
                icon: statusBadge.icon,
                label: statusBadge.label,
                backgroundColor: statusBadge.backgroundColor,
                foregroundColor: statusBadge.foregroundColor,
              ),
            ],
          ),

          if (updateProvider.lastCheckedAt != null) ...[
            const SizedBox(height: 10),
            Text(
              'Last checked ${_formatLastChecked(updateProvider.lastCheckedAt!)}',
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],

          const SizedBox(height: 20),

          // Smooth M3E state transition for primary action / progress
          AnimatedSize(
            duration: M3MotionDuration.medium2,
            curve: M3MotionEasing.emphasized,
            child: AnimatedSwitcher(
              duration: M3MotionDuration.medium1,
              switchInCurve: M3MotionEasing.emphasizedDecelerate,
              switchOutCurve: M3MotionEasing.emphasizedAccelerate,
              child: _buildStatusActionArea(
                context,
                updateProvider,
                colorScheme,
                textTheme,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusActionArea(
    BuildContext context,
    UpdateProvider updateProvider,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    final info = updateProvider.updateInfo;

    if (updateProvider.isDownloading) {
      final dp = updateProvider.downloadProgress;
      final progress = dp != null && dp.progress > 0 ? dp.progress : null;
      return ConstrainedBox(
        key: const ValueKey('downloading'),
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 14,
                child: M3EProgressIndicator.linearWavy(
                  value: progress,
                  color: colorScheme.primary,
                  trackColor: colorScheme.primaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _StatusPill(
                  label: dp != null
                      ? '${(dp.progress * 100).toStringAsFixed(0)}% • ${dp.speedText}'
                      : 'Downloading package...',
                  backgroundColor: colorScheme.secondaryContainer,
                  foregroundColor: colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: 10),
                M3EButton.icon(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: const Text('Cancel'),
                  style: M3EButtonStyle.tonal,
                  size: M3EButtonSize.sm,
                  onPressed: () {
                    ZetaHaptics.light();
                    updateProvider.cancelDownload();
                  },
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (updateProvider.isDownloaded) {
      return Wrap(
        key: const ValueKey('downloaded'),
        alignment: WrapAlignment.center,
        spacing: 10,
        runSpacing: 10,
        children: [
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
          M3EButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Redownload'),
            style: M3EButtonStyle.tonal,
            size: M3EButtonSize.md,
            onPressed: () => _handleRedownloadAndInstall(updateProvider),
          ),
        ],
      );
    }

    if (updateProvider.isUpdateAvailable && info != null) {
      final assetSize = info.platformAsset?.formattedSize ?? '';
      final sizeSuffix = assetSize.isNotEmpty ? ' ($assetSize)' : '';
      return M3EButton.icon(
        key: const ValueKey('available'),
        icon: const Icon(Icons.download_rounded),
        label: Text('Update to v${info.latestVersion}$sizeSuffix'),
        style: M3EButtonStyle.filled,
        size: M3EButtonSize.md,
        onPressed: () {
          ZetaHaptics.medium();
          updateProvider.startDownload();
        },
      );
    }

    if (updateProvider.isChecking) {
      return Column(
        key: const ValueKey('checking'),
        mainAxisSize: MainAxisSize.min,
        children: [
          const M3ELoadingIndicator(
                                  variant:
                                      M3ELoadingIndicatorVariant.defaultStyle,
                                ),
          const SizedBox(height: 10),
          Text(
            'Checking for updates...',
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    if (updateProvider.hasError) {
      return Column(
        key: const ValueKey('error'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 18,
                  color: colorScheme.onErrorContainer,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    updateProvider.errorMessage ?? 'Update check failed',
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          M3EButton.icon(
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try Again'),
            style: M3EButtonStyle.filled,
            size: M3EButtonSize.md,
            onPressed: () => _handleCheckForUpdates(updateProvider),
          ),
        ],
      );
    }

    // Idle or Up-to-date
    return M3EButton.icon(
      key: const ValueKey('up_to_date'),
      icon: const Icon(Icons.refresh_rounded),
      label: const Text('Check for Updates'),
      style: M3EButtonStyle.tonal,
      size: M3EButtonSize.md,
      onPressed: () => _handleCheckForUpdates(updateProvider),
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
            Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Release Notes',
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                if (info.tagName.isNotEmpty) ...[
                  const Spacer(),
                  _StatusPill(
                    label: info.tagName,
                    backgroundColor: colorScheme.secondaryContainer,
                    foregroundColor: colorScheme.onSecondaryContainer,
                  ),
                ],
              ],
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

  _StatusBadgeData _resolveStatusBadge(
    UpdateProvider provider,
    ColorScheme colorScheme,
  ) {
    if (provider.isDownloading) {
      return _StatusBadgeData(
        icon: Icons.downloading_rounded,
        label: 'Downloading',
        backgroundColor: colorScheme.primaryContainer,
        foregroundColor: colorScheme.onPrimaryContainer,
      );
    }
    if (provider.isDownloaded) {
      return _StatusBadgeData(
        icon: Icons.system_update_alt_rounded,
        label: 'Ready to install',
        backgroundColor: colorScheme.primaryContainer,
        foregroundColor: colorScheme.onPrimaryContainer,
      );
    }
    if (provider.isUpdateAvailable) {
      return _StatusBadgeData(
        icon: Icons.new_releases_rounded,
        label: 'Update available',
        backgroundColor: colorScheme.tertiaryContainer,
        foregroundColor: colorScheme.onTertiaryContainer,
      );
    }
    if (provider.isChecking) {
      return _StatusBadgeData(
        icon: Icons.sync_rounded,
        label: 'Checking',
        backgroundColor: colorScheme.secondaryContainer,
        foregroundColor: colorScheme.onSecondaryContainer,
      );
    }
    if (provider.hasError) {
      return _StatusBadgeData(
        icon: Icons.error_outline_rounded,
        label: 'Check failed',
        backgroundColor: colorScheme.errorContainer,
        foregroundColor: colorScheme.onErrorContainer,
      );
    }
    return _StatusBadgeData(
      icon: Icons.verified_rounded,
      label: provider.isUpToDate ? 'Up to date' : 'Ready',
      backgroundColor: colorScheme.primaryContainer,
      foregroundColor: colorScheme.onPrimaryContainer,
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

class _StatusBadgeData {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  const _StatusBadgeData({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });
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
            Icon(icon, size: 14, color: foregroundColor),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: foregroundColor,
            ),
          ),
        ],
      ),
    );
  }
}
