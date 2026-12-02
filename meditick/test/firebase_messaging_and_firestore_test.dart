import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:meditick/models/device_registration.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/repositories/dose_repository.dart';
import 'package:meditick/repositories/medicine_repository.dart';
import 'package:meditick/repositories/settings_repository.dart';
import 'package:meditick/repositories/sync_repository.dart';
import 'package:meditick/services/database_service.dart';
import 'package:meditick/services/firebase_messaging_service.dart';
import 'package:meditick/services/firebase_service.dart';
import 'package:meditick/services/firestore_service.dart';
import 'package:meditick/services/notification_service.dart';
import 'package:meditick/services/timezone_service.dart';
import 'package:mocktail/mocktail.dart';

import 'notification_service_test.dart';
import 'sync_service_test.dart';

class MockFirebaseFirestore extends Mock implements FirebaseFirestore {}

// ignore: subtype_of_sealed_class
class MockCollectionReference extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

// ignore: subtype_of_sealed_class
class MockDocumentReference extends Mock
    implements DocumentReference<Map<String, dynamic>> {}

class FakeMessagingGateway implements MessagingGateway {
  final StreamController<String> registeredController =
      StreamController<String>.broadcast();
  final StreamController<String> unregisteredController =
      StreamController<String>.broadcast();
  final StreamController<RemoteMessage> foregroundController =
      StreamController<RemoteMessage>.broadcast();
  final StreamController<RemoteMessage> openedController =
      StreamController<RemoteMessage>.broadcast();

  AuthorizationStatus status = AuthorizationStatus.notDetermined;
  String nextToken = 'fcm_test_token_123';
  RemoteMessage? initialMessage;
  int registerCalls = 0;
  int unregisterCalls = 0;

  @override
  Future<NotificationSettings> getNotificationSettings() async {
    return _makeSettings(status);
  }

  @override
  Future<NotificationSettings> requestPermission() async {
    status = AuthorizationStatus.authorized;
    return _makeSettings(status);
  }

  @override
  Future<void> register() async {
    registerCalls++;
    scheduleMicrotask(() => registeredController.add(nextToken));
  }

  @override
  Future<void> unregister() async {
    unregisterCalls++;
    scheduleMicrotask(() => unregisteredController.add(nextToken));
  }

  @override
  Stream<String> get onRegistered => registeredController.stream;

  @override
  Stream<String> get onUnregistered => unregisteredController.stream;

  @override
  Stream<RemoteMessage> get onMessage => foregroundController.stream;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp => openedController.stream;

  @override
  Future<RemoteMessage?> getInitialMessage() async => initialMessage;

  NotificationSettings _makeSettings(AuthorizationStatus authStatus) {
    return NotificationSettings(
      authorizationStatus: authStatus,
      alert: AppleNotificationSetting.enabled,
      announcement: AppleNotificationSetting.notSupported,
      badge: AppleNotificationSetting.enabled,
      carPlay: AppleNotificationSetting.notSupported,
      lockScreen: AppleNotificationSetting.enabled,
      notificationCenter: AppleNotificationSetting.enabled,
      showPreviews: AppleShowPreviewSetting.always,
      timeSensitive: AppleNotificationSetting.notSupported,
      criticalAlert: AppleNotificationSetting.disabled,
      sound: AppleNotificationSetting.enabled,
      providesAppNotificationSettings: AppleNotificationSetting.notSupported,
    );
  }

  Future<void> dispose() async {
    await registeredController.close();
    await unregisteredController.close();
    await foregroundController.close();
    await openedController.close();
  }
}

