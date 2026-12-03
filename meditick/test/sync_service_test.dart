import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/models/app_settings.dart';
import 'package:meditick/models/device_registration.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/sync_status.dart';
import 'package:meditick/models/user_profile.dart';
import 'package:meditick/repositories/dose_repository.dart';
import 'package:meditick/repositories/medicine_repository.dart';
import 'package:meditick/repositories/settings_repository.dart';
import 'package:meditick/repositories/sync_repository.dart';
import 'package:meditick/services/auth_service.dart';
import 'package:meditick/services/connectivity_service.dart';
import 'package:meditick/services/database_service.dart';
import 'package:meditick/services/firestore_service.dart';
import 'package:meditick/services/sync_service.dart';

class InMemoryRemoteDataSource implements RemoteDataSource {
  final Map<String, Map<String, Medicine>> medicinesByUser = {};
  final Map<String, Map<String, DoseRecord>> dosesByUser = {};
  final Map<String, Map<String, dynamic>> settingsByUser = {};
  final Map<String, Map<String, DeviceRegistration>> devicesByUser = {};
  final Map<String, UserProfile> profilesByUser = {};

  bool reachable = true;
  bool throwOnWrite = false;
  int upsertMedicineCalls = 0;
  int batchCommitCalls = 0;

  @override
  Future<bool> checkReachability(String userId) async => reachable;

  @override
  Future<void> upsertMedicine(String userId, Medicine medicine) async {
    if (throwOnWrite) throw Exception('Simulated Firestore write failure');
    upsertMedicineCalls++;
    medicinesByUser.putIfAbsent(userId, () => {})[medicine.id] = medicine;
  }

  @override
  Future<void> upsertDoseRecord(String userId, DoseRecord record) async {
    if (throwOnWrite) throw Exception('Simulated Firestore write failure');
    dosesByUser.putIfAbsent(userId, () => {})[record.id] = record;
  }

  @override
  Future<void> upsertSettings(String userId, AppSettings settings) async {
    if (throwOnWrite) throw Exception('Simulated Firestore write failure');
    settingsByUser[userId] = settings.toFirestoreMap();
  }

  @override
  Future<void> upsertDevice(String userId, DeviceRegistration device) async {
    devicesByUser.putIfAbsent(userId, () => {})[device.deviceId] = device;
  }

  @override
  Future<void> clearDeviceToken(String userId, String deviceId) async {
    devicesByUser[userId]?.remove(deviceId);
  }

  @override
  Future<void> commitBatch(String userId, List<BatchWriteItem> items) async {
    if (throwOnWrite) throw Exception('Simulated Firestore batch failure');
    batchCommitCalls++;
    for (final item in items) {
      if (item.medicine != null) {
        medicinesByUser.putIfAbsent(userId, () => {})[item.medicine!.id] =
            item.medicine!;
      } else if (item.doseRecord != null) {
        dosesByUser.putIfAbsent(userId, () => {})[item.doseRecord!.id] =
            item.doseRecord!;
      } else if (item.settings != null) {
        settingsByUser[userId] = item.settings!.toFirestoreMap();
      }
    }
  }

  @override
  Future<List<Medicine>> fetchMedicines(
    String userId, {
    DateTime? updatedAfter,
  }) async {
    final all = medicinesByUser[userId]?.values.toList() ?? const [];
    if (updatedAfter == null) return all;
    return all.where((m) => m.updatedAt.isAfter(updatedAfter)).toList();
  }

  @override
  Future<List<DoseRecord>> fetchDoseRecords(
    String userId, {
    DateTime? updatedAfter,
  }) async {
    final all = dosesByUser[userId]?.values.toList() ?? const [];
    if (updatedAfter == null) return all;
    return all.where((d) => d.updatedAt.isAfter(updatedAfter)).toList();
  }

  @override
  Future<Map<String, dynamic>?> fetchSettings(String userId) async {
    return settingsByUser[userId];
  }

  @override
  Future<void> upsertUserProfile(UserProfile profile) async {
    profilesByUser[profile.uid] = profile;
  }

  @override
  Future<UserProfile?> fetchUserProfile(String userId) async {
    return profilesByUser[userId];
  }

  @override
  Future<void> deleteUserCloudData(String userId) async {
    medicinesByUser.remove(userId);
    dosesByUser.remove(userId);
    settingsByUser.remove(userId);
    devicesByUser.remove(userId);
    profilesByUser.remove(userId);
  }
}

