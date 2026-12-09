import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../models/task.dart';
import '../models/task_category.dart';
import '../models/attachment.dart';
import '../utils/haptics.dart';
import '../services/preferences_service.dart';
import '../database/daos/task_dao.dart';
import '../services/supabase_sync_service.dart';
import '../repositories/task_repository.dart';
import '../utils/app_snackbar.dart';
import '../utils/performance_trace.dart';

enum TaskFilter { all, completed, pending }

enum TaskSortOption { creationDesc, creationAsc, dueDate, az, za }

enum CompletedTaskSortOption { newestFirst, oldestFirst }

class TaskProvider extends ChangeNotifier with WidgetsBindingObserver {
  static const String _soundEffectsKey = PreferencesService.keySoundEffects;
  static const String _filterPrefKey = PreferencesService.keyTaskFilter;
  static const String _categoryFilterPrefKey =
      PreferencesService.keyTaskCategoryFilter;
  static const String uncategorizedFilterValue = '__uncategorized__';
  static const String _sortByPrefKey = PreferencesService.keyTaskSortBy;
  static const String _completedSortByPrefKey =
      PreferencesService.keyCompletedTaskSortBy;

  final TaskRepository _repository;

  bool _isSyncing = false;
  bool _isDisposed = false;
  bool _isLoading = true;
  Object? _loadError;
  Timer? _startupSyncTimer;
  final ChangeNotifier uiChanges = ChangeNotifier();
  static const int _binPageSize = 50;
  int _binTotalCount = 0;
  bool _isLoadingMoreBin = false;
  bool _binHasMore = false;

  bool get isSyncing => _isSyncing || _repository.isSyncing;
  bool get isLoading => _isLoading;
  Object? get loadError => _loadError;
  DateTime? get lastSyncedAt => _repository.lastSyncedAt;
  String? get syncError => _repository.syncError;

  @override
  void notifyListeners() {
    if (!_isDisposed) {
      _allTasksSnapshot = null;
      _binTasksSnapshot = null;
      _cachedActiveTasks = null;
      _cachedDueActiveTasks = null;
      _cachedTodaysWorkload = null;
      super.notifyListeners();
    }
  }

  void _notifyUiChanges() {
    if (_isDisposed) return;
    uiChanges.notifyListeners();
    notifyListeners();
  }

  TaskProvider({
    TaskRepository? repository,
    TaskDao? taskDao,
    SupabaseSyncService? syncService,
  }) : _repository =
           repository ??
           TaskRepository(taskDao: taskDao, syncService: syncService) {
    try {
      WidgetsBinding.instance.addObserver(this);
    } catch (_) {}
    _loadFromStorage();
  }

  final Completer<void> _loadCompleter = Completer<void>();
  Future<void> get loadFuture => _loadCompleter.future;

  /// Reloads active tasks from Drift SQLite so background worker updates
  /// (e.g. from the Android Tasks widget) are reflected in memory on resume.
  Future<void> reloadFromLocalDatabase() async {
    await loadFuture;
    final activeTasks = await _repository.getActiveTasks();
    _tasks
      ..clear()
      ..addAll(activeTasks);
    _invalidateCache();
    notifyListeners();
  }

  final List<Task> _tasks = [];
  final List<Task> _binTasks = [];
  final List<TaskCategory> _categories = [];
  List<Task>? _allTasksSnapshot;
  List<Task>? _binTasksSnapshot;
  List<TaskCategory>? _categoriesSnapshot;
  Map<String, TaskCategory>? _categoriesById;

  static TaskFilter _loadInitialFilter() {
    try {
      final saved = PreferencesService.instance.getString(_filterPrefKey);
      if (saved != null) {
        return TaskFilter.values.firstWhere(
          (e) => e.name == saved,
          orElse: () => TaskFilter.all,
        );
      }
    } catch (_) {}
    return TaskFilter.all;
  }

  static String? _loadInitialCategoryFilter() {
    try {
      final saved = PreferencesService.instance.getString(
        _categoryFilterPrefKey,
      );
      if (saved != null && saved.trim().isNotEmpty) {
        return saved;
      }
    } catch (_) {}
    return null;
  }

  TaskFilter _filter = _loadInitialFilter();
  String? _selectedCategoryFilter = _loadInitialCategoryFilter();
  TaskSortOption _sortBy = TaskSortOption.creationDesc;
  CompletedTaskSortOption _completedSortBy =
      CompletedTaskSortOption.newestFirst;
  String _searchQuery = '';
  final Set<String> _expandedTaskIds = {};
  final Set<String> _selectedTaskIds = {};

  Task? _editingTask;
  String? _editingInitialTitle;
  String? _editingInitialDescription;
  String? _editingInitialDueDate;
  String? _editingInitialDueTime;
  bool? _editingInitialHasTime;
  String? _editingInitialCategoryId;
  List<Subtask>? _editingInitialSubtasks;
  bool _isEditPaneOpen = false;

  Map<String, dynamic>? _taskFormDraft;
  Map<String, dynamic>? get taskFormDraft => _taskFormDraft;

  Task? get editingTask => _editingTask;
  String? get editingInitialTitle => _editingInitialTitle;
  String? get editingInitialDescription => _editingInitialDescription;
  String? get editingInitialDueDate => _editingInitialDueDate;
  String? get editingInitialDueTime => _editingInitialDueTime;
  bool? get editingInitialHasTime => _editingInitialHasTime;
  String? get editingInitialCategoryId => _editingInitialCategoryId;
  List<Subtask>? get editingInitialSubtasks => _editingInitialSubtasks;
  bool get isEditPaneOpen => _isEditPaneOpen;

  bool get swapSwipeActions => PreferencesService.instance.swapSwipeActions;
  void setSwapSwipeActions(bool value) {
    PreferencesService.instance.setSwapSwipeActions(value);
    notifyListeners();
  }

  CompletedTaskSortOption get completedSortBy => _completedSortBy;
  void setCompletedSortBy(CompletedTaskSortOption sort) {
    if (_completedSortBy == sort) return;
    _completedSortBy = sort;
    PreferencesService.instance.setString(_completedSortByPrefKey, sort.name);
    _invalidateCache();
    notifyListeners();
  }

  void updateTaskDraft({
    String? title,
    String? description,
    String? dueDate,
    String? dueTime,
    bool? hasTime,
    String? categoryId,
    List<String>? subtasks,
    String? editingTaskId,
    bool? isCreating,
  }) {
    _taskFormDraft = {
      'title': title,
      'description': description,
      'dueDate': dueDate,
      'dueTime': dueTime,
      'hasTime': hasTime,
      'categoryId': categoryId,
      'subtasks': subtasks,
      'editingTaskId': editingTaskId,
      'isCreating': isCreating ?? (editingTaskId == null),
    };
    // Note: Do not call notifyListeners() here.
    // _taskFormDraft is strictly read by CrossDeviceService on a 2-second debounce.
    // Calling notifyListeners() on keystrokes causes full-app rebuild cascades.
  }

