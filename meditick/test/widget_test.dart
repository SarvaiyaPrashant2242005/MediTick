import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:meditick/app.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/core/utils/time_format.dart';
import 'package:meditick/features/dashboard/widgets/dose_card.dart';
import 'package:meditick/features/medicines/add_edit_medicine_screen.dart';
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

  test('formatScheduleTime12h converts 24h HH:mm strings to 12h format', () {
    expect(formatScheduleTime12h('00:00'), '12:00 AM');
    expect(formatScheduleTime12h('08:00'), '8:00 AM');
    expect(formatScheduleTime12h('12:30'), '12:30 PM');
    expect(formatScheduleTime12h('20:15'), '8:15 PM');
  });

  testWidgets(
    'MedicinesScreen renders 12h times, filter chips, and photo preview dialog',
    (WidgetTester tester) async {
      final now = DateTime.utc(2026, 12, 3, 8, 0);
      final validPngB64 = base64Encode([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x48,
        0x44,
        0x52,
        0x00,
        0x00,
        0x00,
        0x01,
        0x00,
        0x00,
        0x00,
        0x01,
        0x08,
        0x06,
        0x00,
        0x00,
        0x00,
        0x1F,
        0x15,
        0xC4,
        0x89,
        0x00,
        0x00,
        0x00,
        0x0A,
        0x49,
        0x44,
        0x41,
        0x54,
        0x78,
        0x9C,
        0x63,
        0x00,
        0x01,
        0x00,
        0x00,
        0x05,
        0x00,
        0x01,
        0x0D,
        0x0A,
        0x2D,
        0xB4,
        0x00,
        0x00,
        0x00,
        0x00,
        0x49,
        0x45,
        0x4E,
        0x44,
        0xAE,
        0x42,
        0x60,
        0x82,
      ]);

      final activeMed = Medicine(
        id: 'med-1',
        name: 'Metformin',
        dosage: '500',
        unit: 'mg',
        scheduleTimes: const ['08:00', '20:00'],
        photoBase64: validPngB64,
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
            home: const MedicinesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('8:00 AM'), findsOneWidget);
      expect(find.text('8:00 PM'), findsOneWidget);
      expect(find.text('9:00 AM'), findsOneWidget);
      expect(find.text('Morning'), findsNWidgets(2));
      expect(find.text('Evening'), findsOneWidget);
      expect(find.byIcon(Icons.wb_sunny_rounded), findsNWidgets(2));
      expect(find.byIcon(Icons.wb_twilight_rounded), findsOneWidget);
      expect(find.text('All (2)'), findsOneWidget);
      expect(find.text('Active (1)'), findsOneWidget);
      expect(find.text('Paused (1)'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('View photo for Metformin'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Paused (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Metformin'), findsNothing);
      expect(find.text('Vitamin D'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'AddEditMedicineScreen has no forced 8:00 AM default, supports Camera/Gallery photo, and lets users remove times',
    (WidgetTester tester) async {
      final samplePng = [
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x00,
        0x00,
        0x00,
        0x0D,
        0x49,
        0x48,
        0x44,
        0x52,
        0x00,
        0x00,
        0x00,
        0x01,
        0x00,
        0x00,
        0x00,
        0x01,
        0x08,
        0x06,
        0x00,
        0x00,
        0x00,
        0x1F,
        0x15,
        0xC4,
        0x89,
        0x00,
        0x00,
        0x00,
        0x0A,
        0x49,
        0x44,
        0x41,
        0x54,
        0x78,
        0x9C,
        0x63,
        0x00,
        0x01,
        0x00,
        0x00,
        0x05,
        0x00,
        0x01,
        0x0D,
        0x0A,
        0x2D,
        0xB4,
        0x00,
        0x00,
        0x00,
        0x00,
        0x49,
        0x45,
        0x4E,
        0x44,
        0xAE,
        0x42,
        0x60,
        0x82,
      ];

      ImageSource? capturedSource;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseServiceProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: AddEditMedicineScreen(
              onPickMedicineImage: (source) async {
                capturedSource = source;
                return PickedMedicinePhoto(
                  fileName: 'pill.png',
                  bytes: Uint8List.fromList(samplePng),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('No times set yet'), findsOneWidget);
      expect(find.byType(InputChip), findsNothing);

      await tester.ensureVisible(find.text('Camera'));
      await tester.tap(find.text('Camera'));
      await tester.pumpAndSettle();
      expect(capturedSource, ImageSource.camera);
      expect(find.text('Remove'), findsOneWidget);

      await tester.ensureVisible(find.text('1:00 PM'));
      await tester.tap(find.text('1:00 PM'));
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsOneWidget);

      await tester.ensureVisible(find.byType(InputChip));
      await tester.tap(
        find
            .descendant(of: find.byType(InputChip), matching: find.byType(Icon))
            .last,
      );
      await tester.pumpAndSettle();
      expect(find.byType(InputChip), findsNothing);
      expect(find.textContaining('No times set yet'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    },
  );
}
