import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/core/utils/id_generator.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/medicine_frequency.dart';
import 'package:meditick/models/sync_operation.dart';
import 'package:meditick/models/sync_status.dart';
import 'package:meditick/repositories/sync_repository.dart';
import 'package:meditick/services/database_service.dart';

class MedicineRepository {
  MedicineRepository(this._db, this._syncRepo);

  final DatabaseService _db;
  final SyncRepository _syncRepo;

  List<Medicine> getAllMedicines({bool includeDeleted = false}) {
    final list =
        _db.medicinesBox.values.where((m) {
          return includeDeleted || !m.isDeleted;
        }).toList()..sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
    return list;
  }

  List<Medicine> getActiveMedicines() {
    return getAllMedicines().where((m) => m.isActive).toList();
  }

  Medicine? getById(String id, {bool includeDeleted = false}) {
    final medicine = _db.medicinesBox.get(id);
    if (medicine == null) return null;
    if (!includeDeleted && medicine.isDeleted) return null;
    return medicine;
  }

  Stream<List<Medicine>> watchMedicines({bool includeDeleted = false}) {
    return Stream<List<Medicine>>.multi((controller) {
      controller.add(getAllMedicines(includeDeleted: includeDeleted));
      final sub = _db.medicinesBox.watch().listen(
        (_) {
          if (!controller.isClosed) {
            controller.add(getAllMedicines(includeDeleted: includeDeleted));
          }
        },
        onError: controller.addError,
        onDone: controller.close,
      );
      controller.onCancel = sub.cancel;
    });
  }

  Future<Medicine> addMedicine({
    String? id,
    required String name,
    required String dosage,
    String unit = 'tablet',
    String? instructions,
    MedicineFrequency frequency = MedicineFrequency.daily,
    List<String> scheduleTimes = const ['08:00'],
    List<int> weekdays = const [1, 2, 3, 4, 5, 6, 7],
    int intervalDays = 1,
    required DateTime startDate,
    DateTime? endDate,
    int colorValue = 0xFF0D9488,
    String? photoBase64,
    DateTime? now,
  }) async {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final medicineId = id ?? IdGenerator.newId();
    final sortedTimes = List<String>.from(scheduleTimes)..sort();

    final medicine = Medicine(
      id: medicineId,
      name: name.trim(),
      dosage: dosage.trim(),
      unit: unit.trim(),
      instructions: instructions?.trim().isEmpty == true
          ? null
          : instructions?.trim(),
      frequency: frequency,
      scheduleTimes: sortedTimes,
      weekdays: List<int>.from(weekdays)..sort(),
      intervalDays: intervalDays < 1 ? 1 : intervalDays,
      startDate: DateTime(startDate.year, startDate.month, startDate.day),
      endDate: endDate != null
          ? DateTime(endDate.year, endDate.month, endDate.day)
          : null,
      isPaused: false,
      colorValue: colorValue,
      photoBase64: photoBase64,
      syncStatus: SyncStatus.pendingCreate,
      createdAt: timestamp,
      updatedAt: timestamp,
      schemaVersion: AppConstants.currentSchemaVersion,
    );

    await _db.medicinesBox.put(medicine.id, medicine);
    await _syncRepo.enqueue(
      entityType: SyncEntityType.medicine,
      entityId: medicine.id,
      operationType: SyncOperationType.create,
      now: timestamp,
    );
    return medicine;
  }

  Future<Medicine> updateMedicine(
    Medicine updatedInput, {
    DateTime? now,
  }) async {
    final existing = _db.medicinesBox.get(updatedInput.id);
    final timestamp = (now ?? DateTime.now()).toUtc();
    final sortedTimes = List<String>.from(updatedInput.scheduleTimes)..sort();
    final sortedWeekdays = List<int>.from(updatedInput.weekdays)..sort();

    final nextStatus = existing?.lastSyncedAt == null
        ? SyncStatus.pendingCreate
        : SyncStatus.pendingUpdate;
    final opType = existing?.lastSyncedAt == null
        ? SyncOperationType.create
        : SyncOperationType.update;

    final updated = updatedInput.copyWith(
      name: updatedInput.name.trim(),
      dosage: updatedInput.dosage.trim(),
      unit: updatedInput.unit.trim(),
      scheduleTimes: sortedTimes,
      weekdays: sortedWeekdays,
      intervalDays: updatedInput.intervalDays < 1
          ? 1
          : updatedInput.intervalDays,
      syncStatus: nextStatus,
      updatedAt: timestamp,
    );

    await _db.medicinesBox.put(updated.id, updated);
    await _syncRepo.enqueue(
      entityType: SyncEntityType.medicine,
      entityId: updated.id,
      operationType: opType,
      now: timestamp,
    );
    return updated;
  }

  Future<Medicine?> setPaused(String id, bool isPaused, {DateTime? now}) async {
    final existing = getById(id);
    if (existing == null) return null;
    return updateMedicine(existing.copyWith(isPaused: isPaused), now: now);
  }

  /// Soft-deletes a medicine with a tombstone timestamp so remote sync
  /// propagates the deletion and historical dose records remain intact.
  Future<Medicine?> softDeleteMedicine(String id, {DateTime? now}) async {
    final existing = _db.medicinesBox.get(id);
    if (existing == null) return null;

    final timestamp = (now ?? DateTime.now()).toUtc();
    final tombstone = existing.copyWith(
      isPaused: true,
      deletedAt: timestamp,
      updatedAt: timestamp,
      syncStatus: SyncStatus.pendingDelete,
    );

    await _db.medicinesBox.put(id, tombstone);
    await _syncRepo.enqueue(
      entityType: SyncEntityType.medicine,
      entityId: id,
      operationType: SyncOperationType.delete,
      now: timestamp,
    );
    return tombstone;
  }

  Future<void> markSynced(String id, DateTime syncedAt) async {
    final existing = _db.medicinesBox.get(id);
    if (existing == null) return;
    await _db.medicinesBox.put(
      id,
      existing.copyWith(
        syncStatus: SyncStatus.synced,
        lastSyncedAt: syncedAt.toUtc(),
      ),
    );
  }

  Future<void> markFailed(String id) async {
    final existing = _db.medicinesBox.get(id);
    if (existing == null) return;
    await _db.medicinesBox.put(
      id,
      existing.copyWith(syncStatus: SyncStatus.failed),
    );
  }

  /// Applies a remote medicine document from Firestore without enqueuing sync.
  Future<void> applyRemoteMedicine(Medicine remote) async {
    await _db.medicinesBox.put(remote.id, remote);
  }
}
