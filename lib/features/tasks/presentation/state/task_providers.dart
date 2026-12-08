import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../models/task.dart';
import '../../domain/task_filter.dart';
import '../../data/task_repository.dart';
import '../../../../core/sync/sync_coordinator.dart';

export '../../domain/task_filter.dart';
export '../../../../core/sync/sync_coordinator.dart'
    show SyncState, syncCoordinatorProvider;

/// Stream of all active tasks from local SQLite.
/// Managed off-thread by Drift, zero memory leaks with autoDispose.
final activeTasksStreamProvider = StreamProvider.autoDispose<List<Task>>((ref) {
  final repo = ref.watch(taskRepositoryProvider);
  return repo.watchActiveTasks();
});

/// Stream of bin tasks from local SQLite.
final binTasksStreamProvider = StreamProvider.autoDispose<List<Task>>((ref) {
  final repo = ref.watch(taskRepositoryProvider);
  return repo.watchBinTasks();
});

/// Current active task filter (all, completed, pending).
final taskFilterProvider = StateProvider<TaskFilter>((ref) => TaskFilter.all);

/// Current active task sort order.
final taskSortProvider = StateProvider<TaskSortOption>(
  (ref) => TaskSortOption.creationDesc,
);

/// Search query string.
final taskSearchQueryProvider = StateProvider<String>((ref) => '');

/// Memoized pending tasks (completed == false, deletedAt == null).
final pendingTasksProvider = Provider.autoDispose<List<Task>>((ref) {
  final tasks = ref.watch(activeTasksStreamProvider).value ?? const [];
  return tasks.where((t) => !t.completed && t.deletedAt == null).toList();
});

/// Memoized completed tasks (completed == true, deletedAt == null).
final completedTasksProvider = Provider.autoDispose<List<Task>>((ref) {
  final tasks = ref.watch(activeTasksStreamProvider).value ?? const [];
  return tasks.where((t) => t.completed && t.deletedAt == null).toList();
});

/// Memoized task counts: (total, pending, completed).
/// Lightweight record preventing UI badges from subscribing to entire task collections.
final taskCountsProvider =
    Provider.autoDispose<({int total, int pending, int completed})>((ref) {
      final tasks = ref.watch(activeTasksStreamProvider).value ?? const [];
      int pending = 0;
      int completed = 0;
      for (final t in tasks) {
        if (t.deletedAt != null) continue;
        if (t.completed) {
          completed++;
        } else {
          pending++;
        }
      }
      return (total: tasks.length, pending: pending, completed: completed);
    });

/// Family provider for specific task lookup.
final taskByIdProvider = Provider.autoDispose.family<Task?, String>((
  ref,
  taskId,
) {
  final tasks = ref.watch(activeTasksStreamProvider).value ?? const [];
  for (final t in tasks) {
    if (t.id == taskId) return t;
  }
  return null;
});

/// Family provider for subtasks of a specific task.
final subtasksProvider = Provider.autoDispose.family<List<Subtask>, String>((
  ref,
  taskId,
) {
  final task = ref.watch(taskByIdProvider(taskId));
  return task?.subtasks ?? const [];
});

