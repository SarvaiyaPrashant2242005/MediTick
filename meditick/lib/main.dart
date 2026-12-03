import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meditick/app.dart';
import 'package:meditick/providers/auth_provider.dart';
import 'package:meditick/providers/service_providers.dart';
import 'package:meditick/services/boot_recovery.dart';
import 'package:meditick/services/database_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Primary offline-first storage (Hive) opens before first frame.
  final databaseService = DatabaseService();
  await databaseService.init();

  final container = ProviderContainer(
    overrides: [databaseServiceProvider.overrideWithValue(databaseService)],
  );

  // 2. Render SplashScreen immediately without blocking frame 1 on timezone/Firebase init.
  runApp(
    UncontrolledProviderScope(container: container, child: const MediTickApp()),
  );

  // 3. Initialize timezone, notifications, Firebase, auth session, sync, and FCM
  // while the animated SplashScreen is visible.
  unawaited(() async {
    await container.read(timezoneServiceProvider).init();
    final notificationService = container.read(notificationServiceProvider);
    await notificationService.initialize(
      backgroundCallback: onDidReceiveBackgroundNotificationResponse,
    );
    await notificationService.reconcileReminders();

    final firebaseReady = await container
        .read(firebaseServiceProvider)
        .initialize();

    await container
        .read(authControllerProvider.notifier)
        .initializeSession(
          minimumSplashDuration: const Duration(milliseconds: 1400),
        );

    final syncService = container.read(syncServiceProvider);
    syncService.startAutoSync();

    if (firebaseReady) {
      await container.read(firebaseMessagingServiceProvider).initialize();
      await syncService.syncNow();
    }
  }());
}
