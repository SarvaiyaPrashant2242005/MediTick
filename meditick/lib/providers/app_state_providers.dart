import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meditick/models/app_settings.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/medicine_frequency.dart';
import 'package:meditick/providers/service_providers.dart';
import 'package:meditick/services/auth_service.dart';
import 'package:meditick/services/connectivity_service.dart';
import 'package:meditick/services/firebase_messaging_service.dart';
import 'package:meditick/services/notification_service.dart';
import 'package:meditick/services/sync_service.dart';

class DailyAdherencePoint {
  const DailyAdherencePoint({
    required this.day,
    required this.taken,
    required this.total,
  });

  final DateTime day;
  final int taken;
  final int total;

  double get rate => total == 0 ? 0.0 : taken / total;
}

class AdherenceStats {
  const AdherenceStats({
    required this.takenCount,
    required this.skippedCount,
    required this.missedCount,
    required this.scheduledDueCount,
    required this.adherenceRate,
    required this.streakDays,
    required this.last7Days,
  });

  final int takenCount;
  final int skippedCount;
  final int missedCount;
  final int scheduledDueCount;
  final double adherenceRate;
  final int streakDays;
  final List<DailyAdherencePoint> last7Days;

  int get totalActionable => takenCount + skippedCount + missedCount;
}

final navigationTabProvider = NotifierProvider<NavigationTabNotifier, int>(
  NavigationTabNotifier.new,
);

class NavigationTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setTab(int index) => state = index;
}

final themeModeProvider = NotifierProvider<ThemeModeNotifier, ThemeMode>(
  ThemeModeNotifier.new,
);

class ThemeModeNotifier extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final name = ref.read(settingsRepositoryProvider).themeModeName;
    return switch (name) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final modeName = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    await ref.read(settingsRepositoryProvider).setThemeModeName(modeName);
  }
}

final authUserProvider = StreamProvider<AuthUserInfo?>((ref) {
  return ref.watch(authServiceProvider).authStateChanges();
});

final connectivityStatusProvider = StreamProvider<ConnectionStatus>((ref) {
  return ref.watch(connectivityServiceProvider).watchStatus();
});

final syncStateProvider = StreamProvider<SyncState>((ref) {
  return ref.watch(syncServiceProvider).stateStream;
});

final pendingSyncCountProvider = StreamProvider<int>((ref) {
  return ref.watch(syncRepositoryProvider).watchPendingCount();
});

final lastSyncTimeProvider = Provider<DateTime?>((ref) {
  final syncAsync = ref.watch(syncStateProvider);
  return syncAsync.asData?.value.lastSyncTime ??
      ref.watch(settingsRepositoryProvider).getSettings().lastSyncTime;
});

final messagingStateProvider = StreamProvider<MessagingState>((ref) {
  return ref.watch(firebaseMessagingServiceProvider).stateStream;
});

final notificationPermissionProvider =
    FutureProvider<NotificationPermissionStatus>((ref) {
      return ref.watch(notificationServiceProvider).getPermissionStatus();
    });

final settingsProvider = StreamProvider<AppSettings>((ref) {
  return ref.watch(settingsRepositoryProvider).watchSettings();
});

final medicinesProvider = StreamProvider<List<Medicine>>((ref) {
  return ref.watch(medicineRepositoryProvider).watchMedicines();
});

final activeMedicinesProvider = Provider<List<Medicine>>((ref) {
  final meds = ref.watch(medicinesProvider).asData?.value ?? const [];
  return meds.where((m) => m.isActive).toList();
});

final allDosesProvider = StreamProvider<List<DoseRecord>>((ref) {
  return ref.watch(doseRepositoryProvider).watchDoses();
});

