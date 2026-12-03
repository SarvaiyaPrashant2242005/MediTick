# MediTick

Offline-first medication reminder, dose tracking, and cloud-synced adherence tracker built with **Flutter**, **Hive**, **Riverpod**, **flutter_local_notifications**, and **Firebase** (`firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_messaging`).

## Key Features

- **Animated Onboarding & Welcome Entry**: Three-page Fresh Medical Green onboarding (`OnboardingScreen`) with illustrations, swipe/button controls, back-gesture support, and persistent completion state, leading into `WelcomeScreen` (Sign In, Create Account, Continue as Guest).
- **Guest, Email/Password & Account Linking**: Supports instant guest usage via Firebase Anonymous Auth (with offline fallback), email/password registration & login, email verification banners, 60s-cooldown password reset, live-blur form validation, guest-to-registered UID credential linking, and controlled LWW merge when signing into an existing account (`MergeGuestDataDialog`).
- **Light & Dark Fresh Medical Green Themes**: Supports Light, Dark, and System theme modes (`AppTheme.light()`, `AppTheme.dark()`) persisted in Hive alongside a confirmation-guarded Settings reset.
- **100% Offline-First Core**: Hive is the primary source of truth. Adding, editing, pausing, deleting medicines, logging doses, and receiving local reminders work without internet or Firebase availability.
- **Reliable Local Reminders & Boot Recovery**: Uses `flutter_local_notifications` + `timezone` + `flutter_timezone` with Android notification channels, exact-alarm permission handling with `inexactAllowWhileIdle` fallback, deterministic notification IDs (preventing duplicates), and a native Android `BootRecoveryReceiver` (`BOOT_COMPLETED` / `MY_PACKAGE_REPLACED`) to reconcile and restore scheduled alarms after device reboot.
- **Explicit Dose Confirmation**: Tapping or dismissing a notification opens the app without altering dose status. Only explicit user action (`Take`, `Skip`, or notification action buttons) marks a dose.
- **Tombstone Soft Deletion**: Deleting a medicine sets `deletedAt` for sync propagation and stops future scheduled reminders while preserving historical `DoseRecord` entries (`medicineName` and `dosage` snapshots) in History & Analytics.
- **Offline-First Cloud Synchronization**: `SyncService` queues local mutations in Hive across restarts, coalesces updates, retries with bounded exponential backoff (`maxSyncRetries = 5`), verifies Firestore reachability beyond interface state, resolves conflicts via explicit **Last-Write-Wins (LWW)** on `updatedAt`, and prevents feedback loops.
- **User-Scoped Firebase Security**: Data is stored strictly under `users/{userId}/...` (anonymous or email-linked UID) and protected by [firestore.rules](firestore.rules).
- **Separate FCM Preferences**: Disabling Firebase Cloud Messaging cleans up the device token and suppresses remote pushes without ever disabling local medicine reminders.

## Architecture Overview

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for full details on data models, synchronization, conflict resolution, security rules, and notification scheduling.

```text
lib/
  core/          # Constants, Hive box keys, Light/Dark themes, GoRouter guards, validators, brand widgets
  models/        # Medicine, DoseRecord, AppSettings, SyncOperation, DeviceRegistration, AuthState, UserProfile
  repositories/  # MedicineRepository, DoseRepository, SettingsRepository, SyncRepository
  services/      # DatabaseService, TimezoneService, FirebaseService, AuthService,
                 # FirestoreService, ConnectivityService, SyncService,
                 # NotificationService, FirebaseMessagingService, boot_recovery
  providers/     # Riverpod 3 providers, AuthController, ThemeModeNotifier & MediTickActionsController
  features/      # Splash, Onboarding, Auth (Welcome/Login/Register/ForgotPassword),
                 # Profile, Dashboard, Medicines, History & Analytics, Settings
```

## Running & Verification

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

To deploy Firestore Security Rules to the connected Firebase project:

```bash
firebase deploy --only firestore:rules
```
