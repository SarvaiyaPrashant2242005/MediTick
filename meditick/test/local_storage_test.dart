import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/models/medicine_frequency.dart';
import 'package:meditick/models/sync_operation.dart';
import 'package:meditick/models/sync_status.dart';
import 'package:meditick/repositories/dose_repository.dart';
import 'package:meditick/repositories/medicine_repository.dart';
import 'package:meditick/repositories/settings_repository.dart';
import 'package:meditick/repositories/sync_repository.dart';
import 'package:meditick/services/database_service.dart';

void main() {
  late Directory tempDir;
  late DatabaseService db;
  late SyncRepository syncRepo;
  late MedicineRepository medRepo;
  late DoseRepository doseRepo;
  late SettingsRepository settingsRepo;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('meditick_local_');
    db = DatabaseService();
    await db.init(testPath: tempDir.path);
    syncRepo = SyncRepository(db);
    medRepo = MedicineRepository(db, syncRepo);
    doseRepo = DoseRepository(db, syncRepo);
    settingsRepo = SettingsRepository(db, syncRepo);
  });

  tearDown(() async {
    await db.close();
    await Hive.deleteFromDisk();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'persists medicines and pending sync metadata across app restarts',
    () async {
      final createdAt = DateTime.utc(2026, 12, 2, 8, 0);
      final med = await medRepo.addMedicine(
        name: 'Metformin',
        dosage: '500',
        unit: 'mg',
        frequency: MedicineFrequency.daily,
        scheduleTimes: const ['08:00', '20:00'],
        startDate: DateTime(2026, 12, 2),
        now: createdAt,
      );

      expect(med.syncStatus, SyncStatus.pendingCreate);
      expect(med.createdAt, createdAt);
      expect(med.updatedAt, createdAt);
      expect(med.schemaVersion, AppConstants.currentSchemaVersion);
      expect(syncRepo.pendingCount, 1);

      // Simulate full app restart by closing and reopening Hive at same path.
      await db.close();
      final reopenedDb = DatabaseService();
      await reopenedDb.init(testPath: tempDir.path);
      final reopenedSync = SyncRepository(reopenedDb);
      final reopenedMeds = MedicineRepository(reopenedDb, reopenedSync);

      final loaded = reopenedMeds.getById(med.id);
      expect(loaded, isNotNull);
      expect(loaded!.name, 'Metformin');
      expect(loaded.scheduleTimes, const ['08:00', '20:00']);
      expect(loaded.syncStatus, SyncStatus.pendingCreate);
      expect(reopenedSync.pendingCount, 1);

      await reopenedDb.close();
    },
  );

  test(
    'persists doses and retains historical records after soft-deleting medicine',
    () async {
      final now = DateTime.now();
      final med = await medRepo.addMedicine(
        name: 'Atorvastatin',
        dosage: '20',
        unit: 'mg',
        frequency: MedicineFrequency.daily,
        scheduleTimes: const ['09:00', '21:00'],
        startDate: now.subtract(const Duration(days: 2)),
      );

      final pastSlot = DateTime(
        now.year,
        now.month,
        now.day,
        9,
      ).subtract(const Duration(days: 1));
      final futureSlot = DateTime(
        now.year,
        now.month,
        now.day,
        21,
      ).add(const Duration(days: 2));

      final doses = await doseRepo.reconcileScheduleWindow(
        activeMedicines: [med],
        fromLocal: pastSlot,
        toLocal: futureSlot,
      );
      expect(doses, isNotEmpty);

      final pastDose = doses.firstWhere(
        (d) => d.scheduledTime.isBefore(now.toUtc()),
      );
      await doseRepo.updateDoseStatus(
        doseId: pastDose.id,
        status: DoseStatus.taken,
      );

      // Soft-delete medicine + strictly future scheduled doses.
      final tombstone = await medRepo.softDeleteMedicine(med.id);
      await doseRepo.softDeleteFutureScheduledForMedicine(med.id);

      expect(tombstone, isNotNull);
      expect(tombstone!.deletedAt, isNotNull);
      expect(tombstone.syncStatus, SyncStatus.pendingDelete);
      expect(medRepo.getById(med.id), isNull);
      expect(medRepo.getById(med.id, includeDeleted: true), isNotNull);

      // Historical taken dose must remain accessible with snapshot fields!
      final preservedHistory = doseRepo.getById(pastDose.id);
      expect(preservedHistory, isNotNull);
      expect(preservedHistory!.medicineName, 'Atorvastatin');
      expect(preservedHistory.dosage, '20 mg');
      expect(preservedHistory.status, DoseStatus.taken);

      // Future scheduled doses are tombstoned so reminders won't fire.
      expect(doseRepo.getUpcomingScheduledDoses(), isEmpty);
    },
  );

  test(
    'coalesces queue operations and computes exponential backoff retries',
    () async {
      final t0 = DateTime.utc(2026, 12, 2, 10, 0);
      final med = await medRepo.addMedicine(
        name: 'Vitamin D3',
        dosage: '1000',
        unit: 'IU',
        startDate: DateTime(2026, 12, 2),
        now: t0,
      );

      // Updating an un-synced pendingCreate record keeps operationType=create.
      await medRepo.updateMedicine(
        med.copyWith(dosage: '2000'),
        now: t0.add(const Duration(minutes: 1)),
      );
      final ops = syncRepo.getAllOperations();
      expect(ops.length, 1);
      expect(ops.first.operationType, SyncOperationType.create);

      // Simulate bounded failures with exponential backoff.
      final failed1 = await syncRepo.markAttemptFailed(
        ops.first.id,
        'timeout',
        now: t0,
      );
      expect(failed1!.retryCount, 1);
      expect(
        failed1.nextRetryAt,
        t0.add(const Duration(seconds: 5)),
      );

      final failed2 = await syncRepo.markAttemptFailed(
        ops.first.id,
        'timeout',
        now: t0.add(const Duration(seconds: 5)),
      );
      expect(failed2!.retryCount, 2);
      expect(
        failed2.nextRetryAt,
        t0.add(const Duration(seconds: 15)),
      );

      // Not ready before nextRetryAt.
      expect(
        syncRepo.getReadyOperations(now: t0.add(const Duration(seconds: 10))),
        isEmpty,
      );
      // Ready at or after nextRetryAt.
      expect(
        syncRepo.getReadyOperations(now: t0.add(const Duration(seconds: 15))),
        hasLength(1),
      );
    },
  );

  test('settings repository preserves deviceId and preferences', () async {
    final initial = settingsRepo.getSettings();
    expect(initial.deviceId, isNotEmpty);
    expect(initial.localRemindersEnabled, isTrue);
    expect(initial.fcmEnabled, isTrue);

    final updated = await settingsRepo.updatePreferences(fcmEnabled: false);
    expect(updated.fcmEnabled, isFalse);
    expect(updated.localRemindersEnabled, isTrue);
    expect(updated.syncStatus, SyncStatus.pendingCreate);
  });
}