  void clearTaskDraft() {
    if (_taskFormDraft != null) {
      _taskFormDraft = null;
      notifyListeners();
    }
  }

  void openEditPane({
    Task? task,
    String? initialTitle,
    String? initialDescription,
    String? initialDueDate,
    String? initialDueTime,
    bool? initialHasTime,
    String? initialCategoryId,
    List<Subtask>? initialSubtasks,
  }) {
    _editingTask = task;
    _editingInitialTitle = initialTitle;
    _editingInitialDescription = initialDescription;
    _editingInitialDueDate = initialDueDate;
    _editingInitialDueTime = initialDueTime;
    _editingInitialHasTime = initialHasTime;
    _editingInitialCategoryId = initialCategoryId;
    _editingInitialSubtasks = initialSubtasks;
    _isEditPaneOpen = true;
    notifyListeners();
  }

  void closeEditPane() {
    if (_isEditPaneOpen) {
      _isEditPaneOpen = false;
      _editingTask = null;
      _editingInitialTitle = null;
      _editingInitialDescription = null;
      _editingInitialDueDate = null;
      _editingInitialDueTime = null;
      _editingInitialHasTime = null;
      _editingInitialCategoryId = null;
      _editingInitialSubtasks = null;
      _taskFormDraft = null;
      notifyListeners();
    }
  }

  List<Task> get allTasks => _allTasksSnapshot ??= List.unmodifiable(_tasks);
  List<Task> get binTasks => _binTasksSnapshot ??= List.unmodifiable(_binTasks);
  List<TaskCategory> get categories =>
      _categoriesSnapshot ??= List.unmodifiable(_categories);
  Map<String, TaskCategory> get categoriesById =>
      _categoriesById ??= Map.unmodifiable({
        for (final category in _categories) category.id: category,
      });
  TaskFilter get filter => _filter;
  String? get selectedCategoryFilter => _selectedCategoryFilter;
  bool get isCategoryFiltered => _selectedCategoryFilter != null;
  bool get isUncategorizedSelected =>
      _selectedCategoryFilter == uncategorizedFilterValue;
  TaskCategory? get selectedCategory {
    final filterId = _selectedCategoryFilter;
    if (filterId == null || filterId == uncategorizedFilterValue) return null;
    return categoriesById[filterId];
  }

  String get selectedCategoryLabel {
    if (_selectedCategoryFilter == uncategorizedFilterValue) {
      return 'Uncategorized';
    }
    return selectedCategory?.name ?? '';
  }

  TaskCategory? getCategoryById(String? categoryId) {
    if (categoryId == null || categoryId.isEmpty) return null;
    return categoriesById[categoryId];
  }

  TaskCategory? categoryFor(Task task) => getCategoryById(task.categoryId);

  int countForCategoryFilter(String? categoryFilter) {
    final map = categoriesById;
    return _tasks.where((task) {
      if (task.completed) return false;
      if (categoryFilter == null) return true;
      if (categoryFilter == uncategorizedFilterValue) {
        return task.categoryId == null || !map.containsKey(task.categoryId);
      }
      return task.categoryId == categoryFilter;
    }).length;
  }

  TaskSortOption get sortBy => _sortBy;
  String get searchQuery => _searchQuery;

  int? _cachedCompletedCount;
  List<Task>? _cachedActiveTasks;
  List<Task>? _cachedDueActiveTasks;
  String? _cachedWorkloadDateKey;
  ({
    int workload,
    int completedToday,
    List<({Task task, bool isCompleted})> tasks,
  })?
  _cachedTodaysWorkload;

  ({
    int workload,
    int completedToday,
    List<({Task task, bool isCompleted})> tasks,
  })
  getTodaysWorkload(DateTime today) {
    final key = '${today.year}-${today.month}-${today.day}';
    if (_cachedWorkloadDateKey == key && _cachedTodaysWorkload != null) {
      return _cachedTodaysWorkload!;
    }
    int workload = 0;
    int completedTodayCount = 0;
    final workloadTasks = <({Task task, bool isCompleted})>[];

    for (final task in _tasks) {
      final due = task.parsedDueDate;
      if (due == null) continue;

      final dueToday =
          due.year == today.year &&
          due.month == today.month &&
          due.day == today.day;
      final overdue = due.isBefore(today);
      final completedAt = task.completedAt;
      final wasCompletedToday =
          task.completed &&
          completedAt != null &&
          completedAt.year == today.year &&
          completedAt.month == today.month &&
          completedAt.day == today.day;
      final hasRecordedTaskCompletion = completedAt != null;
      final belongsToTodaysWorkload =
          dueToday ||
          (overdue &&
              (!task.completed ||
                  !hasRecordedTaskCompletion ||
                  wasCompletedToday));
      if (!belongsToTodaysWorkload) continue;

      workload++;
      if (wasCompletedToday) completedTodayCount++;
      workloadTasks.add((task: task, isCompleted: wasCompletedToday));
    }

    _cachedWorkloadDateKey = key;
    return _cachedTodaysWorkload = (
      workload: workload,
      completedToday: completedTodayCount,
      tasks: List.unmodifiable(workloadTasks),
    );
  }

  List<Task> get activeTasks => _cachedActiveTasks ??= List.unmodifiable(
    _tasks.where((t) => !t.completed && t.deletedAt == null),
  );

  List<Task> get dueActiveTasks {
    if (_cachedDueActiveTasks != null) return _cachedDueActiveTasks!;
    final list = activeTasks.where((t) => t.parsedDueDate != null).toList()
      ..sort(
        (a, b) => a.effectiveDueDateTime!.compareTo(b.effectiveDueDateTime!),
      );
    return _cachedDueActiveTasks = List.unmodifiable(list);
  }

  int get totalCount => _tasks.length;
  int get completedCount {
    if (_cachedCompletedCount != null) return _cachedCompletedCount!;
    int c = 0;
    for (final t in _tasks) {
      if (t.completed) c++;
    }
    _cachedCompletedCount = c;
    return c;
  }

  int get pendingCount => _tasks.length - completedCount;
  int get binCount => _binTasks.length;
  bool get isLoadingMoreBin => _isLoadingMoreBin;
  bool get binHasMore => _binHasMore;

