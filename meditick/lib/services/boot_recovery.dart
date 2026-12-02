import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/repositories/dose_repository.dart';
import 'package:meditick/repositories/medicine_repository.dart';
import 'package:meditick/repositories/settings_repository.dart';
import 'package:meditick/repositories/sync_repository.dart';
import 'package:meditick/services/database_service.dart';
import 'package:meditick/services/notification_service.dart';
import 'package:meditick/services/timezone_service.dart';

/// Top-level background callback for notification action buttons when the
/// app UI is not active. Only explicit action button taps mutate dose state.
@pragma('vm:entry-point')
Future<void> onDidReceiveBackgroundNotificationResponse(
  NotificationResponse response,
) async {
  final payload = NotificationPayload.tryParse(response.payload);
  if (payload == null || payload.doseId == null) return;

  final actionId = response.actionId;
  if (actionId != AppConstants.actionMarkTaken &&
      actionId != AppConstants.actionSkipDose &&
      actionId != AppConstants.actionSnooze) {
    return;
  }

  WidgetsFlutterBinding.ensureInitialized();

  final db = DatabaseService();
  await db.init();
  final tz = TimezoneService();
  await tz.init();

  final syncRepo = SyncRepository(db);
  final medRepo = MedicineRepository(db, syncRepo);
  final doseRepo = DoseRepository(db, syncRepo);
  final settingsRepo = SettingsRepository(db, syncRepo);
  final notificationService = NotificationService(
    databaseService: db,
    timezoneService: tz,
    medicineRepository: medRepo,
    doseRepository: doseRepo,
    settingsRepository: settingsRepo,
  );
  await notificationService.initialize(
    backgroundCallback: onDidReceiveBackgroundNotificationResponse,
  );

  if (actionId == AppConstants.actionMarkTaken) {
    await doseRepo.updateDoseStatus(
      doseId: payload.doseId!,
      status: DoseStatus.taken,
    );
    await notificationService.reconcileReminders();
  } else if (actionId == AppConstants.actionSkipDose) {
    await doseRepo.updateDoseStatus(
      doseId: payload.doseId!,
      status: DoseStatus.skipped,
    );
    await notificationService.reconcileReminders();
  } else if (actionId == AppConstants.actionSnooze) {
    await notificationService.snoozeDose(payload.doseId!);
  }
}

/// Top-level Dart entrypoint invoked by [BootRecoveryReceiver] on Android
/// device reboot (`BOOT_COMPLETED`, `MY_PACKAGE_REPLACED`, `QUICKBOOT_POWERON`).
@pragma('vm:entry-point')
Future<void> onBootReconcileEntrypoint() async {
  WidgetsFlutterBinding.ensureInitialized();
  const bootChannel = MethodChannel('com.example.meditick/boot');

  try {
    final db = DatabaseService();
    await db.init();
    final tz = TimezoneService();
    await tz.init();

    final syncRepo = SyncRepository(db);
    final medRepo = MedicineRepository(db, syncRepo);
    final doseRepo = DoseRepository(db, syncRepo);
    final settingsRepo = SettingsRepository(db, syncRepo);

    final notificationService = NotificationService(
      databaseService: db,
      timezoneService: tz,
      medicineRepository: medRepo,
      doseRepository: doseRepo,
      settingsRepository: settingsRepo,
    );
    await notificationService.initialize(
      backgroundCallback: onDidReceiveBackgroundNotificationResponse,
    );

    await notificationService.reconcileReminders(forceRescheduleAll: true);
  } finally {
    try {
      await bootChannel.invokeMethod<void>('reconcileComplete');
    } catch (_) {
      // Ignore if invoked outside Android BootRecoveryReceiver.
    }
  }
}
