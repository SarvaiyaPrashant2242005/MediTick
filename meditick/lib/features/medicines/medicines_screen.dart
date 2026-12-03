import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/features/medicines/add_edit_medicine_screen.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/sync_status.dart';
import 'package:meditick/providers/app_state_providers.dart';

class MedicinesScreen extends ConsumerWidget {
  const MedicinesScreen({super.key});

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Medicine medicine,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${medicine.name}?'),
        content: const Text(
          'Future reminders for this medicine will stop, while your historical dose records will remain preserved in History.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(mediTickControllerProvider).deleteMedicine(medicine.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final medsAsync = ref.watch(medicinesProvider);
    final meds = medsAsync.asData?.value ?? const [];
    final controller = ref.read(mediTickControllerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Medicines')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AddEditMedicineScreen()),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Medicine'),
      ),
      body: meds.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.medication_outlined,
                      size: 56,
                      color: AppTheme.secondaryGreen,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No medicines added yet',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tap "Add Medicine" to configure schedules and offline reminders.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
              itemCount: meds.length,
              itemBuilder: (context, index) {
                final med = meds[index];
                final theme = Theme.of(context);
                final colorScheme = theme.colorScheme;
                final isDark = theme.brightness == Brightness.dark;
                final syncLabel = switch (med.syncStatus) {
                  SyncStatus.synced => 'Synced',
                  SyncStatus.failed => 'Sync failed',
                  _ => 'Pending sync',
                };

                return Card(
                  margin: const EdgeInsets.only(bottom: 12),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: Color(med.colorValue),
                              radius: 18,
                              child: const Icon(
                                Icons.medication,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    med.name,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: med.isPaused
                                          ? colorScheme.onSurfaceVariant
                                          : colorScheme.onSurface,
                                    ),
                                  ),
                                  Text(
                                    '${med.dosage} ${med.unit} · ${med.frequency.label}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: !med.isPaused,
                              onChanged: (active) =>
                                  controller.setMedicinePaused(med.id, !active),
                            ),
                          ],
                        ),
                        if (med.scheduleTimes.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            children: med.scheduleTimes
                                .map(
                                  (t) => Chip(
                                    label: Text(t),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              med.isPaused ? 'Paused · $syncLabel' : syncLabel,
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const Spacer(),
                            TextButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        AddEditMedicineScreen(existing: med),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Edit'),
                            ),
                            IconButton(
                              tooltip: 'Delete medicine',
                              onPressed: () =>
                                  _confirmDelete(context, ref, med),
                              icon: Icon(
                                Icons.delete_outline,
                                color: isDark
                                    ? Colors.red.shade300
                                    : Colors.red.shade600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
