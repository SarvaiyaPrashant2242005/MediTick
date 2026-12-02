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

  // 1. Primary offline-first storage (Hive) initializes first and never blocks on network.
  final databaseService = DatabaseService();
  await databaseService.init();

  final container = ProviderContainer(
    overrides: [databaseServiceProvider.overrideWithValue(databaseService)],
  );

  // 2. Timezone & local notification initialization + schedule reconciliation.
  await container.read(timezoneServiceProvider).init();
  final notificationService = container.read(notificationServiceProvider);
  await notificationService.initialize(
    backgroundCallback: onDidReceiveBackgroundNotificationResponse,
  );
  await notificationService.reconcileReminders();

  // 3. Firebase initialization (graceful when offline or unconfigured on desktop).
  final firebaseReady = await container
      .read(firebaseServiceProvider)
      .initialize();

  // 4. Restore Firebase auth / guest session and onboarding routing state.
  await container.read(authControllerProvider.notifier).initializeSession();

  // 5. Start connectivity-driven offline-first sync & FCM when Firebase is ready.
  final syncService = container.read(syncServiceProvider);
  syncService.startAutoSync();

  if (firebaseReady) {
    unawaited(() async {
      await container.read(firebaseMessagingServiceProvider).initialize();
      await container.read(syncServiceProvider).syncNow();
    }());
  }

  runApp(
    UncontrolledProviderScope(container: container, child: const MediTickApp()),
  );
}
