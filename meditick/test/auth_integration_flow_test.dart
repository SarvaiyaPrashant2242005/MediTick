import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditick/app.dart';
import 'package:meditick/core/routing/app_router.dart';
import 'package:meditick/models/auth_state.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/sync_status.dart';
import 'package:meditick/providers/auth_provider.dart';
import 'package:meditick/providers/service_providers.dart';
import 'package:meditick/services/connectivity_service.dart';
import 'package:meditick/services/database_service.dart';
import 'package:meditick/services/firebase_service.dart';
import 'package:meditick/services/notification_service.dart';
import 'package:meditick/services/timezone_service.dart';

import 'auth_service_test.dart';
import 'sync_service_test.dart';

class _NoopNotifGateway extends Fake implements NotificationGateway {
  @override
  Future<bool?> initialize({
    required settings,
    onDidReceiveNotificationResponse,
    onDidReceiveBackgroundNotificationResponse,
  }) async => true;

  @override
  Future<void> createAndroidChannel(channel) async {}

  @override
  Future<bool?> areNotificationsEnabled() async => true;

  @override
  Future<bool?> canScheduleExactNotifications() async => true;

  @override
  Future<List<PendingNotificationRequest>>
  pendingNotificationRequests() async => [];

  @override
  Future<void> cancel({required int id}) async {}
}