final todayDosesProvider = Provider<List<DoseRecord>>((ref) {
  final allDoses = ref.watch(allDosesProvider).asData?.value ?? const [];
  final now = DateTime.now();
  final startOfDay = DateTime(now.year, now.month, now.day);
  final endOfDay = startOfDay.add(const Duration(days: 1));

  final today = allDoses.where((dose) {
    final local = dose.scheduledTime.toLocal();
    return !local.isBefore(startOfDay) && local.isBefore(endOfDay);
  }).toList()..sort((a, b) => a.scheduledTime.compareTo(b.scheduledTime));
  return today;
});

final adherenceStatsProvider = Provider<AdherenceStats>((ref) {
  final doses = ref.watch(allDosesProvider).asData?.value ?? const [];
  final now = DateTime.now();
  final todayStart = DateTime(now.year, now.month, now.day);
  final thirtyDaysAgo = todayStart.subtract(const Duration(days: 29));

  var taken = 0;
  var skipped = 0;
  var missed = 0;
  var dueScheduled = 0;

  for (final dose in doses) {
    final local = dose.scheduledTime.toLocal();
    if (local.isBefore(thirtyDaysAgo)) continue;
    switch (dose.status) {
      case DoseStatus.taken:
        taken++;
      case DoseStatus.skipped:
        skipped++;
      case DoseStatus.missed:
        missed++;
      case DoseStatus.scheduled:
        if (!local.isAfter(now)) {
          dueScheduled++;
        }
    }
  }

  final denominator = taken + skipped + missed;
  final rate = denominator == 0 ? 0.0 : taken / denominator;

  final last7Days = <DailyAdherencePoint>[];
  for (var i = 6; i >= 0; i--) {
    final day = todayStart.subtract(Duration(days: i));
    final nextDay = day.add(const Duration(days: 1));
    var dayTaken = 0;
    var dayTotal = 0;

    for (final dose in doses) {
      final local = dose.scheduledTime.toLocal();
      if (!local.isBefore(day) && local.isBefore(nextDay)) {
        if (dose.status == DoseStatus.taken) {
          dayTaken++;
          dayTotal++;
        } else if (dose.status == DoseStatus.skipped ||
            dose.status == DoseStatus.missed ||
            (!local.isAfter(now) && dose.status == DoseStatus.scheduled)) {
          dayTotal++;
        }
      }
    }

    last7Days.add(
      DailyAdherencePoint(day: day, taken: dayTaken, total: dayTotal),
    );
  }

  var streak = 0;
  for (final point in last7Days.reversed) {
    if (point.total > 0 && point.taken == point.total) {
      streak++;
    } else if (point.total > 0) {
      break;
    }
  }

  return AdherenceStats(
    takenCount: taken,
    skippedCount: skipped,
    missedCount: missed,
    scheduledDueCount: dueScheduled,
    adherenceRate: rate,
    streakDays: streak,
    last7Days: last7Days,
  );
});

final mediTickControllerProvider = Provider<MediTickActionsController>((ref) {
  return MediTickActionsController(ref);
});

class MediTickActionsController {
  MediTickActionsController(this._ref);

  final Ref _ref;

  Future<Medicine> addMedicine({
    required String name,
    required String dosage,
    required String unit,
    String? instructions,
    required MedicineFrequency frequency,
    required List<String> scheduleTimes,
    required List<int> weekdays,
    required int intervalDays,
    required DateTime startDate,
    DateTime? endDate,
    int colorValue = 0xFF0D9488,
    String? photoBase64,
  }) async {
    final medicine = await _ref
        .read(medicineRepositoryProvider)
        .addMedicine(
          name: name,
          dosage: dosage,
          unit: unit,
          instructions: instructions,
          frequency: frequency,
          scheduleTimes: scheduleTimes,
          weekdays: weekdays,
          intervalDays: intervalDays,
          startDate: startDate,
          endDate: endDate,
          colorValue: colorValue,
          photoBase64: photoBase64,
        );
    await _ref.read(notificationServiceProvider).reconcileReminders();
    _triggerNonBlockingSync();
    return medicine;
  }

