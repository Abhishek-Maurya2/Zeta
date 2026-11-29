import 'package:zeta/core/core.dart';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:provider/provider.dart';

import '../../../components/glass_alert_dialog.dart';
import '../../../providers/theme_provider.dart';
import '../../../providers/profile_provider.dart';
import '../../../providers/task_provider.dart';
import '../../../providers/pomodoro_provider.dart';
import '../../../services/preferences_service.dart';
import '../../../utils/haptics.dart';
import 'settings_section_heading.dart';

class SyncDataSection extends StatefulWidget {
  final void Function(String message)? onToast;

  const SyncDataSection({super.key, this.onToast});

  @override
  State<SyncDataSection> createState() => _SyncDataSectionState();
}

class _SyncDataSectionState extends State<SyncDataSection> {
  bool _masterSyncEnabled = true;
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  void _loadState() {
    final prefs = PreferencesService.instance;
    final master = prefs.getBool('zeta_master_sync_enabled') ?? true;
    if (mounted) {
      setState(() {
        _masterSyncEnabled = master;
      });
    }
  }

  Future<void> _setMasterSyncEnabled(bool value) async {
    setState(() => _masterSyncEnabled = value);
    final prefs = PreferencesService.instance;
    await prefs.setBool('zeta_master_sync_enabled', value);
    if (value) {
      await _handleSync();
    }
  }

