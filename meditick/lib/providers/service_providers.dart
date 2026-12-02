import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meditick/repositories/dose_repository.dart';
import 'package:meditick/repositories/medicine_repository.dart';
import 'package:meditick/repositories/settings_repository.dart';
import 'package:meditick/repositories/sync_repository.dart';
import 'package:meditick/services/auth_service.dart';
import 'package:meditick/services/connectivity_service.dart';
import 'package:meditick/services/database_service.dart';
import 'package:meditick/services/firebase_messaging_service.dart';
import 'package:meditick/services/firebase_service.dart';
import 'package:meditick/services/firestore_service.dart';
import 'package:meditick/services/notification_service.dart';
import 'package:meditick/services/sync_service.dart';
import 'package:meditick/services/timezone_service.dart';

final databaseServiceProvider = Provider<DatabaseService>((ref) {
  throw UnimplementedError('DatabaseService must be overridden in main()');
});

final timezoneServiceProvider = Provider<TimezoneService>((ref) {
  return TimezoneService();
});

final firebaseServiceProvider = Provider<FirebaseService>((ref) {
  return FirebaseService();
});

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(ref.watch(firebaseServiceProvider));
});

final remoteDataSourceProvider = Provider<RemoteDataSource>((ref) {
  return FirestoreService(ref.watch(firebaseServiceProvider));
});

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  return ConnectivityService();
});

final syncRepositoryProvider = Provider<SyncRepository>((ref) {
  return SyncRepository(ref.watch(databaseServiceProvider));
});

final medicineRepositoryProvider = Provider<MedicineRepository>((ref) {
  return MedicineRepository(
    ref.watch(databaseServiceProvider),
    ref.watch(syncRepositoryProvider),
  );
});

final doseRepositoryProvider = Provider<DoseRepository>((ref) {
  return DoseRepository(
    ref.watch(databaseServiceProvider),
    ref.watch(syncRepositoryProvider),
  );
});

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(
    ref.watch(databaseServiceProvider),
    ref.watch(syncRepositoryProvider),
  );
});

final Provider<NotificationService> notificationServiceProvider =
    Provider<NotificationService>((ref) {
      late final NotificationService service;
      service = NotificationService(
        databaseService: ref.watch(databaseServiceProvider),
        timezoneService: ref.watch(timezoneServiceProvider),
        medicineRepository: ref.watch(medicineRepositoryProvider),
        doseRepository: ref.watch(doseRepositoryProvider),
        settingsRepository: ref.watch(settingsRepositoryProvider),
        onExplicitDoseAction: (doseId, status) async {
          await ref
              .read(doseRepositoryProvider)
              .updateDoseStatus(doseId: doseId, status: status);
          await service.reconcileReminders();
          unawaited(ref.read(syncServiceProvider).syncNow());
        },
      );
      ref.onDispose(() => unawaited(service.dispose()));
      return service;
    });

final Provider<SyncService> syncServiceProvider = Provider<SyncService>((ref) {
  final service = SyncService(
    medicineRepository: ref.watch(medicineRepositoryProvider),
    doseRepository: ref.watch(doseRepositoryProvider),
    settingsRepository: ref.watch(settingsRepositoryProvider),
    syncRepository: ref.watch(syncRepositoryProvider),
    remoteDataSource: ref.watch(remoteDataSourceProvider),
    authService: ref.watch(authServiceProvider),
    connectivityService: ref.watch(connectivityServiceProvider),
    onRemoteDataApplied: () async {
      await ref
          .read(notificationServiceProvider)
          .reconcileReminders(forceRescheduleAll: true);
    },
  );
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

final firebaseMessagingServiceProvider = Provider<FirebaseMessagingService>((
  ref,
) {
  final service = FirebaseMessagingService(
    firebaseService: ref.watch(firebaseServiceProvider),
    authService: ref.watch(authServiceProvider),
    remoteDataSource: ref.watch(remoteDataSourceProvider),
    settingsRepository: ref.watch(settingsRepositoryProvider),
    notificationService: ref.watch(notificationServiceProvider),
    onRemoteSyncRequested: () async {
      await ref.read(syncServiceProvider).syncNow();
    },
  );
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});
