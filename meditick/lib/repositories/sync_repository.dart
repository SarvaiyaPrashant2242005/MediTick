import 'dart:async';
import 'dart:math' as math;

import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/models/sync_operation.dart';
import 'package:meditick/services/database_service.dart';

class SyncRepository {
  SyncRepository(this._db);

  final DatabaseService _db;

  List<SyncOperation> getAllOperations() {
    final ops = _db.syncQueueBox.values.toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return ops;
  }

  List<SyncOperation> getReadyOperations({DateTime? now}) {
    final current = (now ?? DateTime.now()).toUtc();
    return getAllOperations().where((op) {
      if (op.retryCount >= AppConstants.maxSyncRetries) return false;
      if (op.nextRetryAt != null && op.nextRetryAt!.isAfter(current)) {
        return false;
      }
      return true;
    }).toList();
  }

  int get pendingCount => _db.syncQueueBox.length;

  int get failedPermanentCount => _db.syncQueueBox.values
      .where((op) => op.retryCount >= AppConstants.maxSyncRetries)
      .length;

  Stream<int> watchPendingCount() {
    return Stream<int>.multi((controller) {
      controller.add(pendingCount);
      final sub = _db.syncQueueBox.watch().listen(
        (_) {
          if (!controller.isClosed) controller.add(pendingCount);
        },
        onError: controller.addError,
        onDone: controller.close,
      );
      controller.onCancel = sub.cancel;
    });
  }

  Future<SyncOperation> enqueue({
    required SyncEntityType entityType,
    required String entityId,
    required SyncOperationType operationType,
    DateTime? now,
  }) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final key = SyncOperation.queueKey(entityType, entityId);
    final existing = _db.syncQueueBox.get(key);

    final effectiveType = switch ((existing?.operationType, operationType)) {
      (SyncOperationType.create, SyncOperationType.update) =>
        SyncOperationType.create,
      (_, SyncOperationType.delete) => SyncOperationType.delete,
      _ => operationType,
    };

    final op = SyncOperation(
      id: key,
      entityType: entityType,
      entityId: entityId,
      operationType: effectiveType,
      retryCount: 0,
      nextRetryAt: null,
      lastError: null,
      createdAt: existing?.createdAt ?? timestamp,
      updatedAt: timestamp,
    );

    await _db.syncQueueBox.put(key, op);
    return op;
  }

  Future<SyncOperation?> markAttemptFailed(
    String key,
    String error, {
    DateTime? now,
  }) async {
    final existing = _db.syncQueueBox.get(key);
    if (existing == null) return null;

    final timestamp = (now ?? DateTime.now()).toUtc();
    final nextRetryCount = existing.retryCount + 1;
    final backoffSeconds = math.min(
      AppConstants.baseRetryDelay.inSeconds *
          math.pow(2, nextRetryCount - 1).toInt(),
      AppConstants.maxRetryDelay.inSeconds,
    );

    final updated = existing.copyWith(
      retryCount: nextRetryCount,
      nextRetryAt: timestamp.add(Duration(seconds: backoffSeconds)),
      lastError: error,
      updatedAt: timestamp,
    );

    await _db.syncQueueBox.put(key, updated);
    return updated;
  }

  Future<void> resetFailedRetries({DateTime? now}) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    for (final op in _db.syncQueueBox.values.toList()) {
      if (op.retryCount > 0 || op.nextRetryAt != null) {
        await _db.syncQueueBox.put(
          op.id,
          op.copyWith(
            retryCount: 0,
            clearNextRetryAt: true,
            clearLastError: true,
            updatedAt: timestamp,
          ),
        );
      }
    }
  }

  Future<void> remove(String key) async {
    await _db.syncQueueBox.delete(key);
  }

  Future<void> clearAll() async {
    await _db.syncQueueBox.clear();
  }
}