class FakeAuthService implements AuthService {
  FakeAuthService({this.uid = 'user_test_1'});

  String? uid;

  @override
  String? get currentUserId => uid;

  @override
  bool get isAuthenticated => uid != null;

  @override
  AuthUserInfo? get currentUser =>
      uid == null ? null : AuthUserInfo(uid: uid!, isAnonymous: true);

  @override
  Stream<AuthUserInfo?> authStateChanges() => Stream.value(currentUser);

  @override
  Stream<AuthUserInfo?> userChanges() => Stream.value(currentUser);

  @override
  Future<AuthUserInfo?> ensureSignedInAnonymously() async => currentUser;

  @override
  Future<AuthUserInfo> signInAsGuest() async => currentUser!;

  @override
  Future<AuthUserInfo> registerWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async => AuthUserInfo(
    uid: uid ?? 'new_uid',
    isAnonymous: false,
    email: email,
    displayName: fullName,
  );

  @override
  Future<AuthUserInfo> linkAnonymousWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async => AuthUserInfo(
    uid: uid ?? 'linked_uid',
    isAnonymous: false,
    email: email,
    displayName: fullName,
  );

  @override
  Future<AuthUserInfo?> linkOrCreateEmailAccount({
    required String email,
    required String password,
    String fullName = 'MediTick User',
  }) async => currentUser;

  @override
  Future<AuthUserInfo?> signInWithEmail({
    required String email,
    required String password,
  }) async => currentUser;

  @override
  Future<void> sendPasswordResetEmail(String email) async {}

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<AuthUserInfo?> reloadCurrentUser() async => currentUser;

  @override
  Future<AuthUserInfo?> updateProfile({
    String? fullName,
    String? photoUrl,
  }) async => currentUser;

  @override
  Future<void> reauthenticateWithPassword(String password) async {}

  @override
  Future<void> deleteCurrentAuthUser() async {
    uid = null;
  }

  @override
  Future<void> signOut() async {
    uid = null;
  }
}

class MutableConnectivityService implements ConnectivityService {
  MutableConnectivityService({this.status = ConnectionStatus.online});

  @override
  Connectivity get connectivity => throw UnimplementedError();

  ConnectionStatus status;
  final StreamController<ConnectionStatus> _controller =
      StreamController<ConnectionStatus>.broadcast();

  @override
  ConnectionStatus get lastStatus => status;

  @override
  Future<ConnectionStatus> checkStatus() async => status;

  @override
  Stream<ConnectionStatus> watchStatus() async* {
    yield status;
    yield* _controller.stream;
  }

  void setStatus(ConnectionStatus next) {
    status = next;
    _controller.add(next);
  }

  Future<void> dispose() => _controller.close();
}

