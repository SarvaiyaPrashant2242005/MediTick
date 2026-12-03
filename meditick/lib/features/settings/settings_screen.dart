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

  Future<void> _confirmResetSettings(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Settings?'),
        content: const Text(
          'This restores reminders, sound, vibration, cloud sync, and light theme to their default values without deleting your medicines.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(mediTickControllerProvider).resetSettingsToDefaults();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Settings restored to defaults.')),
        );
      }
    }
  }

  Future<void> _requestLocalPermissionsWithGuidance(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final controller = ref.read(mediTickControllerProvider);
    await controller.requestLocalNotificationPermissions();
    final updated = await ref.refresh(notificationPermissionProvider.future);
    if (context.mounted && !updated.notificationsGranted) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Enable Notifications in System Settings'),
          content: const Text(
            'Notification permissions are currently blocked or denied by the system. Open your device Settings > Apps > MediTick > Notifications to enable medicine reminders.',
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Got It'),
            ),
          ],
        ),
      );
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
    final themeMode = ref.watch(themeModeProvider);
    final controller = ref.read(mediTickControllerProvider);

    if (settings == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final localeTag = Localizations.maybeLocaleOf(context)?.toLanguageTag();
    final lastSyncText = lastSync == null
        ? 'Not synced yet'
        : DateFormat.yMMMd(localeTag).add_jm().format(lastSync.toLocal());
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final accentGreen = isDark
        ? const Color(0xFF4ADE80)
        : AppTheme.primaryGreen;

    final syncTitle = syncState?.isSyncing == true
        ? 'Synchronizing...'
        : conn == ConnectionStatus.offline
        ? 'Offline mode'
        : pendingCount > 0
        ? '$pendingCount changes pending'
        : 'All data backed up';

    final permSummary = permStatus == null
        ? 'Checking permissions...'
        : (permStatus.notificationsGranted && permStatus.exactAlarmsGranted)
        ? 'Notifications & exact alarms enabled'
        : !permStatus.notificationsGranted
        ? 'Notifications are disabled'
        : 'Exact alarms use standard timing';

    final pushAuthorized =
        messagingState?.permissionStatus.name.toLowerCase() == 'authorized';

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          const _SectionHeader('Account'),
          if (authState.isGuest) ...[
            GuestUpgradeBanner(
              onCreateAccount: () => context.push('/register'),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: isDark
                      ? const Color(0xFF1F3027)
                      : AppTheme.lightGreen,
                  child: Icon(Icons.person_outline_rounded, color: accentGreen),
                ),
                title: const Text('Guest Account'),
                subtitle: Text(
                  authState.isOfflineFallback
                      ? 'Saved locally on this device'
                      : 'Local session active',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: TextButton.icon(
                  onPressed: () => context.push('/profile'),
                  icon: const Icon(Icons.chevron_right_rounded, size: 18),
                  iconAlignment: IconAlignment.end,
                  label: const Text('Profile'),
                ),
              ),
            ),
          ] else
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: CircleAvatar(
                      backgroundColor: isDark
                          ? const Color(0xFF1F3027)
                          : AppTheme.lightGreen,
                      child: Icon(
                        Icons.verified_user_rounded,
                        color: accentGreen,
                      ),
                    ),
                    title: Text(
                      authState.profile?.fullName ?? 'MediTick User',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      authState.profile?.email ??
                          authState.user?.email ??
                          'Signed in',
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
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    onTap: () => _confirmSignOut(context, ref),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 20),
          const _SectionHeader('Appearance'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'App Theme',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode_outlined),
                        label: Text('Light'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode_outlined),
                        label: Text('Dark'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.brightness_auto_outlined),
                        label: Text('Auto'),
                      ),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (modes) {
                      ref
                          .read(themeModeProvider.notifier)
                          .setThemeMode(modes.first);
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const _SectionHeader('Medicine Reminders'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(
                    Icons.notifications_active_outlined,
                    color: accentGreen,
                  ),
                  title: const Text('Medicine Reminders'),
                  subtitle: const Text(
                    'Offline alerts work even without internet',
                  ),
                  value: settings.localRemindersEnabled,
                  onChanged: (v) => controller.updateLocalReminderPreferences(
                    localRemindersEnabled: v,
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.volume_up_outlined),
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
                  secondary: const Icon(Icons.vibration_rounded),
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
                  leading: const Icon(Icons.verified_outlined),
                  title: const Text('Permissions'),
                  subtitle: Text(permSummary),
                  trailing:
                      permStatus != null &&
                          permStatus.notificationsGranted &&
                          permStatus.exactAlarmsGranted
                      ? Icon(Icons.check_circle, color: accentGreen, size: 20)
                      : TextButton(
                          onPressed: () => _requestLocalPermissionsWithGuidance(
                            context,
                            ref,
                          ),
                          child: const Text('Grant'),
                        ),
                  onTap: () =>
                      _requestLocalPermissionsWithGuidance(context, ref),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Test Reminder (5s)'),
                  subtitle: const Text(
                    'Verify Mark Taken, Snooze, and Skip alerts',
                  ),
                  trailing: TextButton(
                    onPressed: settings.localRemindersEnabled
                        ? () async {
                            final ok = await controller.scheduleTestReminder();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'Test reminder scheduled — wait 5 seconds.'
                                        : 'Unable to schedule test reminder. Check permissions.',
                                  ),
                                ),
                              );
                            }
                          }
                        : null,
                    child: const Text('Send'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _SectionHeader('Backup & Cloud'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    syncState?.isSyncing == true
                        ? Icons.sync
                        : conn == ConnectionStatus.offline
                        ? Icons.cloud_off_outlined
                        : Icons.cloud_done_outlined,
                    color: conn == ConnectionStatus.offline
                        ? (isDark
                              ? Colors.orange.shade300
                              : Colors.orange.shade800)
                        : accentGreen,
                  ),
                  title: Text(
                    syncTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'Last sync: $lastSyncText',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: FilledButton.tonal(
                    onPressed: syncState?.isSyncing == true
                        ? null
                        : () => controller.syncNow(forceRetryFailed: true),
                    child: const Text('Sync Now'),
                  ),
                ),
                if (syncState?.syncError != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        syncState!.syncError!,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark
                              ? Colors.red.shade300
                              : Colors.red.shade700,
                        ),
                      ),
                    ),
                  ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.cloud_sync_outlined),
                  title: const Text('Automatic Cloud Sync'),
                  subtitle: const Text('Back up changes whenever online'),
                  value: settings.cloudSyncEnabled,
                  onChanged: (v) => controller.updateLocalReminderPreferences(
                    cloudSyncEnabled: v,
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.campaign_outlined),
                  title: const Text('Cloud Push Alerts'),
                  subtitle: Text(
                    pushAuthorized
                        ? 'Authorized for cloud updates'
                        : 'Optional cloud notifications (local alerts stay active)',
                  ),
                  value: settings.fcmEnabled,
                  onChanged: (v) async {
                    await controller.setFcmEnabled(v);
                    if (v && !pushAuthorized) {
                      await controller.requestFcmPermission();
                    }
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const _SectionHeader('Preferences'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.restore_rounded),
              title: const Text('Reset Settings'),
              subtitle: const Text(
                'Restore default reminder, sync, and theme preferences',
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant,
              ),
              onTap: () => _confirmResetSettings(context, ref),
            ),
          ),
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
          color: Theme.of(context).colorScheme.primary,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}