  Future<void> _handleSync() async {
    setState(() => _isSyncing = true);
    try {
      final taskFuture = context.read<TaskProvider>().syncWithCloud(
        force: true,
      );
      final pomodoroFuture = context.read<PomodoroProvider>().syncWithCloud(
        force: true,
      );
      final profileFuture = context.read<ProfileProvider>().syncProfileWithDb();
      await Future.wait([
        taskFuture,
        pomodoroFuture,
        profileFuture,
      ]);
      if (!mounted) return;
      widget.onToast?.call('Cloud sync completed successfully!');
    } catch (e) {
      if (!mounted) return;
      widget.onToast?.call('Sync note: $e');
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
  }

  void _exportAllData(
    BuildContext context,
    ThemeProvider themeProvider,
    TaskProvider taskProvider,
    PomodoroProvider pomodoroProvider,
  ) {
    final fullBackup = {
      'app': 'Zeta',
      'version': '1.0.0',
      'exportedAt': DateTime.now().toIso8601String(),
      'preferences': {
        'themeMode': themeProvider.themeMode.name,
        'seedColor':
            '#${themeProvider.seedColor.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}',
        'useSystemColor': themeProvider.useSystemColor,
        'variant': themeProvider.variant.name,
        'highContrast': themeProvider.highContrast,
        'animations': themeProvider.animations,
        'compactDensity': themeProvider.compactDensity,
        'fontScale': themeProvider.fontScale,
        'cornerStyle': themeProvider.cornerStyle,
        'typography': {
          'headings': themeProvider.headingsTypography.toJson(),
          'titles': themeProvider.titlesTypography.toJson(),
          'body': themeProvider.bodyTypography.toJson(),
          'labels': themeProvider.labelsTypography.toJson(),
        },
        'soundEffects': themeProvider.soundEffects,
        'autoSave': themeProvider.autoSave,
      },
      'tasks': taskProvider.allTasks.map((t) => t.toJson()).toList(),
      'binTasks': taskProvider.binTasks.map((t) => t.toJson()).toList(),
      'pomodoroSessions': pomodoroProvider.sessionLog
          .map((s) => s.toJson())
          .toList(),
    };

    final jsonStr = const JsonEncoder.withIndent('  ').convert(fullBackup);
    Clipboard.setData(ClipboardData(text: jsonStr));
    widget.onToast?.call(
      'Full backup copied to clipboard (${taskProvider.totalCount} tasks, ${pomodoroProvider.sessionLog.length} pomodoro sessions)!',
    );
  }

  void _showImportDialog(BuildContext context, ThemeProvider themeProvider) {
    final controller = TextEditingController();

    showGlassDialog<void>(
      context: context,
      builder: (dialogContext) {
        return GlassAlertDialog(
          scrollable: true,
          title: const Text('Import Configuration JSON'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste a Zeta configuration JSON below to restore preferences and styling:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 6,
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                decoration: InputDecoration(
                  hintText: '{\n  "themeMode": "dark",\n  ...\n}',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  contentPadding: const EdgeInsets.all(12),
                ),
              ),
            ],
          ),
          actions: [
            GlassButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            GlassButton(
              onPressed: () async {
                final text = controller.text.trim();
                if (text.isEmpty) return;

                try {
                  final parsed = jsonDecode(text) as Map<String, dynamic>;
                  final configMap =
                      parsed['preferences'] is Map<String, dynamic>
                      ? parsed['preferences'] as Map<String, dynamic>
                      : parsed;
                  final success = await themeProvider.importConfiguration(
                    configMap,
                  );
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }
                  if (success) {
                    widget.onToast?.call(
                      'Configuration imported successfully!',
                    );
                  } else {
                    widget.onToast?.call(
                      'Failed to parse configuration attributes',
                    );
                  }
                } catch (_) {
                  widget.onToast?.call('Invalid JSON format');
                }
              },
              isPrimary: true,
              child: const Text('Apply Configuration'),
            ),
          ],
        );
      },
    );
  }

  void _showResetDialog(BuildContext context, ThemeProvider themeProvider) {
    showGlassDialog<void>(
      context: context,
      builder: (dialogContext) {
        return GlassAlertDialog(
          title: const Text('Reset Workspace Configuration?'),
          content: const Text(
            'This will reset all theme preferences, appearance styling, and system settings to their initial defaults.',
          ),
          actions: [
            GlassButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            GlassButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                themeProvider.resetDefaults();
                widget.onToast?.call(
                  'All preferences reset to factory defaults.',
                );
              },
              isPrimary: true,
              child: const Text('Reset Defaults'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = context.colorScheme;
    final textTheme = context.textTheme;
    final taskProvider = context.watch<TaskProvider>();
    final pomodoroProvider = context.watch<PomodoroProvider>();
    final themeProvider = context.watch<ThemeProvider>();

    final isSyncBusy =
        _isSyncing ||
        taskProvider.isSyncing ||
        pomodoroProvider.isSyncing;

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ─── 1. Master Toggle Card (Android M3 Expressive pill) ───────────
            M3EList(
              itemCount: 1,
              outerRadius: 50,
              innerRadius: 50,
              color: _masterSyncEnabled
                  ? colorScheme.primaryContainer
                  : colorScheme.surfaceContainerHighest,
              onTap: (_) {
                ZetaHaptics.light();
                final newVal = !_masterSyncEnabled;
                _setMasterSyncEnabled(newVal);
                widget.onToast?.call(
                  newVal ? 'Sync turned on' : 'Sync turned off',
                );
              },
              itemBuilder: (context, index) => M3EListItem(
                headline: 'Use sync',
                trailing: M3ESwitch(
                  value: _masterSyncEnabled,
                  selectedIcon: const Icon(Icons.sync_rounded, size: 16),
                  unselectedIcon: const Icon(
                    Icons.sync_disabled_rounded,
                    size: 16,
                  ),
                  onChanged: (val) {
                    ZetaHaptics.light();
                    _setMasterSyncEnabled(val);
                    widget.onToast?.call(
                      val ? 'Sync turned on' : 'Sync turned off',
                    );
                  },
                ),
                onTap: () {
                  ZetaHaptics.light();
                  final newVal = !_masterSyncEnabled;
                  _setMasterSyncEnabled(newVal);
                  widget.onToast?.call(
                    newVal ? 'Sync turned on' : 'Sync turned off',
                  );
                },
              ),
            ),

            const SizedBox(height: 50),

            // ─── 2. Grouped Sub-Settings (M3E Segmented Column) ───────────────
            M3EList(
              itemCount: 1,
              color: colorScheme.surfaceContainerLowest,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final iconWidget = Container(
                      width: 45,
                      height: 45,
                      decoration: BoxDecoration(
                        color: _masterSyncEnabled
                            ? colorScheme.primary.withValues(alpha: 0.12)
                            : colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Icon(
                        _masterSyncEnabled
                            ? Icons.sync_alt_rounded
                            : Icons.sync_disabled_rounded,
                        color: _masterSyncEnabled
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant.withValues(
                                alpha: 0.38,
                              ),
                        size: 24,
                      ),
                    );

                    final infoWidget = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Cloud Sync',
                                style: textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.onSurface.withValues(
                                    alpha: _masterSyncEnabled ? 1.0 : 0.38,
                                  ),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: !_masterSyncEnabled
                                    ? colorScheme.surfaceContainerHighest
                                    : const Color(0xFF10B981)
                                          .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                !_masterSyncEnabled ? 'Paused' : 'Active',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: !_masterSyncEnabled
                                      ? colorScheme.onSurfaceVariant
                                      : const Color(0xFF10B981),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          !_masterSyncEnabled
                              ? 'Sync is paused. Turn on master switch to resume.'
                              : 'Auto-sync active',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant.withValues(
                              alpha: _masterSyncEnabled ? 1.0 : 0.38,
                            ),
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    );

                    final buttonsWidget = Opacity(
                      opacity: _masterSyncEnabled ? 1.0 : 0.38,
                      child: IgnorePointer(
                        ignoring: !_masterSyncEnabled,
                        child: M3EIconButton(
                          icon: isSyncBusy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: M3EProgressIndicator.circular(
                                    strokeWidth: 3,
                                    showTrack: false,
                                  ),
                                )
                              : const Icon(Icons.sync_rounded),
                          variant: M3EIconButtonVariant.filled,
                          width: M3EIconButtonWidth.wide,
                          onPressed: () {
                            if (!_masterSyncEnabled || isSyncBusy) return;
                            ZetaHaptics.light();
                            _handleSync();
                          },
                          tooltip: isSyncBusy
                              ? 'Syncing...'
                              : 'Sync cloud data now',
                          decoration: M3EIconButtonDecoration(
                            backgroundColor: WidgetStateProperty.all(
                              colorScheme.primaryContainer,
                            ),
                            foregroundColor: WidgetStateProperty.all(
                              colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ),
                    );

                    return Row(
                      children: [
                        iconWidget,
                        const SizedBox(width: 16),
                        Expanded(child: infoWidget),
                        const SizedBox(width: 8),
                        buttonsWidget,
                      ],
                    );
                  },
                ),
              ),
            ),

            const SizedBox(height: 24),

            // ─── BACKUP & RESTORE ────────────────────────────────────────────
            const SettingsSectionHeading('Backup & Restore'),
            const SizedBox(height: 12),

            M3EList(
              gap: 3,
              color: colorScheme.surfaceContainerLowest,
              itemCount: 2,
              onTap: (index) {
                if (index == 0) {
                  _exportAllData(
                    context,
                    themeProvider,
                    taskProvider,
                    pomodoroProvider,
                  );
                } else if (index == 1) {
                  _showImportDialog(context, themeProvider);
                }
              },
              itemBuilder: (context, index) {
                if (index == 0) {
                  return M3EListItem(
                    leading: Icon(
                      Icons.archive_outlined,
                      size: 22,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    headline: 'Export Backup',
                    supportingText: 'Tasks & Sessions',
                    trailing: M3EIconButton(
                      icon: const Icon(Icons.copy_rounded),
                      variant: M3EIconButtonVariant.filled,
                      width: M3EIconButtonWidth.wide,
                      decoration: M3EIconButtonDecoration(
                        backgroundColor: WidgetStateProperty.all(
                          colorScheme.primaryContainer,
                        ),
                        foregroundColor: WidgetStateProperty.all(
                          colorScheme.onPrimaryContainer,
                        ),
                      ),
                      onPressed: () => _exportAllData(
                        context,
                        themeProvider,
                        taskProvider,
                        pomodoroProvider,
                      ),
                    ),
                  );
                }
                return M3EListItem(
                  leading: Icon(
                    Icons.upload_file_rounded,
                    size: 22,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  headline: 'Import Configuration',
                  supportingText: 'Restore preferences from backup',
                  trailing: M3EIconButton(
                    icon: const Icon(Icons.file_upload_outlined),
                    variant: M3EIconButtonVariant.filled,
                    width: M3EIconButtonWidth.wide,
                    onPressed: () => _showImportDialog(context, themeProvider),
                    decoration: M3EIconButtonDecoration(
                      backgroundColor: WidgetStateProperty.all(
                        colorScheme.primaryContainer,
                      ),
                      foregroundColor: WidgetStateProperty.all(
                        colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 24),

            // ─── DATA & STORAGE ──────────────────────────────────────────────
            const SettingsSectionHeading('Data & Storage'),
            const SizedBox(height: 12),

            M3EList(
              gap: 3,
              color: colorScheme.surfaceContainerLowest,
              itemCount: 2,
              onTap: (index) {
                if (index == 1) {
                  _showResetDialog(context, themeProvider);
                }
              },
              itemBuilder: (context, index) {
                if (index == 0) {
                  return FutureBuilder<Map<String, dynamic>>(
                    future: themeProvider.calculateStorageUsage(
                      taskProvider.totalCount,
                      pomodoroProvider.sessionLog.length,
                    ),
                    builder: (context, snapshot) {
                      final storageStr =
                          snapshot.data?['formatted'] as String? ??
                          'Calculating...';
                      final keysCount = snapshot.data?['keysCount'] ?? 14;

                      return M3EListItem(
                        leading: Icon(
                          Icons.storage_rounded,
                          size: 22,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        headline: 'Local Storage Usage',
                        supportingText:
                            '${taskProvider.totalCount} tasks · ${pomodoroProvider.sessionLog.length} sessions · $keysCount prefs',
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            storageStr,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      );
                    },
                  );
                }
                return M3EListItem(
                  onTap: () => _showResetDialog(context, themeProvider),
                  leading: Icon(
                    Icons.restore_page_rounded,
                    size: 22,
                    color: colorScheme.error,
                  ),
                  headline: 'Reset All Preferences',
                  supportingText:
                      'Resets all appearance & settings to defaults',
                  trailing: M3EIconButton(
                    icon: const Icon(Icons.restore),
                    variant: M3EIconButtonVariant.filled,
                    width: M3EIconButtonWidth.wide,
                    onPressed: () => _showResetDialog(context, themeProvider),
                    decoration: M3EIconButtonDecoration(
                      backgroundColor: WidgetStateProperty.all(
                        colorScheme.primaryContainer,
                      ),
                      foregroundColor: WidgetStateProperty.all(
                        colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height:25),
          ],
        ),
      ),
    );
  }
}
