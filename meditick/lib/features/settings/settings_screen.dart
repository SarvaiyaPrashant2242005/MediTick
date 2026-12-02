import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:meditick/providers/app_state_providers.dart';
import 'package:meditick/services/connectivity_service.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _showAccountDialog(
    BuildContext context,
    WidgetRef ref, {
    required bool isLinking,
  }) async {
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isLinking ? 'Secure Account with Email' : 'Sign In with Email',
        ),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email'),
                validator: (v) => (v == null || !v.contains('@'))
                    ? 'Enter a valid email'
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: passCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
                validator: (v) =>
                    (v == null || v.length < 6) ? 'Minimum 6 characters' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final ctrl = ref.read(mediTickControllerProvider);
              try {
                if (isLinking) {
                  await ctrl.linkOrCreateEmailAccount(
                    emailCtrl.text,
                    passCtrl.text,
                  );
                } else {
                  await ctrl.signInWithEmail(emailCtrl.text, passCtrl.text);
                }
                if (ctx.mounted) Navigator.of(ctx).pop();
              } catch (e) {
                if (ctx.mounted) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    SnackBar(content: Text('Authentication failed: $e')),
                  );
                }
              }
            },
            child: Text(isLinking ? 'Link Account' : 'Sign In'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settingsAsync = ref.watch(settingsProvider);
    final settings = settingsAsync.asData?.value;
    final syncState = ref.watch(syncStateProvider).asData?.value;
    final pendingCount =
        ref.watch(pendingSyncCountProvider).asData?.value ?? 0;
    final lastSync = ref.watch(lastSyncTimeProvider);
    final conn =
        ref.watch(connectivityStatusProvider).asData?.value ??
        ConnectionStatus.unknown;
    final permStatus = ref.watch(notificationPermissionProvider).asData?.value;
    final messagingState = ref.watch(messagingStateProvider).asData?.value;
    final authUser = ref.watch(authUserProvider).asData?.value;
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
                            : Colors.teal,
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
                              : () => controller.syncNow(
                                  forceRetryFailed: true,
                                ),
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
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.verified_user_outlined),
                  title: Text(
                    authUser == null
                        ? 'Local-only (Offline Mode)'
                        : authUser.isAnonymous
                        ? 'Anonymous Cloud Profile'
                        : (authUser.email ?? 'Authenticated User'),
                  ),
                  subtitle: Text(
                    authUser == null
                        ? 'Sign in or sync online to create a private cloud profile.'
                        : 'UID: ${authUser.uid}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      if (authUser == null || authUser.isAnonymous)
                        OutlinedButton(
                          onPressed: () => _showAccountDialog(
                            context,
                            ref,
                            isLinking: true,
                          ),
                          child: const Text('Link Email'),
                        ),
                      OutlinedButton(
                        onPressed: () =>
                            _showAccountDialog(context, ref, isLinking: false),
                        child: const Text('Sign In'),
                      ),
                      if (authUser != null)
                        TextButton(
                          onPressed: controller.signOut,
                          child: const Text('Sign Out'),
                        ),
                    ],
                  ),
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
          color: Colors.teal.shade800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
