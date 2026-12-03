import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meditick/app.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/providers/auth_provider.dart';
import 'package:meditick/providers/service_providers.dart';
import 'package:meditick/services/boot_recovery.dart' as boot;
import 'package:meditick/services/database_service.dart';

/// Exposed in root library so Android BootRecoveryReceiver resolves reliably.
@pragma('vm:entry-point')
Future<void> onBootReconcileEntrypoint() => boot.onBootReconcileEntrypoint();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1. Primary offline-first storage (Hive) opens before first frame, with
  // graceful startup recovery if local disk initialization fails.
  final databaseService = DatabaseService();
  try {
    await databaseService.init();
  } catch (e) {
    runApp(_StartupRecoveryApp(error: e.toString()));
    return;
  }

  _launchApp(databaseService);
}

void _launchApp(DatabaseService databaseService) {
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
    try {
      await container.read(timezoneServiceProvider).init();
      final notificationService = container.read(notificationServiceProvider);
      await notificationService.initialize(
        backgroundCallback: boot.onDidReceiveBackgroundNotificationResponse,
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
    } catch (_) {
      await container
          .read(authControllerProvider.notifier)
          .initializeSession(
            minimumSplashDuration: const Duration(milliseconds: 800),
          );
    }
  }());
}

class _StartupRecoveryApp extends StatelessWidget {
  const _StartupRecoveryApp({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 52,
                    color: AppTheme.errorRed,
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Unable to Open Local Storage',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'MediTick could not initialize its offline database ($error).',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppTheme.secondaryText),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () async {
                      final db = DatabaseService();
                      await db.init();
                      _launchApp(db);
                    },
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