  Future<void> loadMoreBinTasks() async {
    if (_isLoadingMoreBin || !_binHasMore) return;
    _isLoadingMoreBin = true;
    notifyListeners();
    try {
      final nextPage = await _repository.getBinTasksPage(
        limit: _binPageSize,
        offset: _binTasks.length,
      );
      _binTasks.addAll(nextPage.where((task) => task.title.trim().isNotEmpty));
      _binHasMore = _binTasks.length < _binTotalCount && nextPage.isNotEmpty;
      _invalidateCache();
    } finally {
      _isLoadingMoreBin = false;
      notifyListeners();
    }
  }

  Future<void> loadAllBinTasks() async {
    while (_binHasMore && !_isDisposed) {
      await loadMoreBinTasks();
    }
  }

  int _completedDisplayedCount = 5;
  int get completedDisplayedCount => _completedDisplayedCount;

  void loadMoreCompletedTasks() {
    _completedDisplayedCount += 5;
    notifyListeners();
  }

  void resetCompletedDisplayedCount() {
    _completedDisplayedCount = 5;
    notifyListeners();
  }

  bool isTaskExpanded(String taskId) => _expandedTaskIds.contains(taskId);

  List<Task>? _cachedFilteredAndSortedTasks;
  List<Task>? _cachedPendingTasks;
  List<Task>? _cachedCompletedTasks;
  Map<String, List<Task>>? _cachedTasksByDateKey;

  void _invalidateCache() {
    _allTasksSnapshot = null;
    _binTasksSnapshot = null;
    _categoriesSnapshot = null;
    _categoriesById = null;
    _cachedFilteredAndSortedTasks = null;
    _cachedPendingTasks = null;
    _cachedCompletedTasks = null;
    _cachedTasksByDateKey = null;
    _cachedCompletedCount = null;
  }

  /// Cached lookup of non-deleted tasks indexed by 'YYYY-M-D'.
  Map<String, List<Task>> get tasksByDateKey {
    if (_cachedTasksByDateKey != null) return _cachedTasksByDateKey!;
    final map = <String, List<Task>>{};
    for (final task in _tasks) {
      if (task.deletedAt != null) continue;
      final parsed = task.parsedDueDate;
      if (parsed != null) {
        final key = '${parsed.year}-${parsed.month}-${parsed.day}';
        (map[key] ??= []).add(task);
      }
    }
    for (final tasks in map.values) {
      tasks.sort(
        (a, b) => a.effectiveDueDateTime!.compareTo(b.effectiveDueDateTime!),
      );
    }
    _cachedTasksByDateKey = map;
    return _cachedTasksByDateKey!;
  }

  void setSearchQuery(String query) {
    final trimmed = query.trim();
    if (_searchQuery == trimmed) return;
    _searchQuery = trimmed;
    _invalidateCache();
    notifyListeners();
  }

  void clearSearchQuery() {
    if (_searchQuery.isEmpty) return;
    _searchQuery = '';
    _invalidateCache();
    notifyListeners();
  }

  // ─── Multi-Selection Support ───────────────────────────────────────────────

  bool get isSelectionMode => _selectedTaskIds.isNotEmpty;
  Set<String> get selectedTaskIds => Set.unmodifiable(_selectedTaskIds);
  int get selectedCount => _selectedTaskIds.length;

  bool isTaskSelected(String taskId) => _selectedTaskIds.contains(taskId);

  void toggleTaskSelection(String taskId) {
    if (_selectedTaskIds.contains(taskId)) {
      _selectedTaskIds.remove(taskId);
    } else {
      _selectedTaskIds.add(taskId);
    }
    _notifyUiChanges();
  }

  void selectTask(String taskId) {
    if (!_selectedTaskIds.contains(taskId)) {
      _selectedTaskIds.add(taskId);
      _notifyUiChanges();
    }
  }

  void selectAllTasks() {
    final visible = filteredAndSortedTasks;
    _selectedTaskIds.addAll(visible.map((t) => t.id));
    notifyListeners();
  }

  void clearSelection() {
    if (_selectedTaskIds.isNotEmpty) {
      _selectedTaskIds.clear();
      _notifyUiChanges();
    }
  }

  void toggleTaskExpanded(String taskId) {
    if (_expandedTaskIds.contains(taskId)) {
      _expandedTaskIds.remove(taskId);
    } else {
      _expandedTaskIds.add(taskId);
    }
    _notifyUiChanges();
  }

  void setFilter(TaskFilter filter) {
    if (_filter == filter) return;
    _filter = filter;
    _invalidateCache();
    notifyListeners();
    _persistFilter();
  }

  Future<void> _persistFilter() async {
    try {
      final prefs = PreferencesService.instance;
      await prefs.setString(_filterPrefKey, _filter.name);
    } catch (_) {}
  }

  void setCategoryFilter(String? categoryFilter) {
    final normalized = (categoryFilter == null || categoryFilter.trim().isEmpty)
        ? null
        : categoryFilter;
    if (_selectedCategoryFilter == normalized) return;
    _selectedCategoryFilter = normalized;
    _invalidateCache();
    notifyListeners();
    _persistCategoryFilter();
  }

  void clearCategoryFilter() => setCategoryFilter(null);

  Future<void> _persistCategoryFilter() async {
    try {
      final prefs = PreferencesService.instance;
      if (_selectedCategoryFilter == null) {
        await prefs.remove(_categoryFilterPrefKey);
      } else {
        await prefs.setString(_categoryFilterPrefKey, _selectedCategoryFilter!);
      }
    } catch (_) {}
  }

  void setSortBy(TaskSortOption sortBy) {
    if (_sortBy == sortBy) return;
    _sortBy = sortBy;
    _invalidateCache();
    notifyListeners();
    _persistSortOption();
  }

  void cycleSortOption() {
    const values = [
      TaskSortOption.creationDesc,
      TaskSortOption.creationAsc,
      TaskSortOption.dueDate,
    ];
    final currentIndex = values.indexOf(_sortBy);
    final nextIndex = currentIndex == -1 ? 0 : (currentIndex + 1) % values.length;
    _sortBy = values[nextIndex];
    _invalidateCache();
    notifyListeners();
    _persistSortOption();
  }

  Future<void> _persistSortOption() async {
    try {
      final prefs = PreferencesService.instance;
      await prefs.setString(_sortByPrefKey, _sortBy.name);
    } catch (_) {}
  }

  String getSortLabel(TaskSortOption sort) {
    switch (sort) {
      case TaskSortOption.creationDesc:
        return 'Newest';
      case TaskSortOption.creationAsc:
        return 'Oldest';
      case TaskSortOption.dueDate:
        return 'Due Date';
      case TaskSortOption.az:
        return 'A \u2192 Z';
      case TaskSortOption.za:
        return 'Z \u2192 A';
    }
  }