/// Memoized filtered and sorted tasks.
/// Only recalculates when the underlying stream, filter, or query changes.
/// Prevents redundant widget rebuilds across the app.
final filteredTasksProvider = Provider.autoDispose<List<Task>>((ref) {
  final tasksAsync = ref.watch(activeTasksStreamProvider);
  final tasks = tasksAsync.value ?? const [];
  final filter = ref.watch(taskFilterProvider);
  final query = ref.watch(taskSearchQueryProvider).trim().toLowerCase();
  final sort = ref.watch(taskSortProvider);

  // 1. Filter
  var list = tasks.where((t) {
    if (t.deletedAt != null) return false;
    switch (filter) {
      case TaskFilter.all:
        return true;
      case TaskFilter.completed:
        return t.completed;
      case TaskFilter.pending:
        return !t.completed;
    }
  }).toList();

  // 2. Search query filter
  if (query.isNotEmpty) {
    list = list.where((t) {
      final titleMatch = t.title.toLowerCase().contains(query);
      final descMatch = t.description?.toLowerCase().contains(query) ?? false;
      return titleMatch || descMatch;
    }).toList();
  }

  // 3. Sort
  list.sort((a, b) {
    switch (sort) {
      case TaskSortOption.creationDesc:
        return b.createdAt.compareTo(a.createdAt);
      case TaskSortOption.creationAsc:
        return a.createdAt.compareTo(b.createdAt);
      case TaskSortOption.dueDate:
        if (a.dueDate == null && b.dueDate == null) return 0;
        if (a.dueDate == null) return 1;
        if (b.dueDate == null) return -1;
        final dateA = a.effectiveDueDateTime;
        final dateB = b.effectiveDueDateTime;
        if (dateA != null && dateB != null) return dateA.compareTo(dateB);
        return a.dueDate!.compareTo(b.dueDate!);
      case TaskSortOption.az:
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      case TaskSortOption.za:
        return b.title.toLowerCase().compareTo(a.title.toLowerCase());
    }
  });

  return list;
});

/// Bulk task selection notifier.
class SelectedTasksNotifier extends StateNotifier<Set<String>> {
  SelectedTasksNotifier() : super(const {});

  void toggle(String id) {
    if (state.contains(id)) {
      state = Set.from(state)..remove(id);
    } else {
      state = Set.from(state)..add(id);
    }
  }

  void selectAll(Iterable<String> ids) {
    state = Set.from(ids);
  }

  void clear() {
    if (state.isNotEmpty) {
      state = const {};
    }
  }
}

final selectedTaskIdsProvider =
    StateNotifierProvider<SelectedTasksNotifier, Set<String>>((ref) {
      return SelectedTasksNotifier();
    });

/// Currently selected task ID for editing in the Material 3 Expressive Supporting Pane.
final activeEditingTaskIdProvider = StateProvider<String?>((ref) => null);

/// Currently active editing task resolved from the active task stream.
final activeEditingTaskProvider = Provider.autoDispose<Task?>((ref) {
  final taskId = ref.watch(activeEditingTaskIdProvider);
  if (taskId == null) return null;
  return ref.watch(taskByIdProvider(taskId));
});

/// First-class real-time sync status provider for Riverpod consumers.
/// Exposes syncing state, online status, outbox backlog, and error details.
final syncStatusProvider = Provider.autoDispose<SyncState>((ref) {
  return ref.watch(syncCoordinatorProvider);
});

/// Primary active tasks stream provider (alias to [activeTasksStreamProvider]).
final tasksStreamProvider = activeTasksStreamProvider;

/// Controller providing clean task mutation primitives for Riverpod consumers.
class TaskController {
  final TaskRepository _repository;
  final SyncCoordinator? _syncCoordinator;

  TaskController(this._repository, this._syncCoordinator);

  /// Create or update a task with atomic SQLite persistence and outbox sync.
  Future<void> saveTask(Task task) => _repository.saveTask(task);

  /// Toggle completion state of a task with timestamp recording.
  Future<void> toggleTask(Task task) {
    final updated = task.copyWith(
      completed: !task.completed,
      completedAt: !task.completed ? DateTime.now() : null,
      clearCompletedAt: task.completed,
      updatedAt: DateTime.now(),
    );
    return _repository.saveTask(updated);
  }

  /// Soft-delete task to bin.
  Future<void> moveToBin(String taskId) => _repository.moveToBin(taskId);

  /// Restore task from bin.
  Future<void> restoreFromBin(String taskId) =>
      _repository.restoreFromBin(taskId);

  /// Permanently delete task from database and outbox.
  Future<void> permanentlyDelete(String taskId) =>
      _repository.permanentlyDeleteTask(taskId);

  /// Trigger debounced background synchronization.
  void triggerSync() => _syncCoordinator?.triggerSync();
}

/// Riverpod provider for [TaskController].
final taskControllerProvider = Provider.autoDispose<TaskController>((ref) {
  final repo = ref.watch(taskRepositoryProvider);
  final syncCoordinator = ref.watch(syncCoordinatorProvider.notifier);
  return TaskController(repo, syncCoordinator);
});
