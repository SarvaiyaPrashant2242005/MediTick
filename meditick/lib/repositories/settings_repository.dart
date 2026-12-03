import 'package:meditick/core/constants/hive_boxes.dart';
import 'package:meditick/core/utils/id_generator.dart';
import 'package:meditick/models/app_settings.dart';
import 'package:meditick/models/sync_operation.dart';
import 'package:meditick/models/sync_status.dart';
import 'package:meditick/repositories/sync_repository.dart';
import 'package:meditick/services/database_service.dart';

class SettingsRepository {
  SettingsRepository(this._db, this._syncRepo);

  final DatabaseService _db;
  final SyncRepository _syncRepo;

  AppSettings getSettings() {
    final existing = _db.settingsBox.get(HiveBoxes.settingsKey);
    if (existing != null) return existing;

    final initial = AppSettings.initial(deviceId: IdGenerator.newId());
    _db.settingsBox.put(HiveBoxes.settingsKey, initial);
    return initial;
  }

  Stream<AppSettings> watchSettings() {
    return Stream<AppSettings>.multi((controller) {
      controller.add(getSettings());
      final sub = _db.settingsBox
          .watch(key: HiveBoxes.settingsKey)
          .listen(
            (_) {
              if (!controller.isClosed) controller.add(getSettings());
            },
            onError: controller.addError,
            onDone: controller.close,
          );
      controller.onCancel = sub.cancel;
    });
  }

  Future<AppSettings> updatePreferences({
    bool? localRemindersEnabled,
    bool? fcmEnabled,
    bool? soundEnabled,
    bool? vibrationEnabled,
    bool? cloudSyncEnabled,
    DateTime? now,
  }) async {
    final current = getSettings();
    final timestamp = (now ?? DateTime.now()).toUtc();
    final updated = current.copyWith(
      localRemindersEnabled: localRemindersEnabled,
      fcmEnabled: fcmEnabled,
      soundEnabled: soundEnabled,
      vibrationEnabled: vibrationEnabled,
      cloudSyncEnabled: cloudSyncEnabled,
      updatedAt: timestamp,
      syncStatus: current.lastSyncedAt == null
          ? SyncStatus.pendingCreate
          : SyncStatus.pendingUpdate,
    );

    await _db.settingsBox.put(HiveBoxes.settingsKey, updated);
    await _syncRepo.enqueue(
      entityType: SyncEntityType.settings,
      entityId: HiveBoxes.settingsKey,
      operationType: current.lastSyncedAt == null
          ? SyncOperationType.create
          : SyncOperationType.update,
      now: timestamp,
    );
    return updated;
  }

  Future<AppSettings> updateLocalFcmToken(String? token) async {
    final current = getSettings();
    final updated = current.copyWith(
      fcmToken: token,
      clearFcmToken: token == null,
    );
    await _db.settingsBox.put(HiveBoxes.settingsKey, updated);
    return updated;
  }

  Future<AppSettings> recordSyncTimestamp(DateTime syncTime) async {
    final current = getSettings();
    final utc = syncTime.toUtc();
    final updated = current.copyWith(lastSyncTime: utc);
    await _db.settingsBox.put(HiveBoxes.settingsKey, updated);
    return updated;
  }

  Future<void> markSynced(DateTime syncedAt) async {
    final current = getSettings();
    final utc = syncedAt.toUtc();
    await _db.settingsBox.put(
      HiveBoxes.settingsKey,
      current.copyWith(
        syncStatus: SyncStatus.synced,
        lastSyncedAt: utc,
        lastSyncTime: utc,
      ),
    );
  }

  Future<void> markFailed() async {
    final current = getSettings();
    await _db.settingsBox.put(
      HiveBoxes.settingsKey,
      current.copyWith(syncStatus: SyncStatus.failed),
    );
  }

  /// Applies remote settings pulled from Firestore without re-enqueueing sync.
  Future<void> applyRemoteSettings(
    Map<String, dynamic> remoteMap, {
    DateTime? syncedAt,
  }) async {
    final current = getSettings();
    final merged = current.mergeFromFirestoreMap(remoteMap, syncedAt: syncedAt);
    await _db.settingsBox.put(HiveBoxes.settingsKey, merged);
  }

  Future<void> clearSyncState() async {
    final current = getSettings();
    await _db.settingsBox.put(
      HiveBoxes.settingsKey,
      current.copyWith(clearLastSyncTime: true, syncStatus: SyncStatus.synced),
    );
  }

  bool get isOnboardingCompleted =>
      (_db.appMetaBox.get(HiveBoxes.onboardingCompletedKey) as bool?) ?? false;

  Future<void> setOnboardingCompleted(bool completed) async {
    await _db.appMetaBox.put(HiveBoxes.onboardingCompletedKey, completed);
  }

  bool get isGuestSessionActive =>
      (_db.appMetaBox.get(HiveBoxes.guestSessionActiveKey) as bool?) ?? false;

  Future<void> setGuestSessionActive(bool active) async {
    await _db.appMetaBox.put(HiveBoxes.guestSessionActiveKey, active);
  }

  String? get activeAccountUid =>
      _db.appMetaBox.get(HiveBoxes.activeAccountUidKey) as String?;

  Future<void> setActiveAccountUid(String? uid) async {
    if (uid == null) {
      await _db.appMetaBox.delete(HiveBoxes.activeAccountUidKey);
    } else {
      await _db.appMetaBox.put(HiveBoxes.activeAccountUidKey, uid);
    }
  }

  /// Persists selected UI theme mode ('light', 'dark', or 'system').
  String get themeModeName =>
      (_db.appMetaBox.get(HiveBoxes.themeModeKey) as String?) ?? 'light';

  Future<void> setThemeModeName(String modeName) async {
    await _db.appMetaBox.put(HiveBoxes.themeModeKey, modeName);
  }

  /// Restores notification, sync, and theme preferences to default values.
  Future<AppSettings> resetPreferencesToDefaults({DateTime? now}) async {
    final reset = await updatePreferences(
      localRemindersEnabled: true,
      fcmEnabled: true,
      soundEnabled: true,
      vibrationEnabled: true,
      cloudSyncEnabled: true,
      now: now,
    );
    await setThemeModeName('light');
    return reset;
  }

  String? getProfilePhotoBase64(String uid) =>
      _db.appMetaBox.get('${HiveBoxes.profilePhotoPrefix}$uid') as String?;

  Future<void> setProfilePhotoBase64(String uid, String? base64Data) async {
    final key = '${HiveBoxes.profilePhotoPrefix}$uid';
    if (base64Data == null || base64Data.isEmpty) {
      await _db.appMetaBox.delete(key);
    } else {
      await _db.appMetaBox.put(key, base64Data);
    }
  }

  Map<String, dynamic>? getMedicineDraft() {
    final raw = _db.appMetaBox.get(HiveBoxes.draftMedicineKey);
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return null;
  }

  Future<void> saveMedicineDraft(Map<String, dynamic>? draft) async {
    if (draft == null) {
      await _db.appMetaBox.delete(HiveBoxes.draftMedicineKey);
    } else {
      await _db.appMetaBox.put(HiveBoxes.draftMedicineKey, draft);
    }
  }

  bool get wasNotificationPrompted =>
      (_db.appMetaBox.get(HiveBoxes.notifPromptedKey) as bool?) ?? false;

  Future<void> setNotificationPrompted(bool prompted) async {
    await _db.appMetaBox.put(HiveBoxes.notifPromptedKey, prompted);
  }
}