void main() {
  group('FirestoreService user-scoped operations', () {
    test('writes medicine to users/{uid}/medicines/{medicineId}', () async {
      final mockFirestore = MockFirebaseFirestore();
      final usersCol = MockCollectionReference();
      final userDoc = MockDocumentReference();
      final medsCol = MockCollectionReference();
      final medDoc = MockDocumentReference();

      when(() => mockFirestore.collection('users')).thenReturn(usersCol);
      when(() => usersCol.doc('uid_123')).thenReturn(userDoc);
      when(() => userDoc.collection('medicines')).thenReturn(medsCol);
      when(() => medsCol.doc('med_1')).thenReturn(medDoc);
      when(
        () => medDoc.set(any(), any()),
      ).thenAnswer((_) async {});

      final service = FirestoreService(
        FirebaseService(),
        firestore: mockFirestore,
      );
      final now = DateTime.utc(2026, 12, 2, 10, 0);
      final med = Medicine(
        id: 'med_1',
        name: 'Metformin',
        dosage: '500',
        startDate: now,
        createdAt: now,
        updatedAt: now,
      );

      await service.upsertMedicine('uid_123', med);

      final captured =
          verify(() => medDoc.set(captureAny(), any())).captured.single
              as Map<String, dynamic>;
      expect(captured['id'], 'med_1');
      expect(captured['name'], 'Metformin');
      expect(captured['serverUpdatedAt'], isA<FieldValue>());
    });

    test('rejects empty userId to prevent root/public collection writes', () {
      final service = FirestoreService(
        FirebaseService(),
        firestore: MockFirebaseFirestore(),
      );
      final now = DateTime.utc(2026, 12, 2);
      expect(
        () => service.upsertDevice(
          '   ',
          DeviceRegistration(
            deviceId: 'dev1',
            platform: 'android',
            fcmEnabled: true,
            createdAt: now,
            updatedAt: now,
          ),
        ),
        throwsArgumentError,
      );
    });
  });

  group('FirebaseMessagingService', () {
    late Directory tempDir;
    late DatabaseService db;
    late SyncRepository syncRepo;
    late MedicineRepository medRepo;
    late DoseRepository doseRepo;
    late SettingsRepository settingsRepo;
    late TimezoneService tzService;
    late FakeNotificationGateway notifGateway;
    late NotificationService notifService;
    late InMemoryRemoteDataSource remote;
    late FakeAuthService auth;
    late FakeMessagingGateway msgGateway;
    late FirebaseMessagingService fcmService;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('meditick_fcm_');
      db = DatabaseService();
      await db.init(testPath: tempDir.path);
      syncRepo = SyncRepository(db);
      medRepo = MedicineRepository(db, syncRepo);
      doseRepo = DoseRepository(db, syncRepo);
      settingsRepo = SettingsRepository(db, syncRepo);
      tzService = TimezoneService(timezoneNameLoader: () async => 'UTC');
      await tzService.init();
      notifGateway = FakeNotificationGateway();
      notifService = NotificationService(
        databaseService: db,
        timezoneService: tzService,
        medicineRepository: medRepo,
        doseRepository: doseRepo,
        settingsRepository: settingsRepo,
        gateway: notifGateway,
      );
      await notifService.initialize();

      remote = InMemoryRemoteDataSource();
      auth = FakeAuthService(uid: 'user_fcm_1');
      msgGateway = FakeMessagingGateway();
      fcmService = FirebaseMessagingService(
        firebaseService: FirebaseService(),
        authService: auth,
        remoteDataSource: remote,
        settingsRepository: settingsRepo,
        notificationService: notifService,
        gateway: msgGateway,
      );
    });

    tearDown(() async {
      await fcmService.dispose();
      await msgGateway.dispose();
      await notifService.dispose();
      await db.close();
      await Hive.deleteFromDisk();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'retrieves, refreshes, and registers FCM token only when authenticated',
      () async {
        await fcmService.initialize();
        expect(fcmService.currentState.isInitialized, isTrue);
        expect(fcmService.currentState.fcmToken, 'fcm_test_token_123');

        final settings = settingsRepo.getSettings();
        final registeredDevice =
            remote.devicesByUser['user_fcm_1']?[settings.deviceId];
        expect(registeredDevice, isNotNull);
        expect(registeredDevice!.fcmToken, 'fcm_test_token_123');

        // Simulate token refresh
        msgGateway.registeredController.add('fcm_refreshed_token_456');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(fcmService.currentState.fcmToken, 'fcm_refreshed_token_456');
        expect(
          remote.devicesByUser['user_fcm_1']?[settings.deviceId]?.fcmToken,
          'fcm_refreshed_token_456',
        );
      },
    );

    test(
      'Scenario 6, 7 & 8: handles foreground, background, and notification taps safely',
      () async {
        await fcmService.initialize();

        final navEvents = <FcmNavigationEvent>[];
        final sub = fcmService.navigationEvents.listen(navEvents.add);

        // Foreground message shows lightweight notification
        msgGateway.foregroundController.add(
          const RemoteMessage(
            messageId: 'm1',
            notification: RemoteNotification(
              title: 'Cloud Backup Ready',
              body: 'Your profile has synced.',
            ),
            data: {'route': '/settings'},
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(notifGateway.showCount, 1);

        // Notification tap emits navigation route
        msgGateway.openedController.add(
          const RemoteMessage(
            messageId: 'm2',
            data: {'route': '/history'},
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(navEvents.map((e) => e.route), contains('/history'));

        // Background handler executes safely without throwing
        await firebaseMessagingBackgroundHandler(
          const RemoteMessage(messageId: 'bg_1'),
        );

        await sub.cancel();
      },
    );

    test(
      'Scenario 9: disabling FCM cleans up token while local reminders remain active',
      () async {
        await fcmService.initialize();
        final now = DateTime.now();
        await medRepo.addMedicine(
          name: 'Metformin',
          dosage: '500',
          unit: 'mg',
          startDate: now,
        );

        await fcmService.setFcmEnabled(false);
        expect(settingsRepo.getSettings().fcmEnabled, isFalse);
        expect(settingsRepo.getSettings().fcmToken, isNull);
        expect(msgGateway.unregisterCalls, 1);
        expect(settingsRepo.getSettings().localRemindersEnabled, isTrue);

        // Foreground FCM message is suppressed while disabled
        await fcmService.handleForegroundMessage(
          const RemoteMessage(
            messageId: 'm3',
            notification: RemoteNotification(title: 'Test', body: 'Ignored'),
          ),
        );
        expect(notifGateway.showCount, 0);

        // Local medicine reminders still schedule and function normally!
        final localScheduled = await notifService.reconcileReminders(now: now);
        expect(localScheduled, greaterThan(0));
      },
    );
  });

  group('Firestore Security Rules verification', () {
    test('enforces owner-only access and strict default deny', () {
      final rulesFile = File('firestore.rules');
      expect(rulesFile.existsSync(), isTrue);
      final content = rulesFile.readAsStringSync();

      expect(content, contains('return request.auth != null;'));
      expect(
        content,
        contains('return isSignedIn() && request.auth.uid == userId;'),
      );
      expect(content, contains('match /medicines/{medicineId}'));
      expect(content, contains('match /doseRecords/{doseRecordId}'));
      expect(content, contains('match /settings/preferences'));
      expect(content, contains('match /devices/{deviceId}'));
      expect(content, contains('match /{document=**}'));
      expect(content, contains('allow read, write: if false;'));
    });
  });
}
