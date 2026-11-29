import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/task.dart';
import '../models/task_category.dart';
import '../database/database_provider.dart';
import 'supabase_service.dart';
import 'network_service.dart';

/// Service responsible for bi-directional synchronization between local tasks and the
/// Supabase `public.tasks` table, including real-time change subscriptions.
class SupabaseSyncService {
  static final SupabaseSyncService _instance = SupabaseSyncService._internal();
  factory SupabaseSyncService() => _instance;
  SupabaseSyncService._internal() {
    _networkSubscription = NetworkService().onConnectivityChanged.listen((
      isOnline,
    ) {
      if (isOnline) {
        final reconnect = onNetworkReconnect;
        unawaited(reconnect != null ? reconnect() : processPendingQueue());
      }
    });
  }

  final SupabaseService _supabaseService = SupabaseService();
  final Map<String, Timer> _debounceTimers = {};
  RealtimeChannel? _realtimeChannel;
  StreamSubscription<bool>? _networkSubscription;
  bool _isSyncing = false;
  bool _isProcessingPendingQueue = false;
  DateTime? _lastSyncedAt;
  String? _lastError;

  bool get isSyncing => _isSyncing;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastError => _lastError;

  /// Safely returns the effective user ID if authenticated, or null otherwise.
  String? get effectiveUserId {
    try {
      if (!_supabaseService.isInitialized || !_supabaseService.isAuthenticated) {
        return null;
      }
      return _supabaseService.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Alias for [effectiveUserId] to safely retrieve the current user ID.
  String? get currentUserId => effectiveUserId;

  void Function(Task task, String eventType)? onRemoteChange;
  Future<void> Function(Task task, DateTime syncedAt)? onTaskSynced;
  Future<Task?> Function(String taskId)? getTaskForSync;
  void Function(TaskCategory category, String eventType)? onRemoteCategoryChange;
  Future<void> Function(TaskCategory category, DateTime syncedAt)?
  onCategorySynced;
  Future<TaskCategory?> Function(String categoryId)? getCategoryForSync;
  Future<void> Function()? onNetworkReconnect;

  bool _supportsRemoteCategoryColumn = true;
  bool _supportsRemoteCategoriesTable = true;

  bool _isMissingRemoteCategoryError(Object error, String target) {
    final msg = error.toString().toLowerCase();
    return msg.contains(target) &&
        (msg.contains('pgrst') ||
            msg.contains('schema cache') ||
            msg.contains('does not exist') ||
            msg.contains('column'));
  }

  final List<Task> _pendingQueue = [];
  final _outbox = DatabaseProvider.instance.syncOutboxDao;

  void endAccountSession() {
    _pendingQueue.clear();
    onRemoteChange = null;
    onTaskSynced = null;
    getTaskForSync = null;
    onRemoteCategoryChange = null;
    onCategorySynced = null;
    getCategoryForSync = null;
    onNetworkReconnect = null;
    _supportsRemoteCategoryColumn = true;
    _supportsRemoteCategoriesTable = true;
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
    _realtimeChannel?.unsubscribe();
    _realtimeChannel = null;
  }

  Future<void> queuePermanentDeletions(Iterable<String> taskIds) async {
    final userId = effectiveUserId;
    if (userId == null || userId.isEmpty) {
      debugPrint(
        'SupabaseSyncService: Skipping queuePermanentDeletions because user session is null/offline.',
      );
      return;
    }
    for (final taskId in taskIds) {
      await _outbox.enqueue(
        userId: userId,
        feature: 'tasks',
        entityType: 'task',
        entityId: Task.supabaseIdFor(taskId),
        operation: 'delete',
      );
    }
  }

  Future<Set<String>> _getPendingPermanentDeletions() async {
    final userId = effectiveUserId;
    if (userId == null || userId.isEmpty) return {};
    final pending = await _outbox.pendingForAccount(userId, feature: 'tasks');
    return pending
        .where(
          (item) => item.entityType == 'task' && item.operation == 'delete',
        )
        .map((item) => item.entityId)
        .toSet();
  }

  Future<Set<String>> _getPendingCategoryDeletions() async {
    final userId = effectiveUserId;
    if (userId == null || userId.isEmpty) return {};
    final pending = await _outbox.pendingForAccount(userId, feature: 'tasks');
    return pending
        .where(
          (item) =>
              item.entityType == 'task_category' && item.operation == 'delete',
        )
        .map((item) => item.entityId)
        .toSet();
  }

  Future<void> queueCategoryDeletions(Iterable<String> categoryIds) async {
    final userId = effectiveUserId;
    if (userId == null || userId.isEmpty) return;
    for (final categoryId in categoryIds) {
      await _outbox.enqueue(
        userId: userId,
        feature: 'tasks',
        entityType: 'task_category',
        entityId: Task.supabaseIdFor(categoryId),
        operation: 'delete',
      );
    }
  }

  /// Processes any queued offline tasks that previously failed to push,
  /// including tasks modified offline stored in SQLite and pending permanent deletions.
  Future<void> processPendingQueue() async {
    if (!_supabaseService.isInitialized ||
        !_supabaseService.isAuthenticated ||
        _isProcessingPendingQueue) {
      return;
    }
    _isProcessingPendingQueue = true;
    try {
      // Process each durable mutation in order. A newer operation replaces an
      // older one for the same entity, and the timestamp check protects it
      // from being acknowledged while this request is in flight.
      final userId = effectiveUserId;
      if (userId == null || userId.isEmpty) return;
      final pendingDeletions = await _outbox.pendingForAccount(
        userId,
        feature: 'tasks',
      );
      for (final item in pendingDeletions) {
        try {
          if (item.entityType == 'task_category') {
            if (!_supportsRemoteCategoriesTable) {
              await _outbox.complete(item.id, item.createdAtMs);
              continue;
            }
            if (item.operation == 'delete') {
              try {
                await _supabaseService.client
                    .from('task_categories')
                    .delete()
                    .eq('id', item.entityId)
                    .timeout(const Duration(seconds: 15));
                await _outbox.complete(item.id, item.createdAtMs);
              } catch (e) {
                if (_isMissingRemoteCategoryError(e, 'task_categories')) {
                  _supportsRemoteCategoriesTable = false;
                  await _outbox.complete(item.id, item.createdAtMs);
                } else {
                  rethrow;
                }
              }
            } else if (item.operation == 'upsert') {
              final category = await getCategoryForSync?.call(item.entityId);
              if (category == null || await pushCategory(category)) {
                await _outbox.complete(item.id, item.createdAtMs);
              } else {
                await _outbox.recordFailure(
                  item.id,
                  item.createdAtMs,
                  _lastError ?? 'Category push failed.',
                );
              }
            }
          } else if (item.operation == 'delete') {
            await _supabaseService.client
                .from('tasks')
                .delete()
                .eq('id', item.entityId)
                .timeout(const Duration(seconds: 15));
            await _outbox.complete(item.id, item.createdAtMs);
            debugPrint(
              'SupabaseSyncService: Successfully flushed pending permanent delete for ${item.entityId}',
            );
          } else if (item.operation == 'upsert') {
            final task = await getTaskForSync?.call(item.entityId);
            if (task == null || await pushTask(task)) {
              await _outbox.complete(item.id, item.createdAtMs);
            } else {
              await _outbox.recordFailure(
                item.id,
                item.createdAtMs,
                _lastError ?? 'Task push failed.',
              );
            }
          }
        } catch (error) {
          await _outbox.recordFailure(item.id, item.createdAtMs, error);
        }
      }

      // 2. Process in-memory retries. Durable unsynced rows are loaded by the
      // repository, which owns the local database boundary.
      if (_pendingQueue.isEmpty) return;
      final toProcess = List<Task>.from(_pendingQueue);
      _pendingQueue.clear();
      for (final task in toProcess) {
        final success = await pushTask(task);
        if (!success && !_pendingQueue.any((t) => t.id == task.id)) {
          _pendingQueue.add(task);
        }
      }
    } finally {
      _isProcessingPendingQueue = false;
    }
  }

  /// Pull tasks from Supabase `public.tasks` table.
  /// If [since] is provided, only retrieves tasks updated since that timestamp.
  Future<List<Task>> pullTasks({DateTime? since}) async {
    if (!_supabaseService.isInitialized ||
        !_supabaseService.isAuthenticated ||
        !NetworkService().isOnline) {
      _lastError = 'Supabase is unavailable or the device is offline.';
      return [];
    }

    _isSyncing = true;
    _lastError = null;

    try {
      final userId = effectiveUserId;
      if (userId == null || userId.isEmpty) {
        _lastError = 'No authenticated user session.';
        return [];
      }
      const pageSize = 1000;
      int offset = 0;
      final List<Task> tasks = [];
      bool hasMore = true;

      while (hasMore) {
        var query = _supabaseService.client
            .from('tasks')
            .select()
            .eq('user_id', userId);

        if (since != null) {
          query = query.gte('updated_at', since.toUtc().toIso8601String());
        }

        final response = await query
            .order('created_at', ascending: false)
            .range(offset, offset + pageSize - 1)
            .timeout(const Duration(seconds: 15));

        final rows = response as List<dynamic>;
        for (final row in rows) {
          tasks.add(Task.fromSupabaseRow(row as Map<String, dynamic>));
        }

        if (rows.length < pageSize) {
          hasMore = false;
        } else {
          offset += pageSize;
        }
      }

      _lastSyncedAt = DateTime.now();
      NetworkService().markOnline();
      final pendingDeletions = await _getPendingPermanentDeletions();
      final filteredTasks = pendingDeletions.isEmpty
          ? tasks
          : tasks
              .where(
                (t) =>
                    !pendingDeletions.contains(t.id) &&
                    !pendingDeletions.contains(Task.supabaseIdFor(t.id)),
              )
              .toList();
      debugPrint(
        'SupabaseSyncService: Pulled ${filteredTasks.length} tasks successfully (filtered ${tasks.length - filteredTasks.length} pending deletes).',
      );
      return filteredTasks;
    } catch (e) {
      _lastError = e.toString();
      NetworkService().markOffline();
      debugPrint('SupabaseSyncService: pullTasks failed - $e');
      return [];
    } finally {
      _isSyncing = false;
    }
  }

  /// Push a single task to Supabase with automatic 500ms debouncing.
  void scheduleDebouncedPush(Task task) {
    _debounceTimers[task.id]?.cancel();
    _debounceTimers[task.id] = Timer(
      const Duration(milliseconds: 500),
      () async {
        await pushTask(task);
        _debounceTimers.remove(task.id);
      },
    );
  }

  /// Immediately pushes a task to Supabase with retries.
  Future<bool> pushTask(Task task) async {
    _debounceTimers[task.id]?.cancel();
    _debounceTimers.remove(task.id);
    if (!_supabaseService.isInitialized ||
        !_supabaseService.isAuthenticated ||
        !NetworkService().isOnline) {
      if (!_pendingQueue.any((t) => t.id == task.id)) {
        _pendingQueue.add(task);
      }
      return false;
    }

    final userId = effectiveUserId;
    if (userId == null || userId.isEmpty) {
      if (!_pendingQueue.any((t) => t.id == task.id)) {
        _pendingQueue.add(task);
      }
      return false;
    }
    final row = task.toSupabaseRow(
      userId: userId,
      includeCategoryId: _supportsRemoteCategoryColumn,
    );

    int retryCount = 0;
    const maxRetries = 3;

    while (retryCount < maxRetries) {
      try {
        final effectiveRow = _supportsRemoteCategoryColumn
            ? row
            : task.toSupabaseRow(userId: userId, includeCategoryId: false);
        await _supabaseService.client
            .from('tasks')
            .upsert(effectiveRow)
            .timeout(const Duration(seconds: 15));
        debugPrint(
          'SupabaseSyncService: Upserted task "${task.title}" (${task.id})',
        );
        _lastSyncedAt = DateTime.now();
        _pendingQueue.removeWhere((t) => t.id == task.id);
        await onTaskSynced?.call(task, _lastSyncedAt!);
        task.lastSyncedAt = _lastSyncedAt;
        NetworkService().markOnline();
        return true;
      } catch (e) {
        if (_supportsRemoteCategoryColumn &&
            _isMissingRemoteCategoryError(e, 'category_id')) {
          _supportsRemoteCategoryColumn = false;
          debugPrint(
            'SupabaseSyncService: Remote tasks.category_id column unavailable; retrying task push without category_id.',
          );
          continue;
        }
        retryCount++;
        debugPrint(
          'SupabaseSyncService: Push attempt $retryCount failed for ${task.id}: $e',
        );
        if (retryCount >= maxRetries) {
          _lastError = e.toString();
          NetworkService().markOffline();
          if (!_pendingQueue.any((t) => t.id == task.id)) {
            _pendingQueue.add(task);
          }
          return false;
        }
        await Future.delayed(Duration(seconds: retryCount));
      }
    }
    return false;
  }

  /// Pull categories from Supabase `public.task_categories` table.
  /// Returns null when the remote table does not exist yet or fetch failed.
  Future<List<TaskCategory>?> pullCategories() async {
    if (!_supportsRemoteCategoriesTable ||
        !_supabaseService.isInitialized ||
        !_supabaseService.isAuthenticated ||
        !NetworkService().isOnline) {
      return null;
    }

    try {
      final userId = effectiveUserId;
      if (userId == null || userId.isEmpty) return null;

      final response = await _supabaseService.client
          .from('task_categories')
          .select()
          .eq('user_id', userId)
          .order('sort_order', ascending: true)
          .timeout(const Duration(seconds: 15));

      final pendingDeletions = await _getPendingCategoryDeletions();
      final categories = <TaskCategory>[];
      for (final row in (response as List<dynamic>)) {
        final cat = TaskCategory.fromSupabaseRow(row as Map<String, dynamic>);
        if (!pendingDeletions.contains(cat.id) &&
            !pendingDeletions.contains(Task.supabaseIdFor(cat.id))) {
          categories.add(cat);
        }
      }
      return categories;
    } catch (e) {
      if (_isMissingRemoteCategoryError(e, 'task_categories')) {
        _supportsRemoteCategoriesTable = false;
        debugPrint(
          'SupabaseSyncService: Remote task_categories table not found yet; staying local-only for categories.',
        );
      } else {
        debugPrint('SupabaseSyncService: pullCategories failed - $e');
      }
      return null;
    }
  }

  Future<bool> pushCategory(TaskCategory category) async {
    if (!_supportsRemoteCategoriesTable) return true;
    if (!_supabaseService.isInitialized ||
        !_supabaseService.isAuthenticated ||
        !NetworkService().isOnline) {
      return false;
    }

    final userId = effectiveUserId;
    if (userId == null || userId.isEmpty) return false;

    try {
      await _supabaseService.client
          .from('task_categories')
          .upsert(category.toSupabaseRow(userId: userId))
          .timeout(const Duration(seconds: 15));
      final syncedAt = DateTime.now();
      await onCategorySynced?.call(category, syncedAt);
      category.lastSyncedAt = syncedAt;
      return true;
    } catch (e) {
      if (_isMissingRemoteCategoryError(e, 'task_categories')) {
        _supportsRemoteCategoriesTable = false;
        return true;
      }
      debugPrint(
        'SupabaseSyncService: pushCategory failed for ${category.id}: $e',
      );
      return false;
    }
  }

  /// Soft deletes or permanently deletes a task in Supabase.
  Future<bool> deleteTask(String taskId, {bool soft = true}) async {
    if (!soft) {
      await queuePermanentDeletions([taskId]);
      return false;
    }
    if (!_supabaseService.isInitialized ||
        !_supabaseService.isAuthenticated ||
        !NetworkService().isOnline) {
      return false;
    }

    try {
      await _supabaseService.client
          .from('tasks')
          .update({
            'deleted_at': DateTime.now().toUtc().toIso8601String(),
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', taskId)
          .timeout(const Duration(seconds: 15));
      debugPrint('SupabaseSyncService: Soft-deleted task $taskId');
      return true;
    } catch (e) {
      debugPrint('SupabaseSyncService: deleteTask failed for $taskId - $e');
      _lastError = e.toString();
      return false;
    }
  }

  /// Subscribes to Realtime PostgreSQL changes on `public.tasks` table.
  ///
  /// Applies a server-side `user_id` row filter so only changes belonging to
  /// the current user are delivered — avoids unnecessary traffic in shared
  /// Supabase projects.
  void subscribeToRealtime({
    void Function(Task task, String eventType)? onChange,
  }) {
    if (!_supabaseService.isInitialized || !_supabaseService.isAuthenticated) return;
    if (onChange != null) onRemoteChange = onChange;

    final userId = effectiveUserId;
    if (userId == null || userId.isEmpty) return;

    _realtimeChannel?.unsubscribe();
    _realtimeChannel = _supabaseService.client
        .channel('public:tasks:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'tasks',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) {
            try {
              final eventType = payload.eventType.name;
              if (payload.newRecord.isNotEmpty) {
                final task = Task.fromSupabaseRow(payload.newRecord);
                onRemoteChange?.call(task, eventType);
              } else if (payload.oldRecord.isNotEmpty) {
                final task = Task.fromSupabaseRow(payload.oldRecord);
                onRemoteChange?.call(task, eventType);
              }
            } catch (e) {
              debugPrint(
                'SupabaseSyncService: Error handling realtime payload: $e',
              );
            }
          },
        )
        .subscribe();
    debugPrint(
      'SupabaseSyncService: Subscribed to Realtime channel public:tasks (user=$userId)',
    );
  }

  /// Clean up resources on disposal.
  void dispose() {
    for (final timer in _debounceTimers.values) {
      timer.cancel();
    }
    _debounceTimers.clear();
    _networkSubscription?.cancel();
    _realtimeChannel?.unsubscribe();
    _realtimeChannel = null;
  }
}
