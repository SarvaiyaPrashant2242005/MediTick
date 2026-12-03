import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/models/medicine_frequency.dart';
import 'package:meditick/repositories/dose_repository.dart';
import 'package:meditick/repositories/medicine_repository.dart';
import 'package:meditick/repositories/settings_repository.dart';
import 'package:meditick/repositories/sync_repository.dart';
import 'package:meditick/services/database_service.dart';
import 'package:meditick/services/notification_service.dart';
import 'package:meditick/services/timezone_service.dart';
import 'package:timezone/timezone.dart' as tz;

class FakeNotificationGateway implements NotificationGateway {
  final Map<int, PendingNotificationRequest> scheduled = {};
  final List<int> cancelledIds = [];
  final List<AndroidNotificationChannel> createdChannels = [];
  final List<AndroidScheduleMode> scheduleModesUsed = [];
  bool notificationsEnabled = true;
  bool exactAlarmsEnabled = true;
  bool throwOnExactSchedule = false;
  int showCount = 0;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) async => true;

  @override
  Future<NotificationAppLaunchDetails?>
  getNotificationAppLaunchDetails() async =>
      const NotificationAppLaunchDetails(false);

  @override
  Future<void> createAndroidChannel(AndroidNotificationChannel channel) async {
    createdChannels.add(channel);
  }

  @override
  Future<bool?> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<bool?> canScheduleExactNotifications() async => exactAlarmsEnabled;

  @override
  Future<bool?> requestNotificationsPermission() async {
    notificationsEnabled = true;
    return true;
  }

  @override
  Future<bool?> requestExactAlarmsPermission() async {
    exactAlarmsEnabled = true;
    return true;
  }

  @override
  Future<bool?> requestIosPermissions() async => true;

  @override
  Future<void> zonedSchedule({
    required int id,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    String? title,
    String? body,
    String? payload,
  }) async {
    if (throwOnExactSchedule &&
        androidScheduleMode == AndroidScheduleMode.exactAllowWhileIdle) {
      throw PlatformException(code: 'exact_alarms_not_permitted');
    }
    scheduleModesUsed.add(androidScheduleMode);
    scheduled[id] = PendingNotificationRequest(id, title, body, payload);
  }

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails,
    String? payload,
  }) async {
    showCount++;
  }

  @override
  Future<void> cancel({required int id}) async {
    cancelledIds.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    scheduled.clear();
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async {
    return scheduled.values.toList();
  }
}

