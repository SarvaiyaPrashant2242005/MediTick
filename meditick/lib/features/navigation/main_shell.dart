import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meditick/features/auth/widgets/merge_guest_data_dialog.dart';
import 'package:meditick/features/dashboard/dashboard_screen.dart';
import 'package:meditick/features/history/history_screen.dart';
import 'package:meditick/features/medicines/medicines_screen.dart';
import 'package:meditick/features/settings/settings_screen.dart';
import 'package:meditick/models/auth_state.dart';
import 'package:meditick/providers/app_state_providers.dart';
import 'package:meditick/providers/auth_provider.dart';
import 'package:meditick/providers/service_providers.dart';

class MainShell extends ConsumerStatefulWidget {
  const MainShell({super.key});

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell>
    with WidgetsBindingObserver {
  bool _mergeDialogOpen = false;
  ProviderSubscription<AuthState>? _authListenSub;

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

    _authListenSub = ref.listenManual<AuthState>(authControllerProvider, (
      previous,
      next,
    ) {
      if (next.pendingGuestMerge && !_mergeDialogOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_promptGuestMerge());
        });
      }
    }, fireImmediately: true);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_ensureNotificationPermissionsOnFirstLaunch());
    });
  }

  Future<void> _ensureNotificationPermissionsOnFirstLaunch() async {
    if (!mounted) return;
    try {
      final settingsRepo = ref.read(settingsRepositoryProvider);
      if (settingsRepo.wasNotificationPrompted) return;
      await settingsRepo.setNotificationPrompted(true);

      final notifService = ref.read(notificationServiceProvider);
      final status = await notifService.getPermissionStatus();
      if (!status.notificationsGranted || !status.exactAlarmsGranted) {
        await notifService.requestPermissions(
          requestExactAlarms: !status.exactAlarmsGranted,
        );
        ref.invalidate(notificationPermissionProvider);
      }
    } catch (_) {}
  }

  Future<void> _promptGuestMerge() async {
    if (!mounted || _mergeDialogOpen) return;
    final authCtrl = ref.read(authControllerProvider.notifier);
    final snapshot = authCtrl.pendingGuestSnapshot;
    if (snapshot == null || snapshot.isEmpty) {
      await authCtrl.resolvePendingGuestMerge(merge: false);
      return;
    }

    _mergeDialogOpen = true;
    try {
      final shouldMerge = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => MergeGuestDataDialog(snapshot: snapshot),
      );
      await authCtrl.resolvePendingGuestMerge(merge: shouldMerge ?? false);
    } finally {
      _mergeDialogOpen = false;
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
    _authListenSub?.close();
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