  IconData getSortIcon(TaskSortOption sort) {
    switch (sort) {
      case TaskSortOption.creationDesc:
        return Icons.schedule_rounded;
      case TaskSortOption.creationAsc:
        return Icons.history_rounded;
      case TaskSortOption.dueDate:
        return Icons.event_rounded;
      case TaskSortOption.az:
        return Icons.arrow_downward_rounded;
      case TaskSortOption.za:
        return Icons.arrow_upward_rounded;
    }
  }

  /// Returns true if [task] matches the given search query [query].
  static bool matchesSearch(Task task, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (task.title.toLowerCase().contains(q)) return true;
    if (task.description != null &&
        task.description!.toLowerCase().contains(q)) {
      return true;
    }
    if (task.dueDate != null && task.dueDate!.toLowerCase().contains(q)) {
      return true;
    }
    for (final subtask in task.subtasks) {
      if (subtask.title.toLowerCase().contains(q)) return true;
    }
    return false;
  }

  /// Searches active tasks directly by [query].
  List<Task> searchTasks(String query) {
    final q = query.trim();
    if (q.isEmpty) return [];
    return _tasks.where((t) => matchesSearch(t, q)).toList();
  }

  /// Searches bin tasks directly by [query].
  List<Task> searchBinTasks(String query) {
    final q = query.trim();
    if (q.isEmpty) return [];
    return _binTasks.where((t) => matchesSearch(t, q)).toList();
  }

  void _sortTaskList(List<Task> list) {
    list.sort((a, b) {
      if (a.completed != b.completed) {
        return a.completed ? 1 : -1;
      }
      if (a.completed && b.completed) {
        if (_completedSortBy == CompletedTaskSortOption.newestFirst) {
          final updateComp = b.updatedAt.compareTo(a.updatedAt);
          if (updateComp != 0) return updateComp;
          return b.createdAt.compareTo(a.createdAt);
        } else {
          final updateComp = a.updatedAt.compareTo(b.updatedAt);
          if (updateComp != 0) return updateComp;
          return a.createdAt.compareTo(b.createdAt);
        }
      }
      switch (_sortBy) {
        case TaskSortOption.creationDesc:
          return b.createdAt.compareTo(a.createdAt);
        case TaskSortOption.creationAsc:
          return a.createdAt.compareTo(b.createdAt);
        case TaskSortOption.dueDate:
          if (a.dueDate == null && b.dueDate == null) {
            return b.createdAt.compareTo(a.createdAt);
          }
          if (a.dueDate == null) return 1;
          if (b.dueDate == null) return -1;
          final dateA = a.effectiveDueDateTime;
          final dateB = b.effectiveDueDateTime;
          if (dateA != null && dateB != null) {
            final dateComp = dateA.compareTo(dateB);
            if (dateComp != 0) return dateComp;
          }
          return a.dueDate!.compareTo(b.dueDate!);
        case TaskSortOption.az:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        case TaskSortOption.za:
          return b.title.toLowerCase().compareTo(a.title.toLowerCase());
      }
    });
  }

  bool _matchesCategoryFilter(Task task) {
    final filterId = _selectedCategoryFilter;
    if (filterId == null) return true;
    final map = categoriesById;
    if (filterId == uncategorizedFilterValue) {
      return task.categoryId == null || !map.containsKey(task.categoryId);
    }
    return task.categoryId == filterId;
  }

  bool _matchesSearchWithCategory(Task task, String query) {
    if (matchesSearch(task, query)) return true;
    final cat = getCategoryById(task.categoryId);
    if (cat != null &&
        cat.name.toLowerCase().contains(query.trim().toLowerCase())) {
      return true;
    }
    return false;
  }

  List<Task> get filteredAndSortedTasks {
    if (_cachedFilteredAndSortedTasks != null) {
      return _cachedFilteredAndSortedTasks!;
    }
    final list = _tasks.where((task) {
      if (_filter == TaskFilter.pending && task.completed) return false;
      if (_filter == TaskFilter.completed && !task.completed) return false;
      if (!_matchesCategoryFilter(task)) return false;
      if (_searchQuery.isNotEmpty &&
          !_matchesSearchWithCategory(task, _searchQuery)) {
        return false;
      }
      return true;
    }).toList();

    _sortTaskList(list);

    _cachedFilteredAndSortedTasks = List.unmodifiable(list);
    return _cachedFilteredAndSortedTasks!;
  }

  List<Task> get pendingTasks {
    if (_cachedPendingTasks != null) return _cachedPendingTasks!;
    final list = _tasks.where((task) {
      if (task.completed) return false;
      if (!_matchesCategoryFilter(task)) return false;
      if (_searchQuery.isNotEmpty &&
          !_matchesSearchWithCategory(task, _searchQuery)) {
        return false;
      }
      return true;
    }).toList();
    _sortTaskList(list);
    _cachedPendingTasks = List.unmodifiable(list);
    return _cachedPendingTasks!;
  }

  List<Task> get completedTasks {
    if (_cachedCompletedTasks != null) return _cachedCompletedTasks!;
    final list = _tasks.where((task) {
      if (!task.completed) return false;
      if (!_matchesCategoryFilter(task)) return false;
      if (_searchQuery.isNotEmpty &&
          !_matchesSearchWithCategory(task, _searchQuery)) {
        return false;
      }
      return true;
    }).toList();
    _sortTaskList(list);
    _cachedCompletedTasks = List.unmodifiable(list);
    return _cachedCompletedTasks!;
  }

  Future<void> _loadFromStorage() =>
      traceAsync('tasks.load_local', _loadFromStorageImpl);

  Future<void> _deleteOldCompletedTasks() async {
    final cutoff = DateTime.now().subtract(const Duration(days: 30));
    final expiredIds = <String>{
      ..._tasks
          .where(
            (task) =>
                task.completed &&
                (task.completedAt ?? task.updatedAt).isBefore(cutoff),
          )
          .map((task) => task.id),
    };
    if (expiredIds.isEmpty) return;

    try {
      await _repository.deleteMultipleTasks(expiredIds);
      _tasks.removeWhere((task) => expiredIds.contains(task.id));
      _binTasks.removeWhere((task) => expiredIds.contains(task.id));
      _invalidateCache();
      debugPrint(
        'TaskProvider: Permanently deleted '
        '${expiredIds.length} completed tasks older than 30 days.',
      );
    } catch (e) {
      debugPrint('TaskProvider: Failed to delete old completed tasks: $e');
    }
  }

