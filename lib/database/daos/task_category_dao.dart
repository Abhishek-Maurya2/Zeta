import 'package:drift/drift.dart';

import '../../models/task_category.dart';
import '../account_scope.dart';
import '../app_database.dart';
import '../tables.dart';
import 'sync_outbox_dao.dart';

/// Data Access Object for [TaskCategoriesTable].
class TaskCategoryDao {
  final AppDatabase _db;

  TaskCategoryDao(this._db);

  Expression<bool> _owner(GeneratedColumn<String> userId) =>
      AccountScope.userId == null
      ? userId.isNull()
      : userId.equals(AccountScope.userId!);

  /// Returns all non-deleted categories ordered by sortOrder then name.
  Future<List<TaskCategory>> getActiveCategories() async {
    final rows =
        await (_db.select(_db.taskCategoriesTable)
              ..where((c) => c.deletedAtMs.isNull() & _owner(c.userId))
              ..orderBy([
                (c) => OrderingTerm.asc(c.sortOrder),
                (c) => OrderingTerm.asc(c.name),
              ]))
            .get();
    return rows.map(AppDatabase.rowToCategory).toList();
  }

  Future<TaskCategory?> getCategory(String categoryId) async {
    final row =
        await (_db.select(_db.taskCategoriesTable)..where(
              (c) => c.id.equals(categoryId) & _owner(c.userId),
            ))
            .getSingleOrNull();
    return row == null ? null : AppDatabase.rowToCategory(row);
  }

  Future<List<TaskCategory>> getUnsyncedCategories() async {
    final rows =
        await (_db.select(_db.taskCategoriesTable)..where(
              (c) =>
                  (c.lastSyncedAtMs.isNull() |
                      c.updatedAtMs.isBiggerThan(c.lastSyncedAtMs)) &
                  _owner(c.userId),
            ))
            .get();
    return rows.map(AppDatabase.rowToCategory).toList();
  }

  Future<bool> markCategorySynced(
    String categoryId,
    DateTime syncedAt, {
    required DateTime expectedUpdatedAt,
  }) async {
    final changed =
        await (_db.update(_db.taskCategoriesTable)..where(
              (c) =>
                  c.id.equals(categoryId) &
                  c.updatedAtMs.equals(
                    expectedUpdatedAt.millisecondsSinceEpoch,
                  ) &
                  _owner(c.userId),
            ))
            .write(
              TaskCategoriesTableCompanion(
                lastSyncedAtMs: Value(syncedAt.millisecondsSinceEpoch),
              ),
            );
    return changed > 0;
  }

  Future<void> upsertCategory(TaskCategory category) async {
    await _db
        .into(_db.taskCategoriesTable)
        .insertOnConflictUpdate(AppDatabase.categoryToCompanion(category));
  }

  Future<void> upsertCategoryAndQueue(TaskCategory category) async {
    await _db.transaction(() async {
      await upsertCategory(category);
      await _queueCategory(category.id);
    });
  }

  Future<void> upsertAll(List<TaskCategory> categories) async {
    await _db.batch((batch) {
      for (final category in categories) {
        batch.insert(
          _db.taskCategoriesTable,
          AppDatabase.categoryToCompanion(category),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  Future<void> _queueCategory(String categoryId) async {
    final userId = AccountScope.userId;
    if (userId == null) return;
    await SyncOutboxDao(_db).enqueue(
      userId: userId,
      feature: 'tasks',
      entityType: 'task_category',
      entityId: categoryId,
      operation: 'upsert',
    );
  }

  Future<void> hardDelete(String categoryId) async {
    await (_db.delete(
      _db.taskCategoriesTable,
    )..where((c) => c.id.equals(categoryId) & _owner(c.userId))).go();
  }

  Future<int> hardDeleteMany(Iterable<String> categoryIds) async {
    if (categoryIds.isEmpty) return 0;
    return (_db.delete(_db.taskCategoriesTable)
          ..where((c) => c.id.isIn(categoryIds) & _owner(c.userId)))
        .go();
  }

  Future<void> clearAll() async {
    await (_db.delete(
      _db.taskCategoriesTable,
    )..where((c) => _owner(c.userId))).go();
  }
}
