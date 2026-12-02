import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/core/utils/id_generator.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/sync_operation.dart';
import 'package:meditick/models/sync_status.dart';
import 'package:meditick/repositories/sync_repository.dart';
import 'package:meditick/services/database_service.dart';

class DoseRepository {
  DoseRepository(this._db, this._syncRepo);

  final DatabaseService _db;
  final SyncRepository _syncRepo;

  List<DoseRecord> getAllDoses({bool includeDeleted = false}) {
    final list = _db.doseRecordsBox.values.where((d) {
      return includeDeleted || !d.isDeleted;
    }).toList()..sort((a, b) => b.scheduledTime.compareTo(a.scheduledTime));
    return list;
  }

  DoseRecord? getById(String id, {bool includeDeleted = false}) {
    final record = _db.doseRecordsBox.get(id);
    if (record == null) return null;
    if (!includeDeleted && record.isDeleted) return null;
    return record;
  }

  List<DoseRecord> getDosesForLocalDay(DateTime localDay) {
    final dayStartLocal = DateTime(localDay.year, localDay.month, localDay.day);
    final dayEndLocal = dayStartLocal.add(const Duration(days: 1));
    final list = _db.doseRecordsBox.values.where((d) {
      if (d.isDeleted) return false;
      final local = d.scheduledTime.toLocal();
      return !local.isBefore(dayStartLocal) && local.isBefore(dayEndLocal);
    }).toList()..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
    return list;
  }

  List<DoseRecord> getUpcomingScheduledDoses({DateTime? from}) {
    final threshold = (from ?? DateTime.now()).toUtc();
    final list = _db.doseRecordsBox.values.where((d) {
      return !d.isDeleted &&
          d.status == DoseStatus.scheduled &&
          d.scheduledTime.isAfter(threshold);
    }).toList()..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
    return list;
  }

  Stream<List<DoseRecord>> watchDoses({bool includeDeleted = false}) {
    return Stream<List<DoseRecord>>.multi((controller) {
      controller.add(getAllDoses(includeDeleted: includeDeleted));
      final sub = _db.doseRecordsBox.watch().listen(
        (_) {
          if (!controller.isClosed) {
            controller.add(getAllDoses(includeDeleted: includeDeleted));
          }
        },
        onError: controller.addError,
        onDone: controller.close,
      );
      controller.onCancel = sub.cancel;
    });
  }

  /// Ensures scheduled DoseRecords exist for active medicines in [fromLocal, toLocal]
  /// without duplicating slots or overwriting user-acted doses (taken/skipped/missed).
  Future<List<DoseRecord>> reconcileScheduleWindow({
    required List<Medicine> activeMedicines,
    required DateTime fromLocal,
    required DateTime toLocal,
    DateTime? now,
  }) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final createdOrExisting = <DoseRecord>[];

    for (final medicine in activeMedicines) {
      if (!medicine.isActive) continue;
      final occurrences = medicine.scheduledOccurrencesInWindow(
        fromLocal,
        toLocal,
      );

      for (final localOcc in occurrences.take(
        AppConstants.maxScheduledPerMedicine,
      )) {
        final utcOcc = localOcc.toUtc();
        final doseId = IdGenerator.scheduledDoseId(medicine.id, utcOcc);
        final existing = _db.doseRecordsBox.get(doseId);

        if (existing != null) {
          if (existing.isDeleted) {
            // Restore if a medicine was resumed and future slot was previously soft-deleted
            final restored = existing.copyWith(
              medicineName: medicine.name,
              dosage: '${medicine.dosage} ${medicine.unit}'.trim(),
              status: DoseStatus.scheduled,
              clearDeletedAt: true,
              updatedAt: timestamp,
              syncStatus: existing.lastSyncedAt == null
                  ? SyncStatus.pendingCreate
                  : SyncStatus.pendingUpdate,
            );
            await _db.doseRecordsBox.put(doseId, restored);
            await _syncRepo.enqueue(
              entityType: SyncEntityType.doseRecord,
              entityId: doseId,
              operationType: existing.lastSyncedAt == null
                  ? SyncOperationType.create
                  : SyncOperationType.update,
              now: timestamp,
            );
            createdOrExisting.add(restored);
          } else {
            createdOrExisting.add(existing);
          }
          continue;
        }

        final record = DoseRecord(
          id: doseId,
          medicineId: medicine.id,
          medicineName: medicine.name,
          dosage: '${medicine.dosage} ${medicine.unit}'.trim(),
          scheduledTime: utcOcc,
          status: DoseStatus.scheduled,
          syncStatus: SyncStatus.pendingCreate,
          createdAt: timestamp,
          updatedAt: timestamp,
          schemaVersion: AppConstants.currentSchemaVersion,
        );

        await _db.doseRecordsBox.put(record.id, record);
        await _syncRepo.enqueue(
          entityType: SyncEntityType.doseRecord,
          entityId: record.id,
          operationType: SyncOperationType.create,
          now: timestamp,
        );
        createdOrExisting.add(record);
      }
    }

