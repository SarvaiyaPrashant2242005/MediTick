import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/providers/app_state_providers.dart';
import 'package:meditick/services/connectivity_service.dart';

class SyncStatusBadge extends ConsumerWidget {
  const SyncStatusBadge({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncState = ref.watch(syncStateProvider).asData?.value;
    final pendingCount =
        ref.watch(pendingSyncCountProvider).asData?.value ??
        syncState?.pendingSyncCount ??
        0;
    final conn =
        ref.watch(connectivityStatusProvider).asData?.value ??
        syncState?.connectionStatus ??
        ConnectionStatus.unknown;

    final isSyncing = syncState?.isSyncing ?? false;
    final hasError = syncState?.syncError != null;

    final (IconData icon, Color bg, Color fg, String label) = switch ((
      isSyncing,
      conn == ConnectionStatus.offline,
      pendingCount > 0,
      hasError,
    )) {
      (true, _, _, _) => (
        Icons.sync,
        AppTheme.lightGreen,
        AppTheme.primaryGreen,
        'Syncing',
      ),
      (_, true, _, _) => (
        Icons.cloud_off_outlined,
        Colors.orange.shade50,
        Colors.orange.shade900,
        pendingCount > 0 ? 'Offline · $pendingCount' : 'Offline',
      ),
      (_, _, true, _) => (
        Icons.cloud_upload_outlined,
        Colors.amber.shade50,
        Colors.amber.shade900,
        '$pendingCount pending',
      ),
      (_, _, _, true) => (
        Icons.warning_amber_rounded,
        Colors.red.shade50,
        Colors.red.shade800,
        'Sync issue',
      ),
      _ => (
        Icons.cloud_done_outlined,
        Colors.green.shade50,
        Colors.green.shade800,
        'Synced',
      ),
    };

    return Semantics(
      button: true,
      label: 'Sync status: $label',
      child: InkWell(
        onTap: onTap ?? () => ref.read(mediTickControllerProvider).syncNow(),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: fg.withValues(alpha: 0.2)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
