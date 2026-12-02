import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meditick/features/dashboard/dashboard_screen.dart';
import 'package:meditick/features/history/history_screen.dart';
import 'package:meditick/features/medicines/medicines_screen.dart';
import 'package:meditick/features/settings/settings_screen.dart';
import 'package:meditick/providers/app_state_providers.dart';
import 'package:meditick/providers/service_providers.dart';
import 'package:meditick/services/firebase_messaging_service.dart';
import 'package:meditick/services/notification_service.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver {
  StreamSubscription<NotificationNavigationEvent>? _localNavSub;
  StreamSubscription<FcmNavigationEvent>? _fcmNavSub;

  static const _screens = [
    DashboardScreen(),
    MedicinesScreen(),
    HistoryScreen(),
    SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final notifService = ref.read(notificationServiceProvider);
    final launchEvent = notifService.consumePendingLaunchEvent();
    if (launchEvent != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _routeTo(launchEvent.payload.route);
      });
    }

    _localNavSub = notifService.navigationEvents.listen((event) {
      _routeTo(event.payload.route);
    });

    final fcmService = ref.read(firebaseMessagingServiceProvider);
    _fcmNavSub = fcmService.navigationEvents.listen((event) {
      _routeTo(event.route);
    });
  }

  void _routeTo(String? route) {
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
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(notificationServiceProvider).reconcileReminders());
      unawaited(ref.read(syncServiceProvider).syncNow());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_localNavSub?.cancel());
    unawaited(_fcmNavSub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex = ref.watch(navigationTabProvider);

    return Scaffold(
      body: IndexedStack(index: currentIndex, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: (idx) =>
            ref.read(navigationTabProvider.notifier).setTab(idx),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.medication_outlined),
            selectedIcon: Icon(Icons.medication),
            label: 'Medicines',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: 'History',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