void main() {
  late Directory tempDir;
  late DatabaseService db;
  late StatefulFakeAuthService fakeAuth;
  late InMemoryRemoteDataSource remote;
  late MutableConnectivityService connectivity;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('meditick_auth_int_');
    db = DatabaseService();
    await db.init(testPath: tempDir.path);
    fakeAuth = StatefulFakeAuthService();
    remote = InMemoryRemoteDataSource();
    connectivity = MutableConnectivityService(status: ConnectionStatus.online);
  });

  tearDown(() async {
    debugPrint('TEARDOWN 1: connectivity.dispose');
    await connectivity.dispose();
    debugPrint('TEARDOWN 2: db.close (${db.isInitialized})');
    if (db.isInitialized) {
      await db.close();
    }
    debugPrint('TEARDOWN 3: delete tempDir');
    try {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    } catch (_) {}
    debugPrint('TEARDOWN 4: done');
  });

  ProviderContainer createContainer(DatabaseService activeDb) {
    return ProviderContainer(
      overrides: [
        databaseServiceProvider.overrideWithValue(activeDb),
        timezoneServiceProvider.overrideWithValue(
          TimezoneService(timezoneNameLoader: () async => 'UTC'),
        ),
        firebaseServiceProvider.overrideWithValue(FirebaseService()),
        authServiceProvider.overrideWithValue(fakeAuth),
        remoteDataSourceProvider.overrideWithValue(remote),
        connectivityServiceProvider.overrideWithValue(connectivity),
        notificationServiceProvider.overrideWith((ref) {
          return NotificationService(
            databaseService: activeDb,
            timezoneService: ref.read(timezoneServiceProvider),
            medicineRepository: ref.read(medicineRepositoryProvider),
            doseRepository: ref.read(doseRepositoryProvider),
            settingsRepository: ref.read(settingsRepositoryProvider),
            gateway: _NoopNotifGateway(),
          );
        }),
      ],
    );
  }

  testWidgets(
    'Scenario 1: Fresh install -> Onboarding Skip -> Continue as Guest -> Dashboard',
    timeout: const Timeout(Duration(seconds: 20)),
    (tester) async {
      debugPrint('S1 step 1');
      final container = createContainer(db);
      await tester.runAsync(
        () =>
            container.read(authControllerProvider.notifier).initializeSession(),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MediTickApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      debugPrint('S1 step 2: onboarding');
      // Fresh install starts at Onboarding
      expect(find.text('Your Health Routine, Simplified.'), findsOneWidget);

      // Tap Skip -> Welcome
      await tester.tap(find.text('Skip'));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      debugPrint('S1 step 3: welcome');
      expect(find.text('Welcome to MediTick'), findsOneWidget);

      // Scroll to & tap Continue as Guest -> Dashboard
      final guestBtn = find.text('Continue as Guest');
      await tester.ensureVisible(guestBtn);
      await tester.pump();
      await tester.tap(guestBtn);
      for (
        var i = 0;
        i < 40 &&
            container.read(authControllerProvider).status != AuthStatus.guest;
        i++
      ) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
      }
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      debugPrint('S1 step 4: dashboard');
      expect(container.read(authControllerProvider).status, AuthStatus.guest);
      expect(find.text('Today'), findsOneWidget);

      debugPrint('S1 step 5: drain background sync');
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (!container.read(syncServiceProvider).currentState.isSyncing) {
          break;
        }
      }
      debugPrint('S1 step 6: unmount');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 50));
      debugPrint('S1 step 7: dispose');
      container.dispose();
      await tester.pump(const Duration(milliseconds: 50));
      debugPrint('S1 step 7b: runAsync db.close');
      await tester.runAsync(() => db.close());
      debugPrint('S1 step 8: test body done');
    },
  );

  test(
    'Scenarios 2, 3, 4, 5, 6, 7, 8, 9: Restart persistence, Registration, Guest Upgrade, Existing Login Sync, Merge, and Account Deletion',
    () async {
      // Scenario 3: Guest -> Add medicine -> Restart app -> Medicine remains
      final c1 = createContainer(db);
      final auth1 = c1.read(authControllerProvider.notifier);
      await auth1.initializeSession();
      await auth1.continueAsGuest();
      final persistedMed = await c1
          .read(medicineRepositoryProvider)
          .addMedicine(
            name: 'GuestAspirin',
            dosage: '81',
            unit: 'mg',
            startDate: DateTime(2026, 12, 2),
          );
      await Future<void>.delayed(const Duration(milliseconds: 25));
      c1.dispose();
      await db.close();

      await db.init(testPath: tempDir.path);
      final c2 = createContainer(db);
      await c2.read(authControllerProvider.notifier).initializeSession();
      expect(c2.read(authControllerProvider).status, AuthStatus.guest);
      expect(
        c2.read(medicineRepositoryProvider).getById(persistedMed.id)?.name,
        'GuestAspirin',
      );
      await Future<void>.delayed(const Duration(milliseconds: 25));
      c2.dispose();

      // Scenario 5 & 6: Pre-populate remote cloud medicine for existing@meditick.app
      final existingUid = 'reg_${'existing@meditick.app'.hashCode.abs()}';
      final now = DateTime.utc(2026, 12, 2, 10, 0);
      remote.medicinesByUser[existingUid] = {
        'cloud_med_1': Medicine(
          id: 'cloud_med_1',
          name: 'CloudMetformin',
          dosage: '500',
          startDate: now,
          syncStatus: SyncStatus.synced,
          createdAt: now,
          updatedAt: now,
        ),
      };

      final container = createContainer(db);
      final authCtrl = container.read(authControllerProvider.notifier);
      await authCtrl.initializeSession();

      // Scenario 8: Offline guest usage -> restore internet -> sync
      connectivity.setStatus(ConnectionStatus.offline);
      fakeAuth.failOffline = true;
      await authCtrl.continueAsGuest();
      expect(container.read(authControllerProvider).status, AuthStatus.guest);
      expect(container.read(authControllerProvider).isOfflineFallback, isTrue);

      final guestMed = await container
          .read(medicineRepositoryProvider)
          .addMedicine(
            name: 'OfflineGuestMed',
            dosage: '250',
            unit: 'mg',
            startDate: now,
          );

      // Restore internet -> anonymous auth + sync succeeds
      fakeAuth.failOffline = false;
      connectivity.setStatus(ConnectionStatus.online);
      await container.read(syncServiceProvider).syncNow();
      expect(
        remote.medicinesByUser['guest_uid_1']?[guestMed.id]?.name,
        'OfflineGuestMed',
      );

      // Scenario 7: Guest registers with already-registered email -> guest data preserved,
      // login offers controlled merge, cloud medicine syncs!
      await authCtrl.initializeSession();
      final dupOk = await authCtrl.registerWithEmail(
        fullName: 'Existing User',
        email: 'existing@meditick.app',
        password: 'Password1',
      );
      expect(dupOk, isFalse);
      expect(
        container.read(medicineRepositoryProvider).getById(guestMed.id),
        isNotNull,
      );

      final loginOk = await authCtrl.signInWithEmail(
        email: 'existing@meditick.app',
        password: 'Password1',
        preserveGuestForMerge: true,
      );
      expect(loginOk, isTrue);
      expect(container.read(authControllerProvider).pendingGuestMerge, isTrue);
      expect(
        container.read(medicineRepositoryProvider).getById('cloud_med_1')?.name,
        'CloudMetformin',
      );

      await authCtrl.resolvePendingGuestMerge(merge: true);
      expect(
        container.read(medicineRepositoryProvider).getById(guestMed.id)?.name,
        'OfflineGuestMed',
      );
      expect(
        container.read(medicineRepositoryProvider).getById('cloud_med_1')?.name,
        'CloudMetformin',
      );

      // Scenario 6: Logout -> login again -> session restored
      await authCtrl.signOut();
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );
      await authCtrl.signInWithEmail(
        email: 'existing@meditick.app',
        password: 'Password1',
      );
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.authenticated,
      );

      // Scenario 9: Account deletion cleans up cloud and local data
      final deleted = await authCtrl.deleteAccount(password: 'Password1');
      expect(deleted, isTrue);
      expect(
        container.read(authControllerProvider).status,
        AuthStatus.unauthenticated,
      );
      expect(remote.medicinesByUser[existingUid], isNull);
      expect(
        container.read(medicineRepositoryProvider).getAllMedicines(),
        isEmpty,
      );

      // Verify router points logged-out returning user to /welcome
      expect(
        evaluateAuthRedirect(
          location: AppRoutes.splash,
          authStatus: AuthStatus.unauthenticated,
          onboardingCompleted: true,
        ),
        AppRoutes.welcome,
      );

      await Future<void>.delayed(const Duration(milliseconds: 25));
      container.dispose();
    },
  );
}
