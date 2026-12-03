import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/core/widgets/meditick_brand_logo.dart';
import 'package:meditick/features/dashboard/widgets/adherence_summary_card.dart';
import 'package:meditick/features/dashboard/widgets/dose_card.dart';
import 'package:meditick/features/dashboard/widgets/sync_status_badge.dart';
import 'package:meditick/features/medicines/add_edit_medicine_screen.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/models/medicine_frequency.dart';
import 'package:meditick/providers/app_state_providers.dart';
import 'package:meditick/providers/auth_provider.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dosesAsync = ref.watch(allDosesProvider);
    final todayDoses = ref.watch(todayDosesProvider);
    final activeMeds = ref.watch(activeMedicinesProvider);
    final prnMeds = activeMeds
        .where((m) => m.frequency == MedicineFrequency.asNeeded)
        .toList();
    final stats = ref.watch(adherenceStatsProvider);
    final syncState = ref.watch(syncStateProvider).asData?.value;
    final permStatus = ref.watch(notificationPermissionProvider).asData?.value;
    final hasScheduledMeds = activeMeds.any(
      (m) => m.frequency != MedicineFrequency.asNeeded,
    );
    final authState = ref.watch(authControllerProvider);
    final controller = ref.read(mediTickControllerProvider);
    final localeTag = Localizations.maybeLocaleOf(context)?.toLanguageTag();
    final dateLabel = DateFormat.yMMMEd(localeTag).format(DateTime.now());
    final firstName = (authState.profile?.fullName ?? '')
        .trim()
        .split(' ')
        .first;
    final greetingSubtitle = authState.isGuest
        ? '$dateLabel · Guest Mode'
        : (firstName.isNotEmpty ? '$dateLabel · Hi, $firstName' : dateLabel);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const MediTickBrandLogo(size: 32, borderRadius: 9),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MediTick',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    greetingSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          SyncStatusBadge(
            onTap: () => ref.read(navigationTabProvider.notifier).setTab(3),
          ),
          IconButton(
            tooltip: 'Profile',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => context.push('/profile'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => controller.syncNow(),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (hasScheduledMeds &&
                      permStatus != null &&
                      (!permStatus.notificationsGranted ||
                          !permStatus.exactAlarmsGranted)) ...[
                    Builder(
                      builder: (context) {
                        final isDark =
                            Theme.of(context).brightness == Brightness.dark;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF3F1D20)
                                : Colors.red.shade50,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark
                                  ? Colors.red.shade800
                                  : Colors.red.shade200,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.notifications_off_outlined,
                                size: 20,
                                color: isDark
                                    ? Colors.red.shade200
                                    : Colors.red.shade800,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  !permStatus.notificationsGranted
                                      ? 'Notification permission is off — reminders will not appear.'
                                      : 'Exact alarms are restricted — reminders may arrive late.',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: isDark
                                        ? Colors.red.shade100
                                        : Colors.red.shade900,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: controller
                                    .requestLocalNotificationPermissions,
                                child: const Text('Enable'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  if (syncState?.syncError != null &&
                      !(syncState!.syncError!.toLowerCase().contains(
                        'offline',
                      ))) ...[
                    Builder(
                      builder: (context) {
                        final isDark =
                            Theme.of(context).brightness == Brightness.dark;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF3A2B12)
                                : Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark
                                  ? Colors.amber.shade800
                                  : Colors.amber.shade300,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.cloud_sync_outlined,
                                size: 20,
                                color: isDark
                                    ? Colors.amber.shade200
                                    : Colors.amber.shade900,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  syncState.syncError!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: isDark
                                        ? Colors.amber.shade100
                                        : Colors.amber.shade900,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    controller.syncNow(forceRetryFailed: true),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                  AdherenceSummaryCard(todayDoses: todayDoses, stats: stats),
                  const SizedBox(height: 20),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      const Text(
                        'Today’s Doses',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () => ref
                                .read(navigationTabProvider.notifier)
                                .setTab(2),
                            child: const Text('By Date'),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const AddEditMedicineScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Add Medicine'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (dosesAsync.isLoading && todayDoses.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    )
                  else if (todayDoses.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          children: [
                            Icon(
                              Icons.medication_liquid_outlined,
                              size: 40,
                              color: AppTheme.secondaryGreen,
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'No doses scheduled today',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Add a medicine to start offline-first reminders and dose tracking.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ]),
              ),
            ),
            if (!(dosesAsync.isLoading && todayDoses.isEmpty) &&
                todayDoses.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverList.builder(
                  itemCount: todayDoses.length,
                  itemBuilder: (context, index) {
                    final dose = todayDoses[index];
                    final allMeds =
                        ref.watch(medicinesProvider).asData?.value ??
                        activeMeds;
                    final medPhoto = allMeds
                        .where((m) => m.id == dose.medicineId)
                        .firstOrNull
                        ?.photoBase64;
                    return DoseCard(
                      dose: dose,
                      medicinePhotoBase64: medPhoto,
                      onMarkTaken: () =>
                          controller.markDoseStatus(dose.id, DoseStatus.taken),
                      onSkip: () => controller.markDoseStatus(
                        dose.id,
                        DoseStatus.skipped,
                      ),
                      onResetScheduled: () => controller.markDoseStatus(
                        dose.id,
                        DoseStatus.scheduled,
                      ),
                    );
                  },
                ),
              ),
            if (prnMeds.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    const Text(
                      'As-Needed Medicines',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: prnMeds.map((med) {
                        return ActionChip(
                          avatar: const Icon(
                            Icons.add_circle_outline,
                            size: 18,
                          ),
                          label: Text(
                            '${med.name} (${med.dosage} ${med.unit})',
                          ),
                          onPressed: () async {
                            await controller.logAsNeededDose(med);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Logged ${med.name} as taken'),
                                ),
                              );
                            }
                          },
                        );
                      }).toList(),
                    ),
                  ]),
                ),
              )
            else
              const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        ),
      ),
    );
  }
}
