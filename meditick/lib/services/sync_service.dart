import 'dart:async';

import 'package:meditick/core/constants/hive_boxes.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/model_helpers.dart';
import 'package:meditick/models/sync_operation.dart';
import 'package:meditick/models/sync_status.dart';
import 'package:meditick/repositories/dose_repository.dart';
import 'package:meditick/repositories/medicine_repository.dart';
import 'package:meditick/repositories/settings_repository.dart';
import 'package:meditick/repositories/sync_repository.dart';
import 'package:meditick/services/auth_service.dart';
import 'package:meditick/services/connectivity_service.dart';
import 'package:meditick/services/firestore_service.dart';

class SyncState {
  const SyncState({
    this.isSyncing = false,
    this.pendingSyncCount = 0,
    this.lastSyncTime,
    this.syncError,
    this.connectionStatus = ConnectionStatus.unknown,
  });

  final bool isSyncing;
  final int pendingSyncCount;
  final DateTime? lastSyncTime;
  final String? syncError;
  final ConnectionStatus connectionStatus;

  SyncState copyWith({
    bool? isSyncing,
    int? pendingSyncCount,
    DateTime? lastSyncTime,
    bool clearLastSyncTime = false,
    String? syncError,
    bool clearSyncError = false,
    ConnectionStatus? connectionStatus,
  }) {
    return SyncState(
      isSyncing: isSyncing ?? this.isSyncing,
      pendingSyncCount: pendingSyncCount ?? this.pendingSyncCount,
      lastSyncTime: clearLastSyncTime
          ? null
          : (lastSyncTime ?? this.lastSyncTime),
      syncError: clearSyncError ? null : (syncError ?? this.syncError),
      connectionStatus: connectionStatus ?? this.connectionStatus,
    );
  }
}

class SyncResult {
  const SyncResult({
    required this.pushedCount,
    required this.pulledCount,
    required this.failedCount,
    this.error,
  });

  final int pushedCount;
  final int pulledCount;
  final int failedCount;
  final String? error;

  bool get isSuccess => failedCount == 0 && error == null;
}

class SyncService {
  SyncService({
    required MedicineRepository medicineRepository,
    required DoseRepository doseRepository,
    required SettingsRepository settingsRepository,
    required SyncRepository syncRepository,
    required RemoteDataSource remoteDataSource,
    required AuthService authService,
    required ConnectivityService connectivityService,
    this.onRemoteDataApplied,
  }) : _medicineRepo = medicineRepository,
       _doseRepo = doseRepository,
       _settingsRepo = settingsRepository,
       _syncRepo = syncRepository,
       _remote = remoteDataSource,
       _auth = authService,
       _connectivity = connectivityService {
    _state = SyncState(
      pendingSyncCount: _syncRepo.pendingCount,
      lastSyncTime: _settingsRepo.getSettings().lastSyncTime,
      connectionStatus: _connectivity.lastStatus,
    );
  }

  final MedicineRepository _medicineRepo;
  final DoseRepository _doseRepo;
  final SettingsRepository _settingsRepo;
  final SyncRepository _syncRepo;
  final RemoteDataSource _remote;
  final AuthService _auth;
  final ConnectivityService _connectivity;
  final Future<void> Function()? onRemoteDataApplied;

  final StreamController<SyncState> _stateController =
      StreamController<SyncState>.broadcast();

  late SyncState _state;
  SyncState get currentState => _state;
  Stream<SyncState> get stateStream {
    return Stream<SyncState>.multi((controller) {
      controller.add(_state);
      final sub = _stateController.stream.listen(
        (event) {
          if (!controller.isClosed) controller.add(event);
        },
        onError: controller.addError,
        onDone: controller.close,
      );
      controller.onCancel = sub.cancel;
    });
  }

  Future<SyncResult>? _activeSyncFuture;
  StreamSubscription<ConnectionStatus>? _connectivitySub;
  StreamSubscription<int>? _queueSub;
  bool _autoSyncStarted = false;
  bool _disposed = false;

