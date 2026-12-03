import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/core/constants/hive_boxes.dart';
import 'package:meditick/core/utils/notification_id.dart';
import 'package:meditick/models/app_settings.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/repositories/dose_repository.dart';
import 'package:meditick/repositories/medicine_repository.dart';
import 'package:meditick/repositories/settings_repository.dart';
import 'package:meditick/services/database_service.dart';
import 'package:meditick/services/timezone_service.dart';
import 'package:timezone/timezone.dart' as tz;

class NotificationPayload {
  const NotificationPayload({
    required this.type,
    this.medicineId,
    this.doseId,
    this.route,
  });

  final String type;
  final String? medicineId;
  final String? doseId;
  final String? route;

  String toJsonString() => jsonEncode({
    'type': type,
    if (medicineId != null) 'medicineId': medicineId,
    if (doseId != null) 'doseId': doseId,
    if (route != null) 'route': route,
  });

  static NotificationPayload? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final type = decoded['type'] as String?;
      if (type == null || type.isEmpty) return null;
      return NotificationPayload(
        type: type,
        medicineId: decoded['medicineId'] as String?,
        doseId: decoded['doseId'] as String?,
        route: decoded['route'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

class NotificationPermissionStatus {
  const NotificationPermissionStatus({
    required this.notificationsGranted,
    required this.exactAlarmsGranted,
  });

  final bool notificationsGranted;
  final bool exactAlarmsGranted;
}

class NotificationNavigationEvent {
  const NotificationNavigationEvent({required this.payload, this.actionId});

  final NotificationPayload payload;
  final String? actionId;
}

abstract class NotificationGateway {
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  });

  Future<NotificationAppLaunchDetails?> getNotificationAppLaunchDetails();
  Future<void> createAndroidChannel(AndroidNotificationChannel channel);
  Future<bool?> areNotificationsEnabled();
  Future<bool?> canScheduleExactNotifications();
  Future<bool?> requestNotificationsPermission();
  Future<bool?> requestExactAlarmsPermission();
  Future<bool?> requestIosPermissions();
  Future<void> zonedSchedule({
    required int id,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    String? title,
    String? body,
    String? payload,
  });
  Future<void> show({
    required int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails,
    String? payload,
  });
  Future<void> cancel({required int id});
  Future<void> cancelAll();
  Future<List<PendingNotificationRequest>> pendingNotificationRequests();
}

class FlutterNotificationGateway implements NotificationGateway {
  FlutterNotificationGateway({FlutterLocalNotificationsPlugin? plugin})
    : plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin plugin;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
    onDidReceiveBackgroundNotificationResponse,
  }) {
    return plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: onDidReceiveNotificationResponse,
      onDidReceiveBackgroundNotificationResponse:
          onDidReceiveBackgroundNotificationResponse,
    );
  }

  @override
  Future<NotificationAppLaunchDetails?> getNotificationAppLaunchDetails() {
    return plugin.getNotificationAppLaunchDetails();
  }

  @override
  Future<void> createAndroidChannel(AndroidNotificationChannel channel) async {
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(channel);
  }

  @override
  Future<bool?> areNotificationsEnabled() async {
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return android?.areNotificationsEnabled();
  }

  @override
  Future<bool?> canScheduleExactNotifications() async {
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return android?.canScheduleExactNotifications();
  }

  @override
  Future<bool?> requestNotificationsPermission() async {
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return android?.requestNotificationsPermission();
  }

  @override
  Future<bool?> requestExactAlarmsPermission() async {
    final android = plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return android?.requestExactAlarmsPermission();
  }

  @override
  Future<bool?> requestIosPermissions() async {
    final ios = plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    return ios?.requestPermissions(alert: true, badge: true, sound: true);
  }

  @override
  Future<void> zonedSchedule({
    required int id,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails notificationDetails,
    required AndroidScheduleMode androidScheduleMode,
    String? title,
    String? body,
    String? payload,
  }) {
    return plugin.zonedSchedule(
      id: id,
      scheduledDate: scheduledDate,
      notificationDetails: notificationDetails,
      androidScheduleMode: androidScheduleMode,
      title: title,
      body: body,
      payload: payload,
    );
  }

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails,
    String? payload,
  }) {
    return plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: notificationDetails,
      payload: payload,
    );
  }

  @override
  Future<void> cancel({required int id}) => plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => plugin.cancelAll();

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() {
    return plugin.pendingNotificationRequests();
  }
}

