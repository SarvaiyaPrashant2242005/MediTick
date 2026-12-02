import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditick/app.dart';
import 'package:meditick/models/auth_state.dart';
import 'package:meditick/models/user_profile.dart';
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
    await db.init(testPath: tempDir.path);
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
}