void main() {
  late Directory tempDir;
  late DatabaseService db;
  late SyncRepository syncRepo;
  late MedicineRepository medRepo;
  late DoseRepository doseRepo;
  late SettingsRepository settingsRepo;
  late InMemoryRemoteDataSource remote;
  late FakeAuthService auth;
  late MutableConnectivityService connectivity;
  late SyncService syncService;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('meditick_sync_');
    db = DatabaseService();
    await db.init(testPath: tempDir.path);
    syncRepo = SyncRepository(db);
    medRepo = MedicineRepository(db, syncRepo);
    doseRepo = DoseRepository(db, syncRepo);
    settingsRepo = SettingsRepository(db, syncRepo);
    remote = InMemoryRemoteDataSource();
    auth = FakeAuthService();
    connectivity = MutableConnectivityService(status: ConnectionStatus.online);
    syncService = SyncService(
      medicineRepository: medRepo,
      doseRepository: doseRepo,
      settingsRepository: settingsRepo,
      syncRepository: syncRepo,
      remoteDataSource: remote,
      authService: auth,
      connectivityService: connectivity,
    );
  });

  tearDown(() async {
    await syncService.dispose();
    await connectivity.dispose();
    await db.close();
    await Hive.deleteFromDisk();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'Scenario 1 & 2 & 3: offline create, edit, and soft-delete sync cleanly when online',
    () async {
      connectivity.setStatus(ConnectionStatus.offline);

      final med = await medRepo.addMedicine(
        name: 'Lisinopril',
        dosage: '10',
        unit: 'mg',
        startDate: DateTime(2026, 12, 2),
      );
      expect(med.syncStatus, SyncStatus.pendingCreate);
      expect(syncRepo.pendingCount, 1);

      final offlineResult = await syncService.syncNow();
      expect(offlineResult.isSuccess, isFalse);
      expect(remote.medicinesByUser['user_test_1'], isNull);

      // Restore internet -> syncs creation to Firestore
      connectivity.setStatus(ConnectionStatus.online);
      final createResult = await syncService.syncNow();
      expect(createResult.isSuccess, isTrue);
      expect(createResult.pushedCount, 1);
      expect(syncRepo.pendingCount, 0);
      expect(medRepo.getById(med.id)!.syncStatus, SyncStatus.synced);
      expect(
        remote.medicinesByUser['user_test_1']?[med.id]?.name,
        'Lisinopril',
      );

      // Offline edit -> restore internet -> remote updated
      connectivity.setStatus(ConnectionStatus.offline);
      await medRepo.updateMedicine(
        medRepo.getById(med.id)!.copyWith(dosage: '20'),
      );
      expect(medRepo.getById(med.id)!.syncStatus, SyncStatus.pendingUpdate);

      connectivity.setStatus(ConnectionStatus.online);
      final editResult = await syncService.syncNow();
      expect(editResult.isSuccess, isTrue);
      expect(remote.medicinesByUser['user_test_1']?[med.id]?.dosage, '20');

      // Offline delete -> restore internet -> remote tombstone synced
      connectivity.setStatus(ConnectionStatus.offline);
      await medRepo.softDeleteMedicine(med.id);
      expect(medRepo.getById(med.id), isNull);
      expect(
        medRepo.getById(med.id, includeDeleted: true)!.syncStatus,
        SyncStatus.pendingDelete,
      );

      connectivity.setStatus(ConnectionStatus.online);
      final deleteResult = await syncService.syncNow();
      expect(deleteResult.isSuccess, isTrue);
      final remoteMed = remote.medicinesByUser['user_test_1']?[med.id];
      expect(remoteMed?.deletedAt, isNotNull);
    },
  );

  test(
    'Scenario 11: Firestore failure keeps app functional and schedules retry',
    () async {
      final med = await medRepo.addMedicine(
        name: 'Aspirin',
        dosage: '81',
        unit: 'mg',
        startDate: DateTime(2026, 12, 2),
      );
      remote.throwOnWrite = true;

      final result = await syncService.syncNow();
      expect(result.isSuccess, isFalse);
      expect(result.failedCount, 1);
      expect(medRepo.getById(med.id)!.syncStatus, SyncStatus.failed);
      expect(syncRepo.pendingCount, 1);
      expect(syncRepo.getAllOperations().first.retryCount, 1);

      // Recovery after retry backoff passes
      remote.throwOnWrite = false;
      final retryResult = await syncService.syncNow(
        forceRetryFailed: true,
        now: DateTime.now().toUtc().add(const Duration(seconds: 10)),
      );
      expect(retryResult.isSuccess, isTrue);
      expect(medRepo.getById(med.id)!.syncStatus, SyncStatus.synced);
      expect(syncRepo.pendingCount, 0);
    },
  );

  test(
    'Scenario 12: consecutive sync cycles create no duplicates or feedback loops',
    () async {
      await medRepo.addMedicine(
        name: 'Ibuprofen',
        dosage: '400',
        unit: 'mg',
        startDate: DateTime(2026, 12, 2),
      );

      final r1 = await syncService.syncNow();
      expect(r1.pushedCount, 1);
      expect(r1.pulledCount, 0);

      final callsAfterFirst = remote.upsertMedicineCalls;

      final r2 = await syncService.syncNow();
      expect(r2.pushedCount, 0);
      expect(r2.pulledCount, 0);
      expect(remote.upsertMedicineCalls, callsAfterFirst);
      expect(syncRepo.pendingCount, 0);
    },
  );

  test('resolves concurrent edits with explicit LWW using updatedAt', () async {
    final t0 = DateTime.utc(2026, 12, 2, 10, 0);
    final med = await medRepo.addMedicine(
      name: 'Amoxicillin',
      dosage: '250',
      unit: 'mg',
      startDate: DateTime(2026, 12, 2),
      now: t0,
    );
    await syncService.syncNow(now: t0);

    // Local offline edit at t0 + 5m
    await medRepo.updateMedicine(
      medRepo.getById(med.id)!.copyWith(dosage: '500'),
      now: t0.add(const Duration(minutes: 5)),
    );

    // Newer remote edit at t0 + 10m -> remote wins LWW!
    remote.medicinesByUser['user_test_1']![med.id] = med.copyWith(
      dosage: '875',
      updatedAt: t0.add(const Duration(minutes: 10)),
      syncStatus: SyncStatus.synced,
    );

    final res = await syncService.syncNow(
      now: t0.add(const Duration(minutes: 11)),
    );
    expect(res.isSuccess, isTrue);
    expect(medRepo.getById(med.id)!.dosage, '875');
    expect(medRepo.getById(med.id)!.syncStatus, SyncStatus.synced);
    expect(syncRepo.pendingCount, 0);
  });

  test(
    'Scenario 10: app restart with pending operations resumes synchronization',
    () async {
      connectivity.setStatus(ConnectionStatus.offline);
      final med = await medRepo.addMedicine(
        name: 'Omeprazole',
        dosage: '20',
        unit: 'mg',
        startDate: DateTime(2026, 12, 2),
      );
      expect(syncRepo.pendingCount, 1);

      // Simulate restart
      await syncService.dispose();
      await db.close();

      final restartedDb = DatabaseService();
      await restartedDb.init(testPath: tempDir.path);
      final restartedSyncRepo = SyncRepository(restartedDb);
      final restartedMedRepo = MedicineRepository(
        restartedDb,
        restartedSyncRepo,
      );
      final restartedDoseRepo = DoseRepository(restartedDb, restartedSyncRepo);
      final restartedSettingsRepo = SettingsRepository(
        restartedDb,
        restartedSyncRepo,
      );
      connectivity.setStatus(ConnectionStatus.online);

      final restartedSync = SyncService(
        medicineRepository: restartedMedRepo,
        doseRepository: restartedDoseRepo,
        settingsRepository: restartedSettingsRepo,
        syncRepository: restartedSyncRepo,
        remoteDataSource: remote,
        authService: auth,
        connectivityService: connectivity,
      );

      final result = await restartedSync.syncNow();
      expect(result.isSuccess, isTrue);
      expect(result.pushedCount, 1);
      expect(
        remote.medicinesByUser['user_test_1']?[med.id]?.name,
        'Omeprazole',
      );

      await restartedSync.dispose();
      await restartedDb.close();
      // Re-init primary db so tearDown succeeds cleanly.
      await db.init(testPath: tempDir.path);
    },
  );

  test('never uploads personal data when user is unauthenticated', () async {
    auth.uid = null;
    await medRepo.addMedicine(
      name: 'PrivateMed',
      dosage: '10',
      unit: 'mg',
      startDate: DateTime(2026, 12, 2),
    );

    final result = await syncService.syncNow();
    expect(result.isSuccess, isFalse);
    expect(remote.medicinesByUser, isEmpty);
    expect(syncRepo.pendingCount, 1);
  });

  test(
    'handles unreachable Firestore gracefully even when interface is online',
    () async {
      remote.reachable = false;
      await medRepo.addMedicine(
        name: 'Zinc',
        dosage: '50',
        unit: 'mg',
        startDate: DateTime(2026, 12, 2),
      );

      final result = await syncService.syncNow();
      expect(result.isSuccess, isFalse);
      expect(syncRepo.pendingCount, 1);
      expect(
        syncService.currentState.syncError,
        contains('Firestore unreachable'),
      );
    },
  );

  test('bounded retries cap at AppConstants.maxSyncRetries', () async {
    await medRepo.addMedicine(
      name: 'TestMed',
      dosage: '1',
      unit: 'tablet',
      startDate: DateTime(2026, 12, 2),
    );
    final key = syncRepo.getAllOperations().first.id;
    var time = DateTime.utc(2026, 12, 2, 10, 0);
    for (var i = 0; i < AppConstants.maxSyncRetries; i++) {
      await syncRepo.markAttemptFailed(key, 'err', now: time);
      time = time.add(const Duration(hours: 1));
    }

    expect(syncRepo.failedPermanentCount, 1);
    expect(syncRepo.getReadyOperations(now: time), isEmpty);
  });
}