  Future<Medicine> updateMedicine(Medicine updated) async {
    final saved = await _ref
        .read(medicineRepositoryProvider)
        .updateMedicine(updated);
    await _ref
        .read(doseRepositoryProvider)
        .softDeleteFutureScheduledForMedicine(saved.id);
    await _ref.read(notificationServiceProvider).reconcileReminders();
    _triggerNonBlockingSync();
    return saved;
  }

  Future<void> setMedicinePaused(String medicineId, bool paused) async {
    await _ref.read(medicineRepositoryProvider).setPaused(medicineId, paused);
    if (paused) {
      await _ref
          .read(doseRepositoryProvider)
          .softDeleteFutureScheduledForMedicine(medicineId);
    }
    await _ref.read(notificationServiceProvider).reconcileReminders();
    _triggerNonBlockingSync();
  }

  Future<void> deleteMedicine(String medicineId) async {
    await _ref.read(medicineRepositoryProvider).softDeleteMedicine(medicineId);
    await _ref
        .read(doseRepositoryProvider)
        .softDeleteFutureScheduledForMedicine(medicineId);
    await _ref.read(notificationServiceProvider).reconcileReminders();
    _triggerNonBlockingSync();
  }

  Future<void> markDoseStatus(String doseId, DoseStatus status) async {
    await _ref
        .read(doseRepositoryProvider)
        .updateDoseStatus(doseId: doseId, status: status);
    await _ref.read(notificationServiceProvider).reconcileReminders();
    _triggerNonBlockingSync();
  }

  Future<void> logAsNeededDose(Medicine medicine) async {
    await _ref.read(doseRepositoryProvider).logAdHocDose(medicine: medicine);
    _triggerNonBlockingSync();
  }

  Future<void> updateLocalReminderPreferences({
    bool? localRemindersEnabled,
    bool? soundEnabled,
    bool? vibrationEnabled,
    bool? cloudSyncEnabled,
  }) async {
    await _ref
        .read(settingsRepositoryProvider)
        .updatePreferences(
          localRemindersEnabled: localRemindersEnabled,
          soundEnabled: soundEnabled,
          vibrationEnabled: vibrationEnabled,
          cloudSyncEnabled: cloudSyncEnabled,
        );

    final shouldForceReschedule =
        soundEnabled != null || vibrationEnabled != null;
    await _ref
        .read(notificationServiceProvider)
        .reconcileReminders(forceRescheduleAll: shouldForceReschedule);
    _triggerNonBlockingSync();
  }

  Future<void> setFcmEnabled(bool enabled) async {
    await _ref.read(firebaseMessagingServiceProvider).setFcmEnabled(enabled);
    _triggerNonBlockingSync();
  }

  Future<void> resetSettingsToDefaults() async {
    await _ref.read(settingsRepositoryProvider).resetPreferencesToDefaults();
    await _ref.read(themeModeProvider.notifier).setThemeMode(ThemeMode.light);
    await _ref
        .read(notificationServiceProvider)
        .reconcileReminders(forceRescheduleAll: true);
    _triggerNonBlockingSync();
  }

  Future<void> requestLocalNotificationPermissions() async {
    await _ref.read(notificationServiceProvider).requestPermissions();
    _ref.invalidate(notificationPermissionProvider);
  }

  Future<bool> scheduleTestReminder() {
    return _ref.read(notificationServiceProvider).scheduleTestReminder();
  }

  Future<void> requestFcmPermission() async {
    await _ref.read(firebaseMessagingServiceProvider).requestPermission();
    _ref.invalidate(notificationPermissionProvider);
  }

  Future<SyncResult> syncNow({bool forceRetryFailed = false}) {
    return _ref
        .read(syncServiceProvider)
        .syncNow(forceRetryFailed: forceRetryFailed);
  }

  void _triggerNonBlockingSync() {
    unawaited(_ref.read(syncServiceProvider).syncNow());
  }
}