class NotificationService {
  NotificationService({
    required DatabaseService databaseService,
    required TimezoneService timezoneService,
    required MedicineRepository medicineRepository,
    required DoseRepository doseRepository,
    required SettingsRepository settingsRepository,
    NotificationGateway? gateway,
    this.onExplicitDoseAction,
  }) : _db = databaseService,
       _tz = timezoneService,
       _medicineRepo = medicineRepository,
       _doseRepo = doseRepository,
       _settingsRepo = settingsRepository,
       _gateway = gateway ?? FlutterNotificationGateway();

  final DatabaseService _db;
  final TimezoneService _tz;
  final MedicineRepository _medicineRepo;
  final DoseRepository _doseRepo;
  final SettingsRepository _settingsRepo;
  final NotificationGateway _gateway;
  final Future<void> Function(String doseId, DoseStatus status)?
  onExplicitDoseAction;

  bool _initialized = false;
  bool get isInitialized => _initialized;

  final StreamController<NotificationNavigationEvent> _tapController =
      StreamController<NotificationNavigationEvent>.broadcast();

  Stream<NotificationNavigationEvent> get navigationEvents =>
      _tapController.stream;

  NotificationNavigationEvent? _pendingLaunchEvent;
  NotificationNavigationEvent? consumePendingLaunchEvent() {
    final event = _pendingLaunchEvent;
    _pendingLaunchEvent = null;
    return event;
  }

  Future<void> initialize({
    DidReceiveBackgroundNotificationResponseCallback? backgroundCallback,
  }) async {
    if (_initialized) return;

    await _tz.init();

    const androidSettings = AndroidInitializationSettings(
      '@drawable/ic_notification',
    );
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const windowsSettings = WindowsInitializationSettings(
      appName: AppConstants.appName,
      appUserModelId: 'Com.MediTick.App',
      guid: 'b5a8e7c2-4f31-4d9a-9e20-6c1b3a9f8d12',
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
      windows: windowsSettings,
    );

    await _gateway.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: handleNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: backgroundCallback,
    );

    await _createAndroidChannels();

    final launchDetails = await _gateway.getNotificationAppLaunchDetails();
    if (launchDetails?.didNotificationLaunchApp == true &&
        launchDetails?.notificationResponse != null) {
      await handleNotificationResponse(
        launchDetails!.notificationResponse!,
        fromAppLaunch: true,
      );
    }

