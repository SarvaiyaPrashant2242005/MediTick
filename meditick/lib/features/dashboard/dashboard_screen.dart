import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todayDoses = ref.watch(todayDosesProvider);
    final activeMeds = ref.watch(activeMedicinesProvider);
    final prnMeds = activeMeds
        .where((m) => m.frequency == MedicineFrequency.asNeeded)
        .toList();
    final stats = ref.watch(adherenceStatsProvider);
    final controller = ref.read(mediTickControllerProvider);
    final dateLabel = DateFormat.yMMMEd().format(DateTime.now());

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const MediTickBrandLogo(size: 32, borderRadius: 9),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'MediTick',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  dateLabel,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: SyncStatusBadge(
              onTap: () => ref.read(navigationTabProvider.notifier).setTab(3),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => controller.syncNow(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AdherenceSummaryCard(todayDoses: todayDoses, stats: stats),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Today’s Doses',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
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
            const SizedBox(height: 8),
            if (todayDoses.isEmpty)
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
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
              )
            else
              ...todayDoses.map(
                (dose) => DoseCard(
                  dose: dose,
                  onMarkTaken: () =>
                      controller.markDoseStatus(dose.id, DoseStatus.taken),
                  onSkip: () =>
                      controller.markDoseStatus(dose.id, DoseStatus.skipped),
                  onResetScheduled: () =>
                      controller.markDoseStatus(dose.id, DoseStatus.scheduled),
                ),
              ),
            if (prnMeds.isNotEmpty) ...[
              const SizedBox(height: 20),
              const Text(
                'As-Needed Medicines',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: prnMeds.map((med) {
                  return ActionChip(
                    avatar: const Icon(Icons.add_circle_outline, size: 18),
                    label: Text('${med.name} (${med.dosage} ${med.unit})'),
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
            ],
          ],
        ),
      ),
    );
  }
}