void main() {
  late Directory tempDir;
  late DatabaseService db;
  late TimezoneService tzService;
  late SyncRepository syncRepo;
  late MedicineRepository medRepo;
  late DoseRepository doseRepo;
  late SettingsRepository settingsRepo;
  late FakeNotificationGateway gateway;
  late NotificationService notificationService;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('meditick_notif_');
    db = DatabaseService();
    await db.init(testPath: tempDir.path);
    tzService = TimezoneService(timezoneNameLoader: () async => 'UTC');
    await tzService.init();
    syncRepo = SyncRepository(db);
    medRepo = MedicineRepository(db, syncRepo);
    doseRepo = DoseRepository(db, syncRepo);
    settingsRepo = SettingsRepository(db, syncRepo);
    gateway = FakeNotificationGateway();
    notificationService = NotificationService(
      databaseService: db,
      timezoneService: tzService,
      medicineRepository: medRepo,
      doseRepository: doseRepo,
      settingsRepository: settingsRepo,
      gateway: gateway,
    );
    await notificationService.initialize();
  });

  tearDown(() async {
    await notificationService.dispose();
    await db.close();
    await Hive.deleteFromDisk();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('initializes timezone and handles permissions cleanly', () async {
    expect(notificationService.isInitialized, isTrue);
    gateway.notificationsEnabled = false;
    gateway.exactAlarmsEnabled = false;

    final before = await notificationService.getPermissionStatus();
    expect(before.notificationsGranted, isFalse);
    expect(before.exactAlarmsGranted, isFalse);

    final after = await notificationService.requestPermissions();
    expect(after.notificationsGranted, isTrue);
    expect(after.exactAlarmsGranted, isTrue);
  });

  test(
    'Scenario 4: schedules reminders offline, prevents duplicates, and cancels on pause/delete',
    () async {
      final now = DateTime.now();
      final med = await medRepo.addMedicine(
        name: 'Levothyroxine',
        dosage: '50',
        unit: 'mcg',
        frequency: MedicineFrequency.daily,
        scheduleTimes: const ['07:00', '19:00'],
        startDate: now,
      );

      final count1 = await notificationService.reconcileReminders(now: now);
      expect(count1, greaterThan(0));
      final scheduledCountAfterFirst = gateway.scheduled.length;

      // Second reconciliation must not schedule duplicate notifications.
      gateway.scheduleModesUsed.clear();
      final count2 = await notificationService.reconcileReminders(now: now);
      expect(count2, count1);
      expect(gateway.scheduled.length, scheduledCountAfterFirst);
      expect(gateway.scheduleModesUsed, isEmpty);

      // Pause medicine -> future scheduled doses & notifications are cancelled.
      await medRepo.setPaused(med.id, true);
      await doseRepo.softDeleteFutureScheduledForMedicine(med.id);
      await notificationService.reconcileReminders(now: now);
      expect(gateway.scheduled, isEmpty);
      expect(gateway.cancelledIds.length, scheduledCountAfterFirst);
    },
  );

  test(
    'Scenario 5: boot recovery restores future notifications after OS pending queue cleared',
    () async {
      final now = DateTime.now();
      await medRepo.addMedicine(
        name: 'Metformin',
        dosage: '500',
        unit: 'mg',
        frequency: MedicineFrequency.daily,
        scheduleTimes: const ['08:00'],
        startDate: now,
      );

      final initialCount = await notificationService.reconcileReminders(
        now: now,
      );
      expect(initialCount, greaterThan(0));

      // Simulate reboot wiping OS AlarmManager pending requests.
      gateway.scheduled.clear();
      expect(gateway.scheduled, isEmpty);

      // Boot recovery reconciliation restores all future notifications.
      final restoredCount = await notificationService.reconcileReminders(
        now: now,
        forceRescheduleAll: true,
      );
      expect(restoredCount, initialCount);
      expect(gateway.scheduled.length, initialCount);
    },
  );

  test(
    'Scenario 8: tapping notification opens screen without marking dose taken; explicit action marks taken',
    () async {
      final now = DateTime.now();
      final med = await medRepo.addMedicine(
        name: 'Insulin',
        dosage: '10',
        unit: 'units',
        frequency: MedicineFrequency.daily,
        scheduleTimes: const ['08:00', '20:00'],
        startDate: now,
      );
      await notificationService.reconcileReminders(now: now);
      final dose = doseRepo.getUpcomingScheduledDoses().firstWhere(
        (d) => d.medicineId == med.id,
      );

      final navEvents = <NotificationNavigationEvent>[];
      final sub = notificationService.navigationEvents.listen(navEvents.add);

      final payload = NotificationPayload(
        type: 'dose_reminder',
        medicineId: med.id,
        doseId: dose.id,
        route: '/dashboard',
      ).toJsonString();

      // Body tap -> navigation only, dose MUST stay scheduled.
      await notificationService.handleNotificationResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotification,
          payload: payload,
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(navEvents, hasLength(1));
      expect(navEvents.first.payload.doseId, dose.id);
      expect(doseRepo.getById(dose.id)!.status, DoseStatus.scheduled);

      // Explicit "Mark Taken" action button -> marks dose as taken!
      await notificationService.handleNotificationResponse(
        NotificationResponse(
          notificationResponseType:
              NotificationResponseType.selectedNotificationAction,
          actionId: AppConstants.actionMarkTaken,
          payload: payload,
        ),
      );
      expect(doseRepo.getById(dose.id)!.status, DoseStatus.taken);
      expect(doseRepo.getById(dose.id)!.takenTime, isNotNull);

      await sub.cancel();
    },
  );

  test(
    'falls back gracefully to inexact scheduling when exact alarms are denied',
    () async {
      gateway.throwOnExactSchedule = true;
      gateway.exactAlarmsEnabled = true;

      final now = DateTime.now();
      await medRepo.addMedicine(
        name: 'Calcium',
        dosage: '500',
        unit: 'mg',
        frequency: MedicineFrequency.daily,
        scheduleTimes: const ['12:00'],
        startDate: now,
      );

      final scheduled = await notificationService.reconcileReminders(now: now);
      expect(scheduled, greaterThan(0));
      expect(
        gateway.scheduleModesUsed,
        contains(AndroidScheduleMode.inexactAllowWhileIdle),
      );
    },
  );

  test(
    'disabling local reminders cancels scheduled alerts without deleting history or schedules',
    () async {
      final now = DateTime.now();
      final med = await medRepo.addMedicine(
        name: 'Vitamin C',
        dosage: '500',
        unit: 'mg',
        frequency: MedicineFrequency.daily,
        scheduleTimes: const ['09:00'],
        startDate: now,
      );
      await notificationService.reconcileReminders(now: now);
      expect(gateway.scheduled, isNotEmpty);

      await settingsRepo.updatePreferences(localRemindersEnabled: false);
      final count = await notificationService.reconcileReminders(now: now);
      expect(count, 0);
      expect(gateway.scheduled, isEmpty);
      expect(medRepo.getById(med.id), isNotNull);
      expect(doseRepo.getAllDoses(), isNotEmpty);
    },
  );

  test(
    'snoozed reminder survives reconcileReminders while scheduled and cancels once marked taken',
    () async {
      final now = DateTime.now();
      final med = await medRepo.addMedicine(
        name: 'Amoxicillin',
        dosage: '500',
        unit: 'mg',
        frequency: MedicineFrequency.daily,
        scheduleTimes: const ['08:00'],
        startDate: now,
      );
      await notificationService.reconcileReminders(now: now);
      final dose = doseRepo.getUpcomingScheduledDoses().firstWhere(
        (d) => d.medicineId == med.id,
      );

      await notificationService.snoozeDose(dose.id);
      expect(
        gateway.scheduled.values.any(
          (req) =>
              NotificationPayload.tryParse(req.payload)?.type == 'dose_snooze',
        ),
        isTrue,
      );

      // Re-reconciling while dose is still scheduled MUST keep the active snooze intact!
      await notificationService.reconcileReminders(now: now);
      expect(
        gateway.scheduled.values.any(
          (req) =>
              NotificationPayload.tryParse(req.payload)?.type == 'dose_snooze',
        ),
        isTrue,
      );

      // Once marked taken, reconcileReminders cancels the snooze alert automatically.
      await doseRepo.updateDoseStatus(
        doseId: dose.id,
        status: DoseStatus.taken,
      );
      await notificationService.reconcileReminders(now: now);
      expect(
        gateway.scheduled.values.any(
          (req) =>
              NotificationPayload.tryParse(req.payload)?.type == 'dose_snooze',
        ),
        isFalse,
      );
    },
  );

  test('scheduleTestReminder schedules an exact 5-second test alert', () async {
    gateway.exactAlarmsEnabled = true;
    final ok = await notificationService.scheduleTestReminder();
    expect(ok, isTrue);
    expect(
      gateway.scheduled.values.any(
        (req) =>
            NotificationPayload.tryParse(req.payload)?.type == 'test_reminder',
      ),
      isTrue,
    );
    expect(
      gateway.scheduleModesUsed,
      contains(AndroidScheduleMode.exactAllowWhileIdle),
    );
  });
}