    _initialized = true;
  }

  Future<void> _createAndroidChannels() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    final channels = [
      AndroidNotificationChannel(
        AppConstants.reminderChannelId,
        'Medicine Reminders',
        description: 'Scheduled medicine dose alerts with sound and vibration',
        importance: Importance.max,
        playSound: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 350, 200, 350]),
      ),
      const AndroidNotificationChannel(
        AppConstants.reminderChannelSilentId,
        'Medicine Reminders (Silent)',
        description: 'Scheduled medicine dose alerts with vibration only',
        importance: Importance.high,
        playSound: false,
        enableVibration: true,
      ),
      const AndroidNotificationChannel(
        AppConstants.reminderChannelNoVibrateId,
        'Medicine Reminders (No Vibration)',
        description: 'Scheduled medicine dose alerts with sound only',
        importance: Importance.high,
        playSound: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: false,
      ),
      const AndroidNotificationChannel(
        AppConstants.reminderChannelQuietId,
        'Medicine Reminders (Quiet)',
        description: 'Silent medicine dose alerts without vibration',
        importance: Importance.defaultImportance,
        playSound: false,
        enableVibration: false,
      ),
      const AndroidNotificationChannel(
        AppConstants.fcmChannelId,
        'MediTick Updates',
        description: 'Remote cloud updates and general notifications',
        importance: Importance.defaultImportance,
      ),
    ];

    for (final channel in channels) {
      await _gateway.createAndroidChannel(channel);
    }
  }

  Future<NotificationPermissionStatus> getPermissionStatus() async {
    if (kIsWeb) {
      return const NotificationPermissionStatus(
        notificationsGranted: false,
        exactAlarmsGranted: false,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      final notif = await _gateway.areNotificationsEnabled() ?? true;
      final exact = await _gateway.canScheduleExactNotifications() ?? false;
      return NotificationPermissionStatus(
        notificationsGranted: notif,
        exactAlarmsGranted: exact,
      );
    }

    return const NotificationPermissionStatus(
      notificationsGranted: true,
      exactAlarmsGranted: true,
    );
  }

  Future<NotificationPermissionStatus> requestPermissions({
    bool requestExactAlarms = true,
  }) async {
    if (kIsWeb) {
      return const NotificationPermissionStatus(
        notificationsGranted: false,
        exactAlarmsGranted: false,
      );
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      await _gateway.requestNotificationsPermission();
      if (requestExactAlarms) {
        await _gateway.requestExactAlarmsPermission();
      }
      return getPermissionStatus();
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final granted = await _gateway.requestIosPermissions() ?? false;
      return NotificationPermissionStatus(
        notificationsGranted: granted,
        exactAlarmsGranted: granted,
      );
    }

    return getPermissionStatus();
  }

  /// Handles foreground/launch notification taps and explicit action buttons.
  /// CRITICAL: Tapping or dismissing a notification NEVER marks a dose taken.
  Future<void> handleNotificationResponse(
    NotificationResponse response, {
    bool fromAppLaunch = false,
  }) async {
    final payload = NotificationPayload.tryParse(response.payload);
    if (payload == null) return;

    final actionId = response.actionId;
    if (actionId == AppConstants.actionMarkTaken && payload.doseId != null) {
      await _markDoseExplicitly(payload.doseId!, DoseStatus.taken);
      return;
    }

    if (actionId == AppConstants.actionSkipDose && payload.doseId != null) {
      await _markDoseExplicitly(payload.doseId!, DoseStatus.skipped);
      return;
    }

    if (actionId == AppConstants.actionSnooze && payload.doseId != null) {
      await snoozeDose(payload.doseId!);
      return;
    }

    // Body tap -> open screen ONLY, never mark taken.
    final event = NotificationNavigationEvent(
      payload: payload,
      actionId: actionId,
    );
    if (fromAppLaunch) {
      _pendingLaunchEvent = event;
    }
    if (!_tapController.isClosed) {
      _tapController.add(event);
    }
  }

  Future<void> _markDoseExplicitly(String doseId, DoseStatus status) async {
    if (onExplicitDoseAction != null) {
      await onExplicitDoseAction!(doseId, status);
      return;
    }
    await _doseRepo.updateDoseStatus(doseId: doseId, status: status);
    await reconcileReminders();
  }

  Future<void> snoozeDose(
    String doseId, {
    Duration duration = const Duration(minutes: 15),
  }) async {
    final dose = _doseRepo.getById(doseId);
    if (dose == null || dose.status != DoseStatus.scheduled) return;
    final settings = _settingsRepo.getSettings();
    if (!settings.localRemindersEnabled) return;

    final snoozeAt = DateTime.now().toUtc().add(duration);
    final snoozeId = stableNotificationId('snooze_${dose.id}');
    final payload = NotificationPayload(
      type: 'dose_snooze',
      medicineId: dose.medicineId,
      doseId: dose.id,
      route: '/dashboard',
    ).toJsonString();

    await _scheduleSafe(
      id: snoozeId,
      title: 'Snoozed: ${dose.medicineName}',
      body: 'Time to take ${dose.dosage}',
      scheduledUtc: snoozeAt,
      details: _reminderNotificationDetails(settings),
      payload: payload,
    );
  }

  /// Reconciles active medicines -> upcoming DoseRecords -> scheduled local
  /// notifications, cancelling obsolete IDs and preventing duplicates.
  Future<int> reconcileReminders({
    DateTime? now,
    bool forceRescheduleAll = false,
  }) async {
    final currentUtc = (now ?? DateTime.now()).toUtc();
    final currentLocal = currentUtc.toLocal();
    final settings = _settingsRepo.getSettings();

    final trackedIds = _readTrackedIds();
    final pending = await _safePendingRequests();

    if (!settings.localRemindersEnabled) {
      // Cancel scheduled reminder and snooze notifications without touching schedules/history.
      final idsToCancel = <int>{...trackedIds};
      for (final req in pending) {
        final parsed = NotificationPayload.tryParse(req.payload);
        if (parsed?.type == 'dose_reminder' || parsed?.type == 'dose_snooze') {
          idsToCancel.add(req.id);
        }
      }
      for (final id in idsToCancel) {
        await _gateway.cancel(id: id);
      }
      await _writeTrackedIds(const <int>{});
      return 0;
    }

    final activeMedicines = _medicineRepo.getActiveMedicines();
    final startOfTodayLocal = DateTime(
      currentLocal.year,
      currentLocal.month,
      currentLocal.day,
    );
    final horizonLocal = currentLocal.add(
      const Duration(days: AppConstants.scheduleHorizonDays),
    );

    await _doseRepo.reconcileScheduleWindow(
      activeMedicines: activeMedicines,
      fromLocal: startOfTodayLocal,
      toLocal: horizonLocal,
      now: currentUtc,
    );

    final activeIds = activeMedicines.map((m) => m.id).toSet();
    final upcomingDoses = _doseRepo
        .getUpcomingScheduledDoses(from: currentUtc)
        .where((d) => activeIds.contains(d.medicineId))
        .toList();

    final desiredById = <int, DoseRecord>{};
    for (final dose in upcomingDoses) {
      final notifId = stableNotificationId(dose.id);
      desiredById[notifId] = dose;
    }

    final pendingReminderIds = <int>{};
    final obsoleteSnoozeIds = <int>{};
    for (final req in pending) {
      final parsed = NotificationPayload.tryParse(req.payload);
      if (parsed?.type == 'dose_reminder') {
        pendingReminderIds.add(req.id);
      } else if (parsed?.type == 'dose_snooze') {
        final snoozedDose = parsed?.doseId == null
            ? null
            : _doseRepo.getById(parsed!.doseId!);
        if (snoozedDose == null ||
            snoozedDose.status != DoseStatus.scheduled ||
            !activeIds.contains(snoozedDose.medicineId)) {
          obsoleteSnoozeIds.add(req.id);
        }
      }
    }

    // Cancel any obsolete or orphaned reminder/snooze notifications.
    final obsoleteIds = <int>{
      ...trackedIds.where((id) => !desiredById.containsKey(id)),
      ...pendingReminderIds.where((id) => !desiredById.containsKey(id)),
      ...obsoleteSnoozeIds,
    };
    for (final id in obsoleteIds) {
      await _gateway.cancel(id: id);
    }

    final details = _reminderNotificationDetails(settings);
    var scheduledCount = 0;

    for (final entry in desiredById.entries) {
      final notifId = entry.key;
      final dose = entry.value;

      // Duplicate prevention: skip if already pending unless forced (e.g. sound/vibration change).
      if (!forceRescheduleAll && pendingReminderIds.contains(notifId)) {
        scheduledCount++;
        continue;
      }

      if (forceRescheduleAll && pendingReminderIds.contains(notifId)) {
        await _gateway.cancel(id: notifId);
      }

      final payload = NotificationPayload(
        type: 'dose_reminder',
        medicineId: dose.medicineId,
        doseId: dose.id,
        route: '/dashboard',
      ).toJsonString();

      final scheduled = await _scheduleSafe(
        id: notifId,
        title: 'Medicine Reminder: ${dose.medicineName}',
        body: 'Scheduled dose: ${dose.dosage}',
        scheduledUtc: dose.scheduledTime,
        details: details,
        payload: payload,
      );
      if (scheduled) {
        scheduledCount++;
      }
    }

    await _writeTrackedIds(desiredById.keys.toSet());
    return scheduledCount;
  }

  Future<void> showFcmNotification({
    required String title,
    required String body,
    String? route,
  }) async {
    final settings = _settingsRepo.getSettings();
    if (!settings.fcmEnabled) return;

    final id = stableNotificationId(
      'fcm_${DateTime.now().microsecondsSinceEpoch}',
    );
    final payload = NotificationPayload(
      type: 'fcm',
      route: route ?? '/dashboard',
    ).toJsonString();

    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        AppConstants.fcmChannelId,
        'MediTick Updates',
        channelDescription: 'Remote cloud updates and general notifications',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(),
    );

    await _gateway.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: details,
      payload: payload,
    );
  }

  /// Schedules a 5-second diagnostic reminder so users can verify on-time
  /// notification + exact alarm delivery on their device.
  Future<bool> scheduleTestReminder({
    Duration delay = const Duration(seconds: 5),
  }) async {
    final settings = _settingsRepo.getSettings();
    final id = stableNotificationId('meditick_test_reminder');
    await _gateway.cancel(id: id);
    final payload = const NotificationPayload(
      type: 'test_reminder',
      route: '/dashboard',
    ).toJsonString();
    return _scheduleSafe(
      id: id,
      title: 'MediTick Test Reminder',
      body: 'Scheduled local reminders are working on time.',
      scheduledUtc: DateTime.now().toUtc().add(delay),
      details: _reminderNotificationDetails(settings),
      payload: payload,
    );
  }

  Future<bool> _scheduleSafe({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledUtc,
    required NotificationDetails details,
    required String payload,
  }) async {
    final nowTz = _tz.nowLocal();
    var tzDate = _tz.toLocalTz(scheduledUtc);
    if (!tzDate.isAfter(nowTz)) {
      final secondsPast = nowTz.difference(tzDate).inSeconds;
      if (secondsPast > 5) {
        return false;
      }
      tzDate = nowTz.add(const Duration(seconds: 2));
    }
    final canExact = await _gateway.canScheduleExactNotifications() ?? false;
    final primaryMode = canExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    try {
      await _gateway.zonedSchedule(
        id: id,
        scheduledDate: tzDate,
        notificationDetails: details,
        androidScheduleMode: primaryMode,
        title: title,
        body: body,
        payload: payload,
      );
      return true;
    } catch (_) {
      if (primaryMode != AndroidScheduleMode.inexactAllowWhileIdle) {
        try {
          await _gateway.zonedSchedule(
            id: id,
            scheduledDate: tzDate,
            notificationDetails: details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            title: title,
            body: body,
            payload: payload,
          );
          return true;
        } catch (_) {
          return false;
        }
      }
      return false;
    }
  }

  NotificationDetails _reminderNotificationDetails(AppSettings settings) {
    final (channelId, channelName) = switch ((
      settings.soundEnabled,
      settings.vibrationEnabled,
    )) {
      (true, true) => (AppConstants.reminderChannelId, 'Medicine Reminders'),
      (false, true) => (
        AppConstants.reminderChannelSilentId,
        'Medicine Reminders (Silent)',
      ),
      (true, false) => (
        AppConstants.reminderChannelNoVibrateId,
        'Medicine Reminders (No Vibration)',
      ),
      (false, false) => (
        AppConstants.reminderChannelQuietId,
        'Medicine Reminders (Quiet)',
      ),
    };

    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: 'Scheduled medicine dose alerts',
        icon: '@drawable/ic_notification',
        largeIcon: const DrawableResourceAndroidBitmap('@mipmap/launcher_icon'),
        color: const Color(0xFF0D9488),
        importance: settings.soundEnabled || settings.vibrationEnabled
            ? Importance.max
            : Importance.defaultImportance,
        priority: settings.soundEnabled || settings.vibrationEnabled
            ? Priority.max
            : Priority.defaultPriority,
        playSound: settings.soundEnabled,
        enableVibration: settings.vibrationEnabled,
        audioAttributesUsage: AudioAttributesUsage.alarm,
        visibility: NotificationVisibility.public,
        category: AndroidNotificationCategory.reminder,
        actions: const [
          AndroidNotificationAction(
            AppConstants.actionMarkTaken,
            'Mark Taken',
            showsUserInterface: false,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            AppConstants.actionSnooze,
            'Snooze 15m',
            showsUserInterface: false,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            AppConstants.actionSkipDose,
            'Skip',
            showsUserInterface: false,
            cancelNotification: true,
          ),
        ],
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: settings.soundEnabled,
      ),
    );
  }

  Future<List<PendingNotificationRequest>> _safePendingRequests() async {
    try {
      return await _gateway.pendingNotificationRequests();
    } catch (_) {
      return const [];
    }
  }

  Set<int> _readTrackedIds() {
    final raw = _db.notificationMetaBox.get(HiveBoxes.scheduledIdsKey);
    if (raw is List) {
      return raw.whereType<int>().toSet();
    }
    return <int>{};
  }

  Future<void> _writeTrackedIds(Set<int> ids) async {
    await _db.notificationMetaBox.put(
      HiveBoxes.scheduledIdsKey,
      ids.toList()..sort(),
    );
  }

  Future<void> dispose() async {
    await _tapController.close();
  }
}
