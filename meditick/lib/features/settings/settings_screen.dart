import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/features/auth/widgets/guest_upgrade_banner.dart';
import 'package:meditick/providers/app_state_providers.dart';
import 'package:meditick/providers/auth_provider.dart';
import 'package:meditick/services/connectivity_service.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out?'),
        content: const Text(
          'Your locally saved medicines and dose history stay preserved on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(authControllerProvider.notifier).signOut();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);
    final settings = settingsAsync.asData?.value;
    final syncState = ref.watch(syncStateProvider).asData?.value;
    final pendingCount = ref.watch(pendingSyncCountProvider).asData?.value ?? 0;
    final lastSync = ref.watch(lastSyncTimeProvider);
    final conn =
        ref.watch(connectivityStatusProvider).asData?.value ??
        ConnectionStatus.unknown;
    final permStatus = ref.watch(notificationPermissionProvider).asData?.value;
    final messagingState = ref.watch(messagingStateProvider).asData?.value;
    final authState = ref.watch(authControllerProvider);
    final controller = ref.read(mediTickControllerProvider);

    if (settings == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final lastSyncText = lastSync == null
        ? 'Never synced'
        : DateFormat.yMMMd().add_jm().format(lastSync.toLocal());

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _SectionHeader('Synchronization & Cloud Backup'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        syncState?.isSyncing == true
                            ? Icons.sync
                            : conn == ConnectionStatus.offline
                            ? Icons.cloud_off
                            : Icons.cloud_done_outlined,
                        color: conn == ConnectionStatus.offline
                            ? Colors.orange.shade800
                            : AppTheme.primaryGreen,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              syncState?.isSyncing == true
                                  ? 'Synchronizing...'
                                  : conn == ConnectionStatus.offline
                                  ? 'Offline (Hive primary active)'
                                  : 'Connection: ${conn.name}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              'Last sync: $lastSyncText · Pending: $pendingCount',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (syncState?.syncError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      syncState!.syncError!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.red.shade700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: syncState?.isSyncing == true
                              ? null
                              : () =>
                                    controller.syncNow(forceRetryFailed: true),
                          icon: const Icon(Icons.sync, size: 18),
                          label: const Text('Sync Now'),
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Cloud Sync'),
                    subtitle: const Text(
                      'Automatically back up medicines & doses when online',
                    ),
                    value: settings.cloudSyncEnabled,
                    onChanged: (v) => controller.updateLocalReminderPreferences(
                      cloudSyncEnabled: v,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _SectionHeader('Account'),
          if (authState.isGuest) ...[
            GuestUpgradeBanner(
              onCreateAccount: () => context.push('/register'),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('Guest Account'),
                subtitle: Text(
                  authState.isOfflineFallback
                      ? 'Offline guest session · Local storage active'
                      : 'UID: ${authState.uid ?? 'local'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton(
                  onPressed: () => context.push('/profile'),
                  child: const Text('Profile'),
                ),
              ),
            ),
          ] else
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.verified_user_rounded,
                      color: AppTheme.primaryGreen,
                    ),
                    title: Text(authState.profile?.fullName ?? 'MediTick User'),
                    subtitle: Text(
                      authState.profile?.email ??
                          authState.user?.email ??
                          'Authenticated Account',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: TextButton(
                      onPressed: () => context.push('/profile'),
                      child: const Text('Manage'),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.logout_rounded),
                    title: const Text('Sign Out'),
                    onTap: () => _confirmSignOut(context, ref),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          const _SectionHeader('Local Medicine Reminders'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Enable Local Reminders'),
                  subtitle: const Text(
                    'Works completely offline; disabling keeps schedules & history intact',
                  ),
                  value: settings.localRemindersEnabled,
                  onChanged: (v) => controller.updateLocalReminderPreferences(
                    localRemindersEnabled: v,
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Reminder Sound'),
                  value: settings.soundEnabled,
                  onChanged: settings.localRemindersEnabled
                      ? (v) => controller.updateLocalReminderPreferences(
                          soundEnabled: v,
                        )
                      : null,
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Vibration'),
                  value: settings.vibrationEnabled,
                  onChanged: settings.localRemindersEnabled
                      ? (v) => controller.updateLocalReminderPreferences(
                          vibrationEnabled: v,
                        )
                      : null,
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Permission Status'),
                  subtitle: Text(
                    permStatus == null
                        ? 'Checking...'
                        : 'Notifications: ${permStatus.notificationsGranted ? 'Granted' : 'Denied'} · '
                              'Exact Alarms: ${permStatus.exactAlarmsGranted ? 'Granted' : 'Fallback'}',
                  ),
                  trailing: TextButton(
                    onPressed: controller.requestLocalNotificationPermissions,
                    child: const Text('Grant'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const _SectionHeader('Remote Notifications (FCM)'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Enable Push Notifications (FCM)'),
                  subtitle: const Text(
                    'Remote cloud updates only. Turning this off never disables local medicine reminders.',
                  ),
                  value: settings.fcmEnabled,
                  onChanged: controller.setFcmEnabled,
                ),
                const Divider(height: 1),
                ListTile(
                  title: const Text('FCM Status'),
                  subtitle: Text(
                    'Permission: ${messagingState?.permissionStatus.name ?? 'unknown'} · '
                    'Token: ${settings.fcmToken != null ? 'Registered' : 'Not registered'}',
                  ),
                  trailing: TextButton(
                    onPressed: controller.requestFcmPermission,
                    child: const Text('Authorize'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppTheme.darkGreen,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
