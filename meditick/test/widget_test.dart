import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditick/app.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/features/dashboard/widgets/dose_card.dart';
import 'package:meditick/features/medicines/medicines_screen.dart';
import 'package:meditick/models/auth_state.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/user_profile.dart';
import 'package:meditick/providers/app_state_providers.dart';
import 'package:meditick/providers/auth_provider.dart';
import 'package:meditick/providers/service_providers.dart';
import 'package:meditick/services/connectivity_service.dart';
import 'package:meditick/services/database_service.dart';
import 'package:meditick/services/firebase_service.dart';
import 'package:meditick/services/notification_service.dart';
import 'package:meditick/services/timezone_service.dart';

class _NoopNotificationGateway extends Fake implements NotificationGateway {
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

class _FakeConnectivityService extends Fake implements ConnectivityService {
  @override
  ConnectionStatus get lastStatus => ConnectionStatus.offline;

  @override
  Future<ConnectionStatus> checkStatus() async => ConnectionStatus.offline;

  @override
  Stream<ConnectionStatus> watchStatus() =>
      Stream<ConnectionStatus>.value(ConnectionStatus.offline);
}

class _GuestReadyAuthController extends AuthController {
  @override
  AuthState build() {
    final now = DateTime.utc(2026, 12, 2);
    return AuthState(
      status: AuthStatus.guest,
      profile: UserProfile(
        uid: 'guest_widget_test',
        fullName: 'Guest User',
        isAnonymous: true,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }
}

void main() {
  late Directory tempDir;
  late DatabaseService db;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('meditick_widget_');
    db = DatabaseService();
    await db.init(inMemory: true);
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
    'MediTickApp renders Today, Medicines, History, and Settings tabs for guest session',
    timeout: const Timeout(Duration(seconds: 15)),
    (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseServiceProvider.overrideWithValue(db),
            timezoneServiceProvider.overrideWithValue(
              TimezoneService(timezoneNameLoader: () async => 'UTC'),
            ),
            firebaseServiceProvider.overrideWithValue(FirebaseService()),
            connectivityServiceProvider.overrideWithValue(
              _FakeConnectivityService(),
            ),
            authControllerProvider.overrideWith(_GuestReadyAuthController.new),
            notificationServiceProvider.overrideWith((ref) {
              return NotificationService(
                databaseService: db,
                timezoneService: ref.read(timezoneServiceProvider),
                medicineRepository: ref.read(medicineRepositoryProvider),
                doseRepository: ref.read(doseRepositoryProvider),
                settingsRepository: ref.read(settingsRepositoryProvider),
                gateway: _NoopNotificationGateway(),
              );
            }),
          ],
          child: const MediTickApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('MediTick'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Medicines'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'MedicinesScreen and DoseCard use high-contrast readable colors in dark mode',
    (WidgetTester tester) async {
      final now = DateTime.utc(2026, 12, 3, 8, 0);
      final activeMed = Medicine(
        id: 'med-1',
        name: 'Metformin',
        dosage: '500',
        unit: 'mg',
        scheduleTimes: const ['08:00', '20:00'],
        startDate: now,
        createdAt: now,
        updatedAt: now,
      );
      final pausedMed = Medicine(
        id: 'med-2',
        name: 'Vitamin D',
        dosage: '1000',
        unit: 'IU',
        scheduleTimes: const ['09:00'],
        isPaused: true,
        startDate: now,
        createdAt: now,
        updatedAt: now,
      );
      final sampleDose = DoseRecord(
        id: 'dose-1',
        medicineId: 'med-1',
        medicineName: 'Metformin',
        dosage: '500 mg',
        scheduledTime: now,
        status: DoseStatus.scheduled,
        createdAt: now,
        updatedAt: now,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseServiceProvider.overrideWithValue(db),
            medicinesProvider.overrideWith(
              (ref) => Stream.value([activeMed, pausedMed]),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.dark(),
            home: Column(
              children: [
                Expanded(child: const MedicinesScreen()),
                DoseCard(
                  dose: sampleDose,
                  onMarkTaken: () {},
                  onSkip: () {},
                  onResetScheduled: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final activeTitle = tester.widget<Text>(find.text('Metformin').first);
      expect(activeTitle.style?.color, AppTheme.darkPrimaryText);

      final pausedTitle = tester.widget<Text>(find.text('Vitamin D'));
      expect(
        pausedTitle.style?.color,
        isNot(anyOf(Colors.black, Colors.black87, Colors.grey)),
      );

      final subtitle = tester.widget<Text>(find.text('500 mg · Every day'));
      expect(subtitle.style?.color, isNot(Colors.grey.shade700));

      final doseSubtitle = tester.widget<Text>(find.text('500 mg'));
      expect(doseSubtitle.style?.color, isNot(Colors.grey.shade700));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );
}