  void _emit(SyncState next) {
    _state = next;
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  void startAutoSync() {
    if (_autoSyncStarted) return;
    _autoSyncStarted = true;

    _queueSub = _syncRepo.watchPendingCount().listen((count) {
      _emit(_state.copyWith(pendingSyncCount: count));
    });

    _connectivitySub = _connectivity.watchStatus().listen((status) {
      final previous = _state.connectionStatus;
      _emit(_state.copyWith(connectionStatus: status));
      if (status == ConnectionStatus.online &&
          (previous != ConnectionStatus.online || _syncRepo.pendingCount > 0)) {
        unawaited(syncNow());
      }
    });
  }

  /// Runs a single-flight synchronization cycle. Concurrent calls join the
  /// active sync future instead of running overlapping jobs.
  Future<SyncResult> syncNow({bool forceRetryFailed = false, DateTime? now}) {
    final active = _activeSyncFuture;
    if (active != null) return active;

    final future = _runSyncCycle(forceRetryFailed: forceRetryFailed, now: now)
        .whenComplete(() {
          _activeSyncFuture = null;
        });
    _activeSyncFuture = future;
    return future;
  }

  Future<SyncResult> _runSyncCycle({
    required bool forceRetryFailed,
    DateTime? now,
  }) async {
    if (_disposed) {
      return const SyncResult(pushedCount: 0, pulledCount: 0, failedCount: 0);
    }
    final timestamp = (now ?? DateTime.now()).toUtc();
    final settings = _settingsRepo.getSettings();

    if (!settings.cloudSyncEnabled) {
      _emit(
        _state.copyWith(
          isSyncing: false,
          pendingSyncCount: _syncRepo.pendingCount,
          clearSyncError: true,
        ),
      );
      return const SyncResult(pushedCount: 0, pulledCount: 0, failedCount: 0);
    }

    final connStatus = await _connectivity.checkStatus();
    if (connStatus == ConnectionStatus.offline) {
      _emit(
        _state.copyWith(
          isSyncing: false,
          connectionStatus: ConnectionStatus.offline,
          pendingSyncCount: _syncRepo.pendingCount,
          syncError: 'Offline: changes saved locally and queued for sync.',
        ),
      );
      return const SyncResult(
        pushedCount: 0,
        pulledCount: 0,
        failedCount: 0,
        error: 'Device is offline',
      );
    }

    _emit(
      _state.copyWith(
        isSyncing: true,
        connectionStatus: connStatus,
        clearSyncError: true,
      ),
    );

    try {
      var userId = _auth.currentUserId;
      if (userId == null) {
        final signedIn = await _auth.ensureSignedInAnonymously();
        userId = signedIn?.uid;
      }

      if (userId == null) {
        const msg = 'Cloud sync paused until user authentication succeeds.';
        _emit(
          _state.copyWith(
            isSyncing: false,
            pendingSyncCount: _syncRepo.pendingCount,
            syncError: msg,
          ),
        );
        return const SyncResult(
          pushedCount: 0,
          pulledCount: 0,
          failedCount: 0,
          error: msg,
        );
      }

      // Verify remote reachability if there is no local error yet; catches
      // captive portals / unreachable Firestore even when Wi-Fi is connected.
      final reachable = await _remote.checkReachability(userId);
      if (!reachable) {
        const msg = 'Firestore unreachable; pending changes preserved offline.';
        _emit(
          _state.copyWith(
            isSyncing: false,
            pendingSyncCount: _syncRepo.pendingCount,
            syncError: msg,
          ),
        );
        return const SyncResult(
          pushedCount: 0,
          pulledCount: 0,
          failedCount: 0,
          error: msg,
        );
      }

      if (forceRetryFailed) {
        await _syncRepo.resetFailedRetries(now: timestamp);
      }

      // 1. Pull remote updates FIRST so newer remote writes win LWW before
      //    any older local pending edits can overwrite Firestore.
      var pulledCount = 0;
      String? pullError;
      try {
        pulledCount = await _pullRemoteUpdates(
          userId,
          lastSyncTime: settings.lastSyncTime,
          now: timestamp,
        );
      } catch (e) {
        pullError = e.toString();
      }

      // 2. Push remaining local pending operations (including local LWW winners).
      final pushOutcome = await _pushPendingOperations(userId, timestamp);

      final completedAt = timestamp;
      final combinedError =
          pullError ??
          (pushOutcome.failedCount > 0 ? pushOutcome.lastError : null);

      DateTime? updatedLastSync = _state.lastSyncTime;
      if (combinedError == null) {
        await _settingsRepo.recordSyncTimestamp(completedAt);
        updatedLastSync = completedAt;
      }

      _emit(
        _state.copyWith(
          isSyncing: false,
          pendingSyncCount: _syncRepo.pendingCount,
          lastSyncTime: updatedLastSync,
          syncError: combinedError,
          clearSyncError: combinedError == null,
        ),
      );

      if (pulledCount > 0 && onRemoteDataApplied != null) {
        await onRemoteDataApplied!();
      }

      return SyncResult(
        pushedCount: pushOutcome.pushedCount,
        pulledCount: pulledCount,
        failedCount: pushOutcome.failedCount,
        error: combinedError,
      );
    } catch (e) {
      final err = e.toString();
      _emit(
        _state.copyWith(
          isSyncing: false,
          pendingSyncCount: _syncRepo.pendingCount,
          syncError: err,
        ),
      );
      return SyncResult(
        pushedCount: 0,
        pulledCount: 0,
        failedCount: 1,
        error: err,
      );
    }
  }

  Future<({int pushedCount, int failedCount, String? lastError})>
  _pushPendingOperations(String userId, DateTime now) async {
    final readyOps = _syncRepo.getReadyOperations(now: now);
    if (readyOps.isEmpty) {
      return (pushedCount: 0, failedCount: 0, lastError: null);
    }

    // Attempt efficient batch write when multiple operations are ready.
    final batchableOps = <SyncOperation>[];
    final batchItems = <BatchWriteItem>[];

    for (final op in readyOps) {
      final item = _buildBatchItem(op);
      if (item == null) {
        // Stale operation referencing missing local record: clean up idempotently.
        await _syncRepo.remove(op.id);
        continue;
      }
      batchableOps.add(op);
      batchItems.add(item);
    }

    if (batchableOps.isEmpty) {
      return (pushedCount: 0, failedCount: 0, lastError: null);
    }

    if (batchableOps.length > 1) {
      try {
        await _remote.commitBatch(userId, batchItems);
        for (final op in batchableOps) {
          await _markEntitySynced(op, now);
          await _syncRepo.remove(op.id);
        }
        return (
          pushedCount: batchableOps.length,
          failedCount: 0,
          lastError: null,
        );
      } catch (_) {
        // Fall through to individual writes so healthy items can still succeed
        // and failing items receive accurate per-operation backoff tracking.
      }
    }

    var pushed = 0;
    var failed = 0;
    String? lastError;

    for (final op in batchableOps) {
      try {
        await _pushSingleOperation(userId, op);
        await _markEntitySynced(op, now);
        await _syncRepo.remove(op.id);
        pushed++;
      } catch (e) {
        failed++;
        lastError = e.toString();
        await _syncRepo.markAttemptFailed(op.id, lastError, now: now);
        await _markEntityFailed(op);
      }
    }

    return (pushedCount: pushed, failedCount: failed, lastError: lastError);
  }

  BatchWriteItem? _buildBatchItem(SyncOperation op) {
    switch (op.entityType) {
      case SyncEntityType.medicine:
        final med = _medicineRepo.getById(op.entityId, includeDeleted: true);
        return med != null ? BatchWriteItem.medicine(med) : null;
      case SyncEntityType.doseRecord:
        final dose = _doseRepo.getById(op.entityId, includeDeleted: true);
        return dose != null ? BatchWriteItem.doseRecord(dose) : null;
      case SyncEntityType.settings:
        if (op.entityId != HiveBoxes.settingsKey) return null;
        return BatchWriteItem.settings(_settingsRepo.getSettings());
      case SyncEntityType.device:
        return null;
    }
  }

  Future<void> _pushSingleOperation(String userId, SyncOperation op) async {
    switch (op.entityType) {
      case SyncEntityType.medicine:
        final med = _medicineRepo.getById(op.entityId, includeDeleted: true);
        if (med != null) {
          await _remote.upsertMedicine(userId, med);
        }
      case SyncEntityType.doseRecord:
        final dose = _doseRepo.getById(op.entityId, includeDeleted: true);
        if (dose != null) {
          await _remote.upsertDoseRecord(userId, dose);
        }
      case SyncEntityType.settings:
        await _remote.upsertSettings(userId, _settingsRepo.getSettings());
      case SyncEntityType.device:
        break;
    }
  }

  Future<void> _markEntitySynced(SyncOperation op, DateTime syncedAt) async {
    switch (op.entityType) {
      case SyncEntityType.medicine:
        await _medicineRepo.markSynced(op.entityId, syncedAt);
      case SyncEntityType.doseRecord:
        await _doseRepo.markSynced(op.entityId, syncedAt);
      case SyncEntityType.settings:
        await _settingsRepo.markSynced(syncedAt);
      case SyncEntityType.device:
        break;
    }
  }

  Future<void> _markEntityFailed(SyncOperation op) async {
    switch (op.entityType) {
      case SyncEntityType.medicine:
        await _medicineRepo.markFailed(op.entityId);
      case SyncEntityType.doseRecord:
        await _doseRepo.markFailed(op.entityId);
      case SyncEntityType.settings:
        await _settingsRepo.markFailed();
      case SyncEntityType.device:
        break;
    }
  }

  Future<int> _pullRemoteUpdates(
    String userId, {
    required DateTime? lastSyncTime,
    required DateTime now,
  }) async {
    // 5-second clock-skew overlap buffer for incremental pulls.
    final deltaSince = lastSyncTime?.subtract(const Duration(seconds: 5));

    final remoteMedicines = await _remote.fetchMedicines(
      userId,
      updatedAfter: deltaSince,
    );
    final remoteDoses = await _remote.fetchDoseRecords(
      userId,
      updatedAfter: deltaSince,
    );
    final remoteSettings = await _remote.fetchSettings(userId);

    var appliedCount = 0;

    for (final remote in remoteMedicines) {
      final local = _medicineRepo.getById(remote.id, includeDeleted: true);
      final resolution = resolveMedicineConflict(local: local, remote: remote);
      if (resolution.shouldApplyRemote) {
        await _medicineRepo.applyRemoteMedicine(
          remote.copyWith(syncStatus: SyncStatus.synced, lastSyncedAt: now),
        );
        await _syncRepo.remove(
          SyncOperation.queueKey(SyncEntityType.medicine, remote.id),
        );
        appliedCount++;
      }
    }

    for (final remote in remoteDoses) {
      final local = _doseRepo.getById(remote.id, includeDeleted: true);
      final resolution = resolveDoseConflict(local: local, remote: remote);
      if (resolution.shouldApplyRemote) {
        await _doseRepo.applyRemoteDoseRecord(
          remote.copyWith(syncStatus: SyncStatus.synced, lastSyncedAt: now),
        );
        await _syncRepo.remove(
          SyncOperation.queueKey(SyncEntityType.doseRecord, remote.id),
        );
        appliedCount++;
      }
    }

    if (remoteSettings != null) {
      final localSettings = _settingsRepo.getSettings();
      final remoteUpdatedAt = dateTimeFromDynamic(remoteSettings['updatedAt']);
      final shouldApply =
          remoteUpdatedAt != null &&
          remoteUpdatedAt.isAfter(localSettings.updatedAt);
      if (shouldApply) {
        await _settingsRepo.applyRemoteSettings(remoteSettings, syncedAt: now);
        await _syncRepo.remove(
          SyncOperation.queueKey(
            SyncEntityType.settings,
            HiveBoxes.settingsKey,
          ),
        );
        appliedCount++;
      }
    }

    return appliedCount;
  }

  /// Explicit Last-Write-Wins (LWW) conflict resolution based on UTC `updatedAt`.
  static ({bool shouldApplyRemote}) resolveMedicineConflict({
    required Medicine? local,
    required Medicine remote,
  }) {
    if (local == null) return (shouldApplyRemote: true);

    if (local.syncStatus.isPending) {
      return (shouldApplyRemote: remote.updatedAt.isAfter(local.updatedAt));
    }

    final changed =
        remote.updatedAt.isAfter(local.updatedAt) ||
        remote.deletedAt != local.deletedAt;
    return (shouldApplyRemote: changed);
  }

  /// Explicit Last-Write-Wins (LWW) conflict resolution for DoseRecord.
  static ({bool shouldApplyRemote}) resolveDoseConflict({
    required DoseRecord? local,
    required DoseRecord remote,
  }) {
    if (local == null) return (shouldApplyRemote: true);

    if (local.syncStatus.isPending) {
      return (shouldApplyRemote: remote.updatedAt.isAfter(local.updatedAt));
    }

    final changed =
        remote.updatedAt.isAfter(local.updatedAt) ||
        remote.status != local.status ||
        remote.deletedAt != local.deletedAt;
    return (shouldApplyRemote: changed);
  }

  Future<void> dispose() async {
    _disposed = true;
    await _connectivitySub?.cancel();
    await _queueSub?.cancel();
    await _stateController.close();
  }
}
