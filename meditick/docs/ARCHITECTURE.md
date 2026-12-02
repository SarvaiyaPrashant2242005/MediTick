# MediTick Architecture

## 1. Offline-First Data Layer

MediTick treats **Hive** (`DatabaseService`) as the primary source of truth. UI widgets observe Riverpod providers backed by Hive box streams (`Stream.multi` with immediate `onCancel`), never calling Firebase APIs directly.

### Hive Boxes
- `medicines_box` (`Medicine`, TypeId 1)
- `dose_records_box` (`DoseRecord`, TypeId 2)
- `settings_box` (`AppSettings`, TypeId 3)
- `sync_queue_box` (`SyncOperation`, TypeId 4)
- `notification_meta_box` (tracked scheduled notification IDs)

### Sync Metadata & Tombstones
Every `Medicine`, `DoseRecord`, and `AppSettings` record tracks:
- `id`: Stable UUIDv4 (or deterministic `dose_<medicineId>_<epochMinutes>` for scheduled dose slots)
- `syncStatus`: `synced | pendingCreate | pendingUpdate | pendingDelete | failed`
- `createdAt`, `updatedAt`, `deletedAt`, `lastSyncedAt` (UTC)
- `schemaVersion`: `1`

Deleting a medicine performs a **soft delete** (`deletedAt = now`, `syncStatus = pendingDelete`) and soft-deletes only strictly future `scheduled` doses. Past `taken`, `skipped`, and `missed` `DoseRecord`s preserve `medicineName` and `dosage` snapshots so history and adherence analytics remain complete.

---

## 2. Cloud Firestore & Security Model

All remote documents are user-scoped under `users/{userId}`:
- `users/{userId}/medicines/{medicineId}`
- `users/{userId}/doseRecords/{doseRecordId}`
- `users/{userId}/settings/preferences`
- `users/{userId}/devices/{deviceId}`

### Security Rules ([firestore.rules](../firestore.rules))
- Requires `request.auth != null && request.auth.uid == userId`.
- Validates required fields, types, enum values, string bounds, and `createdAt` immutability on updates.
- Denies access to `/users/{userId}` root and any unmatched paths (`allow read, write: if false`).
- Cloud sync never uploads personal medication data when `AuthService.currentUserId` is `null`.

---

## 3. Synchronization Engine (`SyncService`)

### Cycle Order (Pull-Before-Push LWW)
1. **Single-Flight Lock**: Concurrent `syncNow()` invocations join `_activeSyncFuture`.
2. **Auth & Reachability Check**: Ensures an authenticated UID exists (via anonymous auth or email sign-in) and probes `RemoteDataSource.checkReachability(userId)` with a timeout rather than trusting `connectivity_plus` alone.
3. **Pull Remote Updates First**: Fetches remote medicines, dose records, and settings updated since `lastSyncTime` (with a 5-second clock-skew overlap buffer).
   - Conflict Resolution (**Explicit Last-Write-Wins**):
     - If local has no pending state and remote is newer/changed -> apply remote.
     - If local has pending state (`pendingCreate | pendingUpdate | pendingDelete | failed`): apply remote only if `remote.updatedAt > local.updatedAt`; otherwise retain local pending operation so local state wins on push.
   - Remote applies write directly to Hive without calling `SyncRepository.enqueue`, preventing Hive <-> Firestore infinite feedback loops.
4. **Push Pending Queue**:
   - Reads ready operations from `SyncRepository` (coalesced by `<entityType>_<entityId>`).
   - Uses chunked `WriteBatch` commits (`firestoreBatchLimit = 400`) when multiple operations are ready, falling back to per-item writes on batch errors.
   - Failures increment `retryCount` and schedule `nextRetryAt` with exponential backoff (`5s * 2^(retryCount - 1)`, capped at 15 minutes) up to `maxSyncRetries = 5`.

---

## 4. Local Notifications & Android Boot Recovery

`NotificationService` delegates platform calls through `NotificationGateway` (`FlutterNotificationGateway`) and uses `TimezoneService` for IANA local timezone resolution.

- **Channels**: Dedicated Android channels for `(sound, vibration)` combinations plus `meditick_fcm_updates`.
- **Duplicate Prevention**: Maps each `DoseRecord.id` to a deterministic FNV-1a 31-bit integer ID (`stableNotificationId`) and compares against `pendingNotificationRequests()` and `notificationMetaBox`.
- **Exact Alarm Fallback**: Requests `SCHEDULE_EXACT_ALARM` when available and gracefully falls back to `AndroidScheduleMode.inexactAllowWhileIdle` if exact alarms are denied or throw `PlatformException`.
- **Explicit Confirmation Policy**: Notification body taps only emit `NotificationNavigationEvent`. Only explicit `ACTION_MARK_TAKEN` or `ACTION_SKIP_DOSE` action buttons mutate `DoseStatus`.
- **Boot Recovery**: `BootRecoveryReceiver.kt` listens for `BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, and `QUICKBOOT_POWERON`, starts a headless `FlutterEngine` running `onBootReconcileEntrypoint()`, initializes Hive and Timezone, reconciles upcoming `DoseRecord`s, and restores missing future notifications.

---

## 5. Firebase Cloud Messaging (`FirebaseMessagingService`)

- Top-level `@pragma('vm:entry-point') firebaseMessagingBackgroundHandler` safely guards `Firebase.initializeApp` and performs only lightweight handling without heavy DB synchronization.
- Registers the device token under `users/{userId}/devices/{deviceId}` only when authenticated and `fcmEnabled == true`.
- Disabling FCM unregisters/clears the token without affecting `localRemindersEnabled`, medicine schedules, or dose history.