    return createdOrExisting;
  }

  /// Removes only strictly future un-acted scheduled doses when a medicine is
  /// paused, edited, or deleted. All historical doses remain preserved!
  Future<List<DoseRecord>> softDeleteFutureScheduledForMedicine(
    String medicineId, {
    DateTime? after,
    DateTime? now,
  }) async {
    final threshold = (after ?? DateTime.now()).toUtc();
    final timestamp = (now ?? DateTime.now()).toUtc();
    final affected = <DoseRecord>[];

    for (final dose in _db.doseRecordsBox.values.toList()) {
      if (dose.medicineId == medicineId &&
          !dose.isDeleted &&
          dose.status == DoseStatus.scheduled &&
          dose.scheduledTime.isAfter(threshold)) {
        final tombstone = dose.copyWith(
          deletedAt: timestamp,
          updatedAt: timestamp,
          syncStatus: SyncStatus.pendingDelete,
        );
        await _db.doseRecordsBox.put(dose.id, tombstone);
        await _syncRepo.enqueue(
          entityType: SyncEntityType.doseRecord,
          entityId: dose.id,
          operationType: SyncOperationType.delete,
          now: timestamp,
        );
        affected.add(tombstone);
      }
    }
    return affected;
  }

  /// Explicit user action only: mark a dose as taken, skipped, or missed.
  Future<DoseRecord?> updateDoseStatus({
    required String doseId,
    required DoseStatus status,
    DateTime? takenTime,
    String? notes,
    DateTime? now,
  }) async {
    final existing = _db.doseRecordsBox.get(doseId);
    if (existing == null || existing.isDeleted) return null;

    final timestamp = (now ?? DateTime.now()).toUtc();
    final nextStatus = existing.lastSyncedAt == null
        ? SyncStatus.pendingCreate
        : SyncStatus.pendingUpdate;
    final opType = existing.lastSyncedAt == null
        ? SyncOperationType.create
        : SyncOperationType.update;

    final updated = existing.copyWith(
      status: status,
      takenTime: status == DoseStatus.taken ? (takenTime ?? timestamp) : null,
      clearTakenTime: status != DoseStatus.taken,
      notes: notes ?? existing.notes,
      updatedAt: timestamp,
      syncStatus: nextStatus,
    );

    await _db.doseRecordsBox.put(doseId, updated);
    await _syncRepo.enqueue(
      entityType: SyncEntityType.doseRecord,
      entityId: doseId,
      operationType: opType,
      now: timestamp,
    );
    return updated;
  }

  /// Logs an explicit "As needed" (PRN) dose taken immediately.
  Future<DoseRecord> logAdHocDose({
    required Medicine medicine,
    DateTime? takenAt,
    String? notes,
  }) async {
    final timestamp = (takenAt ?? DateTime.now()).toUtc();
    final record = DoseRecord(
      id: IdGenerator.newId(),
      medicineId: medicine.id,
      medicineName: medicine.name,
      dosage: '${medicine.dosage} ${medicine.unit}'.trim(),
      scheduledTime: timestamp,
      takenTime: timestamp,
      status: DoseStatus.taken,
      notes: notes,
      syncStatus: SyncStatus.pendingCreate,
      createdAt: timestamp,
      updatedAt: timestamp,
      schemaVersion: AppConstants.currentSchemaVersion,
    );

    await _db.doseRecordsBox.put(record.id, record);
    await _syncRepo.enqueue(
      entityType: SyncEntityType.doseRecord,
      entityId: record.id,
      operationType: SyncOperationType.create,
      now: timestamp,
    );
    return record;
  }

  Future<void> markSynced(String id, DateTime syncedAt) async {
    final existing = _db.doseRecordsBox.get(id);
    if (existing == null) return;
    await _db.doseRecordsBox.put(
      id,
      existing.copyWith(
        syncStatus: SyncStatus.synced,
        lastSyncedAt: syncedAt.toUtc(),
      ),
    );
  }

  Future<void> markFailed(String id) async {
    final existing = _db.doseRecordsBox.get(id);
    if (existing == null) return;
    await _db.doseRecordsBox.put(
      id,
      existing.copyWith(syncStatus: SyncStatus.failed),
    );
  }

  /// Applies a remote dose record from Firestore without re-enqueuing sync.
  Future<void> applyRemoteDoseRecord(DoseRecord remote) async {
    await _db.doseRecordsBox.put(remote.id, remote);
  }
}