  Future<void> _loadFromStorageImpl() async {
    _isLoading = true;
    _loadError = null;
    notifyListeners();
    try {
      final prefs = PreferencesService.instance;

      // ── Load filter preference ──────────────────────────────────────────────
      final savedFilter = prefs.getString(_filterPrefKey);
      if (savedFilter != null) {
        _filter = TaskFilter.values.firstWhere(
          (e) => e.name == savedFilter,
          orElse: () => TaskFilter.all,
        );
      }

      // ── Load sort preference ────────────────────────────────────────────────
      final savedSort = prefs.getString(_sortByPrefKey);
      if (savedSort != null) {
        _sortBy = TaskSortOption.values.firstWhere(
          (e) => e.name == savedSort,
          orElse: () => TaskSortOption.creationDesc,
        );
        if (_sortBy == TaskSortOption.az || _sortBy == TaskSortOption.za) {
          _sortBy = TaskSortOption.creationDesc;
        }
      }
      final savedCompletedSort = prefs.getString(_completedSortByPrefKey);
      if (savedCompletedSort != null) {
        _completedSortBy = CompletedTaskSortOption.values.firstWhere(
          (e) => e.name == savedCompletedSort,
          orElse: () => CompletedTaskSortOption.newestFirst,
        );
      }

      // ── Load tasks & categories from SQLite (drift) ─────────────────────────
      final activeCategoriesFuture = _repository.getActiveCategories();
      final taskLists = await Future.wait<List<Task>>([
        _repository.getActiveTasks(),
        _repository.getBinTasksPage(limit: _binPageSize),
      ]);
      final activeCategories = await activeCategoriesFuture;
      final activeTasks = taskLists[0];
      final binTaskList = taskLists[1];
      _binTotalCount = await _repository.countBinTasks();

      _categories.clear();
      _categories.addAll(
        activeCategories.where((c) => c.name.trim().isNotEmpty),
      );
      if (_selectedCategoryFilter != null &&
          _selectedCategoryFilter != uncategorizedFilterValue &&
          !_categories.any((c) => c.id == _selectedCategoryFilter)) {
        _selectedCategoryFilter = null;
        unawaited(_persistCategoryFilter());
      }

      _tasks.clear();
      _tasks.addAll(activeTasks.where((t) => t.title.trim().isNotEmpty));

      _binTasks.clear();
      _binTasks.addAll(binTaskList.where((t) => t.title.trim().isNotEmpty));
      _binHasMore = _binTasks.length < _binTotalCount;

      await _deleteOldCompletedTasks();

      // ── 90-day bin eviction ─────────────────────────────────────────────────
      // Only bin tasks (already soft-deleted by the user) are evicted.
      final evicted = await _repository.evictOldBinTasks(retentionDays: 90);
      if (evicted > 0) {
        _binTasks.removeWhere(
          (t) =>
              t.deletedAt != null &&
              t.deletedAt!.isBefore(
                DateTime.now().subtract(const Duration(days: 90)),
              ),
        );
        debugPrint(
          'TaskProvider: Evicted $evicted bin tasks older than 90 days.',
        );
      }

      _invalidateCache();
      notifyListeners();
    } catch (e) {
      _loadError = e;
      debugPrint('TaskProvider: _loadFromStorage error - $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }

    // Subscribe to real-time changes from other clients
    _repository.subscribeToRealtime(onChange: _handleRemoteTaskChange);

    // Local tasks are ready; do not hold the app's initial task view on a full
    // paginated cloud reconciliation. Keep the sync, but start it after the
    // first interaction window.
    if (!_loadCompleter.isCompleted) {
      _loadCompleter.complete();
    }
    if (_isDisposed) return;
    _startupSyncTimer = Timer(const Duration(seconds: 4), () {
      if (!_isDisposed) unawaited(syncWithCloud());
    });
  }

  void _handleRemoteTaskChange(Task remoteTask, String eventType) {
    _invalidateCache();
    if (eventType == 'DELETE') {
      _tasks.removeWhere((t) => t.id == remoteTask.id);
      _binTasks.removeWhere((t) => t.id == remoteTask.id);
      unawaited(_repository.deleteTask(remoteTask.id, pushToCloud: false));
    } else {
      if (remoteTask.title.trim().isEmpty) return; // Discard empty tasks

      if (remoteTask.deletedAt != null) {
        _tasks.removeWhere((t) => t.id == remoteTask.id);
        final binIdx = _binTasks.indexWhere((t) => t.id == remoteTask.id);
        if (binIdx != -1) {
          _binTasks[binIdx] = remoteTask;
        } else {
          _binTasks.insert(0, remoteTask);
        }
      } else {
        _binTasks.removeWhere((t) => t.id == remoteTask.id);
        final taskIdx = _tasks.indexWhere((t) => t.id == remoteTask.id);
        if (taskIdx != -1) {
          _tasks[taskIdx] = remoteTask;
        } else {
          _tasks.insert(0, remoteTask);
        }
      }
      unawaited(_repository.saveTask(remoteTask, pushToCloud: false));
    }
    notifyListeners();
  }

  /// Synchronize all tasks with Supabase backend.
  ///
  /// Reconciles a complete paginated remote snapshot with local SQLite state.
  Future<void> syncWithCloud({bool force = false}) =>
      traceAsync('tasks.sync_cloud', () => _syncWithCloud(force: force));

  Future<void> _syncWithCloud({bool force = false}) async {
    if (_isDisposed || _isSyncing) return;
    final masterSync =
        PreferencesService.instance.getBool('zeta_master_sync_enabled') ?? true;
    if (!masterSync && !force) return;

    _startupSyncTimer?.cancel();
    _repository.subscribeToRealtime(onChange: _handleRemoteTaskChange);

    _isSyncing = true;
    notifyListeners();

    try {
      // Reconcile categories first so task chips render with up-to-date metadata.
      final remoteCategories = await _repository.pullRemoteCategories();
      if (remoteCategories != null && remoteCategories.isNotEmpty) {
        final merged = <TaskCategory>[];
        bool isCategoryDirty(TaskCategory c) =>
            c.lastSyncedAt == null || c.updatedAt.isAfter(c.lastSyncedAt!);
        final localDirtyCategoryIds = _categories
            .where(isCategoryDirty)
            .map((c) => c.id)
            .toSet();
        for (final remote in remoteCategories) {
          if (remote.deletedAt != null || remote.name.trim().isEmpty) continue;
          if (localDirtyCategoryIds.contains(remote.id)) continue;
          final idx = _categories.indexWhere((c) => c.id == remote.id);
          if (idx != -1) {
            _categories[idx] = remote;
          } else {
            _categories.add(remote);
          }
          merged.add(remote);
        }
        _categories.sort((a, b) {
          final order = a.sortOrder.compareTo(b.sortOrder);
          return order != 0
              ? order
              : a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
        if (merged.isNotEmpty) {
          await _repository.saveCategoriesBatch(merged, pushToCloud: false);
        }
      }

      // The repository drains its durable outbox before returning a remote
      // snapshot. Null means the pull failed and cannot be used to reconcile.
      final remoteSnapshot = await _repository.pullRemoteSnapshot();
      if (remoteSnapshot == null) return;
      final persistedTasks = <Task>[
        ...await _repository.getActiveTasks(),
        ...await _repository.getBinTasks(),
      ];
      final persistedById = {for (final task in persistedTasks) task.id: task};
      for (final task in [..._tasks, ..._binTasks]) {
        final persisted = persistedById[task.id];
        if (persisted != null &&
            persisted.updatedAt.millisecondsSinceEpoch ==
                task.updatedAt.millisecondsSinceEpoch) {
          task.lastSyncedAt = persisted.lastSyncedAt;
        }
      }

      // Use a complete paginated snapshot: the last local push timestamp is
      // not a safe remote change cursor across devices or clock skew.
      final remoteTasks = remoteSnapshot;
      remoteTasks.removeWhere((t) => t.title.trim().isEmpty);

      final remoteIds = remoteTasks.map((t) => t.id).toSet();
      bool isLocallyDirty(Task task) =>
          task.lastSyncedAt == null ||
          task.updatedAt.isAfter(task.lastSyncedAt!);
      final localDirtyIds = <String>{
        ..._tasks.where(isLocallyDirty).map((task) => task.id),
        ..._binTasks.where(isLocallyDirty).map((task) => task.id),
      };
      // Local unsynced edits take precedence until their outbox retry succeeds.
      remoteTasks.removeWhere((task) => localDirtyIds.contains(task.id));

      // Reconcile deletions only when remote snapshot is non-empty.
      // Eliminates destructive local task pruning when the remote server returns an empty list,
      // and guarantees offline unsynced tasks are never wiped.
      if (remoteSnapshot.isNotEmpty) {
        // 1. Reconcile Bin tasks. Keep local rows that have never synced or are locally dirty.
        final binTasksToPrune = _binTasks
            .where(
              (t) =>
                  t.lastSyncedAt != null &&
                  !localDirtyIds.contains(t.id) &&
                  !remoteIds.contains(t.id),
            )
            .toList();
        if (binTasksToPrune.isNotEmpty) {
          final pruneIds = binTasksToPrune.map((t) => t.id).toSet();
          _binTasks.removeWhere((t) => pruneIds.contains(t.id));
          await _repository.deleteMultipleTasks(pruneIds, pushToCloud: false);
          debugPrint(
            'TaskProvider: Pruned ${pruneIds.length} bin tasks absent from remote DB.',
          );
        }

        // 2. Reconcile active tasks. A synced local row absent remotely was
        // permanently deleted on another device. Never prune offline or dirty tasks.
        final activeTasksToPrune = _tasks
            .where(
              (t) =>
                  t.lastSyncedAt != null &&
                  !localDirtyIds.contains(t.id) &&
                  !remoteIds.contains(t.id),
            )
            .toList();
        if (activeTasksToPrune.isNotEmpty) {
          final pruneIds = activeTasksToPrune.map((t) => t.id).toSet();
          _tasks.removeWhere((t) => pruneIds.contains(t.id));
          await _repository.deleteMultipleTasks(pruneIds, pushToCloud: false);
          debugPrint(
            'TaskProvider: Pruned ${pruneIds.length} active tasks absent from remote DB.',
          );
        }
      }

      if (remoteTasks.isNotEmpty) {
        for (final remote in remoteTasks) {
          if (remote.deletedAt != null) {
            final idx = _binTasks.indexWhere((t) => t.id == remote.id);
            if (idx != -1) {
              _binTasks[idx] = remote;
            } else {
              _binTasks.add(remote);
            }
            _tasks.removeWhere((t) => t.id == remote.id);
          } else {
            final idx = _tasks.indexWhere((t) => t.id == remote.id);
            if (idx != -1) {
              _tasks[idx] = remote;
            } else {
              _tasks.add(remote);
            }
            _binTasks.removeWhere((t) => t.id == remote.id);
          }
        }
        // Persist merged remote tasks to local SQLite
        await _repository.saveTasksBatch(remoteTasks, pushToCloud: false);
      }

      // The startup cleanup runs before this cloud snapshot is merged, so run
      // it again to catch old completed tasks restored from another device.
      await _deleteOldCompletedTasks();

      // Clean up any empty tasks that may exist locally
      _tasks.removeWhere((t) => t.title.trim().isEmpty);
      _binTasks.removeWhere((t) => t.title.trim().isEmpty);
    } catch (e) {
      debugPrint('TaskProvider: syncWithCloud error - $e');
    } finally {
      _isSyncing = false;
      _invalidateCache();
      notifyListeners();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      syncWithCloud();
    }
  }

  Future<void> saveTasks() async {
    try {
      await _repository.saveTasksBatch([
        ..._tasks,
        ..._binTasks,
      ], pushToCloud: false);
    } catch (e) {
      debugPrint('TaskProvider: saveTasks error - $e');
    }
  }

  void _playSoundIfEnabled() async {
    try {
      final soundEnabled =
          PreferencesService.instance.getBool(_soundEffectsKey) ?? true;
      if (soundEnabled) {
        await SystemSound.play(SystemSoundType.click);
        ZetaHaptics.light();
      }
    } catch (_) {}
  }

  void toggleTask(String id) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index != -1) {
      final task = _tasks[index];
      if (!task.completed) {
        markTaskCompleted(id);
        return;
      }

      task.completed = false;
      final now = DateTime.now();
      task.completedAt = null;
      task.updatedAt = now;
      _invalidateCache();
      notifyListeners();
      unawaited(_repository.saveTask(task));
    }
  }

  /// Records an explicit task completion, independently from edits/subtasks.
  /// that same completion.
  void markTaskCompleted(String id) {
    final index = _tasks.indexWhere((task) => task.id == id);
    if (index == -1) return;

    final task = _tasks[index];
    final wasAlreadyCompleted = task.completed;
    if (wasAlreadyCompleted && task.completedAt != null) return;

    final now = DateTime.now();
    task.completed = true;
    task.completedAt ??= now;
    task.updatedAt = now;
    _playSoundIfEnabled();
    _invalidateCache();
    notifyListeners();
    unawaited(_repository.saveTask(task));
  }

  final Map<String, Timer> _subtaskCompletionTimers = {};

  /// Marks a parent complete from its subtasks without recording an explicit
  /// task-completion timestamp. Daily completion stats only count task actions.
  void _completeTaskFromSubtasks(String taskId) {
    final index = _tasks.indexWhere((task) => task.id == taskId);
    if (index == -1) return;

    final task = _tasks[index];
    if (task.completed) return;

    task.completed = true;
    task.completedAt = null;
    task.updatedAt = DateTime.now();
    _playSoundIfEnabled();
    _invalidateCache();
    notifyListeners();
    unawaited(_repository.saveTask(task));
  }

  void toggleSubtask(String taskId, String subtaskId, {BuildContext? context}) {
    final taskIndex = _tasks.indexWhere((t) => t.id == taskId);
    if (taskIndex != -1) {
      final subtaskIndex = _tasks[taskIndex].subtasks.indexWhere(
        (s) => s.id == subtaskId,
      );
      if (subtaskIndex != -1) {
        final isNowComplete =
            !_tasks[taskIndex].subtasks[subtaskIndex].completed;
        _tasks[taskIndex].subtasks[subtaskIndex].completed = isNowComplete;
        _tasks[taskIndex].updatedAt = DateTime.now();
        if (isNowComplete) {
          _playSoundIfEnabled();
        }
        _invalidateCache();
        notifyListeners();
        unawaited(_repository.saveTask(_tasks[taskIndex]));

        // Auto-complete parent task logic
        final currentTask = _tasks[taskIndex];
        _subtaskCompletionTimers[taskId]?.cancel();

        if (currentTask.subtasks.isNotEmpty &&
            currentTask.subtasks.every((s) => s.completed) &&
            !currentTask.completed) {
          _subtaskCompletionTimers[taskId] = Timer(
            const Duration(seconds: 3),
            () {
              final recheckIndex = _tasks.indexWhere((t) => t.id == taskId);
              if (recheckIndex != -1) {
                final taskToComplete = _tasks[recheckIndex];
                if (taskToComplete.subtasks.isNotEmpty &&
                    taskToComplete.subtasks.every((s) => s.completed) &&
                    !taskToComplete.completed) {
                  // Mark the parent complete without recording this as an
                  // explicit task completion for the daily stats.
                  _completeTaskFromSubtasks(taskId);

                  // Show toast with Undo button
                  AppSnackbar.show(
                    context,
                    message: 'Task marked as done.',
                    actionLabel: 'Undo',
                    duration: const Duration(seconds: 4),
                    onAction: () {
                      toggleTask(taskId);
                    },
                  );
                }
              }
            },
          );
        }
      }
    }
  }

  // ─── Category Management & Assignment ──────────────────────────────────────

  Future<TaskCategory> createCategory({
    required String name,
    int? colorValue,
    String? iconKey,
  }) async {
    final trimmed = name.trim();
    final existing = _categories.where(
      (c) => c.name.trim().toLowerCase() == trimmed.toLowerCase(),
    );
    if (existing.isNotEmpty) {
      return existing.first;
    }

    const palette = TaskCategory.presetColors;
    final defaultColor = palette[_categories.length % palette.length]
        .toARGB32();
    final now = DateTime.now();
    final category = TaskCategory(
      id: const Uuid().v4(),
      name: trimmed,
      colorValue: colorValue ?? defaultColor,
      iconKey: iconKey ?? TaskCategory.defaultIconKey,
      sortOrder: _categories.length,
      createdAt: now,
      updatedAt: now,
    );
    _categories.add(category);
    _invalidateCache();
    notifyListeners();
    await _repository.saveCategory(category);
    return category;
  }

  Future<void> updateCategory(
    String id, {
    String? name,
    int? colorValue,
    String? iconKey,
    int? sortOrder,
  }) async {
    final index = _categories.indexWhere((c) => c.id == id);
    if (index == -1) return;
    final category = _categories[index];
    final trimmedName = name?.trim();
    if (trimmedName != null && trimmedName.isNotEmpty) {
      category.name = trimmedName;
    }
    if (colorValue != null) category.colorValue = colorValue;
    if (iconKey != null) category.iconKey = iconKey;
    if (sortOrder != null) category.sortOrder = sortOrder;
    category.updatedAt = DateTime.now();
    _invalidateCache();
    notifyListeners();
    await _repository.saveCategory(category);
  }

  Future<void> deleteCategory(String id) async {
    final removedCount = _categories.length;
    _categories.removeWhere((c) => c.id == id);
    if (_categories.length == removedCount) return;

    final now = DateTime.now();
    for (final task in _tasks) {
      if (task.categoryId == id) {
        task.categoryId = null;
        task.updatedAt = now;
      }
    }
    for (final task in _binTasks) {
      if (task.categoryId == id) {
        task.categoryId = null;
        task.updatedAt = now;
      }
    }
    if (_selectedCategoryFilter == id) {
      _selectedCategoryFilter = null;
      unawaited(_persistCategoryFilter());
    }
    _invalidateCache();
    notifyListeners();
    await _repository.deleteCategory(id);
  }

  Future<void> reorderCategories(int oldIndex, int newIndex) async {
    if (oldIndex < 0 ||
        oldIndex >= _categories.length ||
        newIndex < 0 ||
        newIndex > _categories.length) {
      return;
    }
    if (newIndex > oldIndex) newIndex -= 1;
    if (oldIndex == newIndex) return;

    final moved = _categories.removeAt(oldIndex);
    _categories.insert(newIndex, moved);
    final now = DateTime.now();
    for (var i = 0; i < _categories.length; i++) {
      _categories[i].sortOrder = i;
      _categories[i].updatedAt = now;
    }
    _invalidateCache();
    notifyListeners();
    await _repository.saveCategoriesBatch(List.of(_categories));
  }

  void setTaskCategory(String taskId, String? categoryId) {
    final normalized = (categoryId == null || categoryId.trim().isEmpty)
        ? null
        : categoryId;
    final index = _tasks.indexWhere((t) => t.id == taskId);
    if (index == -1) return;
    final task = _tasks[index];
    if (task.categoryId == normalized) return;
    task.categoryId = normalized;
    task.updatedAt = DateTime.now();
    _invalidateCache();
    notifyListeners();
    unawaited(_repository.saveTask(task));
  }

  void setCategoryForSelectedTasks(String? categoryId) {
    if (_selectedTaskIds.isEmpty) return;
    final normalized = (categoryId == null || categoryId.trim().isEmpty)
        ? null
        : categoryId;
    final now = DateTime.now();
    final updated = <Task>[];
    for (final task in _tasks) {
      if (_selectedTaskIds.contains(task.id)) {
        if (task.categoryId != normalized) {
          task.categoryId = normalized;
          task.updatedAt = now;
          updated.add(task);
        }
      }
    }
    _selectedTaskIds.clear();
    _invalidateCache();
    notifyListeners();
    if (updated.isNotEmpty) {
      unawaited(_repository.saveTasksBatch(updated));
    }
    ZetaHaptics.medium();
  }

  Future<String> addTask({
    required String title,
    String? description,
    String? dueDate,
    bool hasTime = false,
    String? dueTime,
    String? categoryId,
    List<Subtask>? subtasks,
    List<AttachmentItem>? attachments,
  }) async {
    final newTask = Task(
      id: const Uuid().v4(),
      title: title,
      description: description,
      dueDate: dueDate,
      hasTime: hasTime,
      dueTime: dueTime,
      categoryId: categoryId,
      subtasks: subtasks ?? [],
      attachments: attachments ?? [],
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    _tasks.insert(0, newTask);
    _invalidateCache();
    notifyListeners();
    unawaited(_repository.saveTask(newTask));
    return newTask.id;
  }

  void updateTask(
    String id, {
    required String title,
    String? description,
    String? dueDate,
    bool hasTime = false,
    String? dueTime,
    String? categoryId,
    bool updateCategoryId = false,
    List<Subtask>? subtasks,
    List<AttachmentItem>? attachments,
  }) {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index != -1) {
      final task = _tasks[index];
      task.title = title;
      task.description = description;
      task.dueDate = dueDate;
      task.hasTime = hasTime;
      task.dueTime = dueTime;
      if (updateCategoryId) {
        task.categoryId = categoryId;
      }
      final now = DateTime.now();
      task.updatedAt = now;
      if (subtasks != null) task.subtasks = subtasks;
      if (attachments != null) task.attachments = attachments;
      _invalidateCache();
      notifyListeners();
      unawaited(_repository.saveTask(task));
    }
  }

  /// Moves active task to bin
  void deleteTask(String id) {
    _selectedTaskIds.remove(id);
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index != -1) {
      final task = _tasks.removeAt(index);
      task.deletedAt = DateTime.now();
      task.updatedAt = DateTime.now();
      _binTasks.insert(0, task);
      _invalidateCache();
      notifyListeners();
      unawaited(_repository.softDeleteTask(task));
    }
  }

  /// Batch deletes all currently selected tasks into the bin
  void deleteSelectedTasks() {
    if (_selectedTaskIds.isEmpty) return;
    final idsToDelete = _selectedTaskIds.toList();
    _selectedTaskIds.clear();

    final tasksToBin = <Task>[];
    for (final id in idsToDelete) {
      final index = _tasks.indexWhere((t) => t.id == id);
      if (index != -1) {
        final task = _tasks.removeAt(index);
        task.deletedAt = DateTime.now();
        task.updatedAt = DateTime.now();
        _binTasks.insert(0, task);
        tasksToBin.add(task);
      }
    }

    _invalidateCache();
    notifyListeners();
    if (tasksToBin.isNotEmpty) {
      unawaited(_repository.saveTasksBatch(tasksToBin));
    }
    ZetaHaptics.medium();
  }

  /// Batch marks all currently selected tasks as complete (or incomplete)
  void completeSelectedTasks({bool? markAs}) {
    if (_selectedTaskIds.isEmpty) return;
    final idsToToggle = _selectedTaskIds.toList();
    final selectedTasks = _tasks
        .where((t) => idsToToggle.contains(t.id))
        .toList();

    // If markAs is null, determine target: if any are incomplete, mark all complete; else incomplete
    final targetState = markAs ?? selectedTasks.any((t) => !t.completed);

    for (final task in selectedTasks) {
      final now = DateTime.now();
      final taskStateChanged = task.completed != targetState;
      final explicitCompletion =
          targetState && (!task.completed || task.completedAt == null);
      if (taskStateChanged) {
        task.completed = targetState;
      }
      if (explicitCompletion) task.completedAt = now;
      if (!targetState && taskStateChanged) task.completedAt = null;
      task.updatedAt = now;
      if (targetState) {
      } else {}
    }

    if (targetState) {
      _playSoundIfEnabled();
    }

    _selectedTaskIds.clear();
    _invalidateCache();
    notifyListeners();
    if (selectedTasks.isNotEmpty) {
      unawaited(_repository.saveTasksBatch(selectedTasks));
    }
    ZetaHaptics.medium();
  }

  /// Restores task from bin back to active tasks
  Future<void> restoreTask(String id) async {
    final index = _binTasks.indexWhere((t) => t.id == id);
    if (index != -1) {
      final task = await _repository.getTask(id) ?? _binTasks[index];
      _binTasks.removeAt(index);
      _binTotalCount = (_binTotalCount - 1).clamp(0, _binTotalCount);
      _binHasMore = _binTasks.length < _binTotalCount;
      task.deletedAt = null;
      task.updatedAt = DateTime.now();
      _tasks.insert(0, task);
      if (!task.completed) {}
      _invalidateCache();
      notifyListeners();
      unawaited(_repository.saveTask(task));
    }
  }

  /// Permanently removes task from bin
  Future<void> permanentlyDeleteTask(String id) async {
    if (_binTasks.any((t) => t.id == id)) {
      _binTasks.removeWhere((t) => t.id == id);
    }
    _binTotalCount = (_binTotalCount - 1).clamp(0, _binTotalCount);
    _binHasMore = _binTasks.length < _binTotalCount;
    await _repository.deleteTask(id);
    _invalidateCache();
    notifyListeners();
  }

  /// Permanently removes all tasks from bin
  Future<void> emptyBin() async {
    _binTasks.clear();
    _binTotalCount = 0;
    _binHasMore = false;
    _invalidateCache();
    notifyListeners();
    await _repository.clearBin();
  }

  /// Restores all tasks from bin back to active tasks
  Future<void> restoreAllFromBin() async {
    final restored = await _repository.getBinTasks();
    for (final task in restored) {
      task.deletedAt = null;
      task.updatedAt = DateTime.now();
      _tasks.insert(0, task);
      if (!task.completed) {}
    }
    _binTasks.clear();
    _binTotalCount = 0;
    _binHasMore = false;
    _invalidateCache();
    notifyListeners();
    if (restored.isNotEmpty) {
      unawaited(_repository.saveTasksBatch(restored));
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _startupSyncTimer?.cancel();
    try {
      WidgetsBinding.instance.removeObserver(this);
    } catch (_) {}
    uiChanges.dispose();
    super.dispose();
  }
}
