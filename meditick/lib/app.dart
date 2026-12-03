import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meditick/core/constants/app_constants.dart';
import 'package:meditick/core/routing/app_router.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/providers/app_state_providers.dart';
import 'package:meditick/providers/auth_provider.dart';
import 'package:meditick/providers/service_providers.dart';
import 'package:meditick/services/firebase_messaging_service.dart';
import 'package:meditick/services/notification_service.dart';

class MediTickApp extends ConsumerStatefulWidget {
  const MediTickApp({super.key});

  @override
  ConsumerState<MediTickApp> createState() => _MediTickAppState();
}

class _MediTickAppState extends ConsumerState<MediTickApp> {
  StreamSubscription<NotificationNavigationEvent>? _localNotifSub;
  StreamSubscription<FcmNavigationEvent>? _fcmNavSub;

  @override
  void initState() {
    super.initState();
    final notifService = ref.read(notificationServiceProvider);
    final launchEvent = notifService.consumePendingLaunchEvent();
    if (launchEvent != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_handleNotificationRoute(launchEvent.payload.route));
      });
    }

    _localNotifSub = notifService.navigationEvents.listen((event) {
      unawaited(_handleNotificationRoute(event.payload.route));
    });

    final fcmService = ref.read(firebaseMessagingServiceProvider);
    _fcmNavSub = fcmService.navigationEvents.listen((event) {
      unawaited(_handleNotificationRoute(event.route));
    });
  }

  Future<void> _handleNotificationRoute(String? route) async {
    final authState = ref.read(authControllerProvider);
    if (!authState.isSignedIn) {
      await ref.read(authControllerProvider.notifier).continueAsGuest();
    }

    final tabNotifier = ref.read(navigationTabProvider.notifier);
    switch (route) {
      case '/medicines':
        tabNotifier.setTab(1);
      case '/history':
        tabNotifier.setTab(2);
      case '/settings':
        tabNotifier.setTab(3);
      case '/dashboard':
      default:
        tabNotifier.setTab(0);
    }

    ref.read(appRouterProvider).go(AppRoutes.home);
  }

  @override
  void dispose() {
    unawaited(_localNotifSub?.cancel());
    unawaited(_fcmNavSub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final overlay = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarColor: isDark
              ? AppTheme.darkBackground
              : AppTheme.background,
          systemNavigationBarIconBrightness: isDark
              ? Brightness.light
              : Brightness.dark,
        );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlay,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
