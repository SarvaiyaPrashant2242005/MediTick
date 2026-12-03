import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:meditick/core/utils/time_format.dart';
import 'package:meditick/features/medicines/add_edit_medicine_screen.dart';
import 'package:meditick/features/medicines/widgets/medicine_photo_preview.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/medicine_frequency.dart';
import 'package:meditick/models/sync_status.dart';
import 'package:meditick/providers/app_state_providers.dart';

enum _MedicineFilter { all, active, paused }

class MedicinesScreen extends ConsumerStatefulWidget {
  const MedicinesScreen({super.key});

  @override
  ConsumerState<MedicinesScreen> createState() => _MedicinesScreenState();
}

class _MedicinesScreenState extends ConsumerState<MedicinesScreen> {
  _MedicineFilter _filter = _MedicineFilter.all;

  Future<void> _confirmDelete(BuildContext context, Medicine med) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Medicine?'),
        content: Text(
          'This removes "${med.name}" from active schedules and cancels future reminders. Historical dose logs are preserved.',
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
      await ref.read(mediTickControllerProvider).deleteMedicine(med.id);
    }
  }

  void _openEdit(Medicine med) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AddEditMedicineScreen(existing: med)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final medsAsync = ref.watch(medicinesProvider);
    final meds = medsAsync.asData?.value ?? const <Medicine>[];
    final todayDoses = ref.watch(todayDosesProvider);
    final controller = ref.read(mediTickControllerProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final activeCount = meds.where((m) => !m.isPaused).length;
    final pausedCount = meds.where((m) => m.isPaused).length;

    final filteredMeds = switch (_filter) {
      _MedicineFilter.all => meds,
      _MedicineFilter.active => meds.where((m) => !m.isPaused).toList(),
      _MedicineFilter.paused => meds.where((m) => m.isPaused).toList(),
    };

    return Scaffold(
      appBar: AppBar(title: const Text('My Medicines')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AddEditMedicineScreen()),
          );
        },
        icon: const Icon(Icons.add),
        label: const Text('Add Medicine'),
      ),
      body: medsAsync.isLoading && meds.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : meds.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.medication_outlined,
                      size: 56,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'No medicines added yet',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tap "Add Medicine" to add photos, 12-hour schedules, and offline reminders.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                  child: Row(
                    children: [
                      FilterChip(
                        label: Text('All (${meds.length})'),
                        selected: _filter == _MedicineFilter.all,
                        onSelected: (_) =>
                            setState(() => _filter = _MedicineFilter.all),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text('Active ($activeCount)'),
                        selected: _filter == _MedicineFilter.active,
                        onSelected: (_) =>
                            setState(() => _filter = _MedicineFilter.active),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: Text('Paused ($pausedCount)'),
                        selected: _filter == _MedicineFilter.paused,
                        onSelected: (_) =>
                            setState(() => _filter = _MedicineFilter.paused),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filteredMeds.isEmpty
                      ? Center(
                          child: Text(
                            _filter == _MedicineFilter.paused
                                ? 'No paused medicines.'
                                : 'No active medicines.',
                            style: TextStyle(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                          itemCount: filteredMeds.length,
                          itemBuilder: (context, index) {
                            final med = filteredMeds[index];
                            final nextScheduledDose = todayDoses
                                .where(
                                  (d) =>
                                      d.medicineId == med.id &&
                                      d.status == DoseStatus.scheduled,
                                )
                                .cast<DoseRecord?>()
                                .firstOrNull;
                            return _InteractiveMedicineCard(
                              med: med,
                              nextScheduledDose: nextScheduledDose,
                              isDark: isDark,
                              onTapCard: () => _openEdit(med),
                              onTogglePaused: (active) =>
                                  controller.setMedicinePaused(med.id, !active),
                              onTakeNextDose: nextScheduledDose == null
                                  ? null
                                  : () async {
                                      await controller.markDoseStatus(
                                        nextScheduledDose.id,
                                        DoseStatus.taken,
                                      );
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Marked ${med.name} as taken.',
                                            ),
                                          ),
                                        );
                                      }
                                    },
                              onLogAsNeeded:
                                  (!med.isPaused &&
                                      med.frequency ==
                                          MedicineFrequency.asNeeded)
                                  ? () async {
                                      await controller.logAsNeededDose(med);
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(
                                          context,
                                        ).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Logged ${med.name} dose.',
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  : null,
                              onDelete: () => _confirmDelete(context, med),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}

class _InteractiveMedicineCard extends StatelessWidget {
  const _InteractiveMedicineCard({
    required this.med,
    required this.nextScheduledDose,
    required this.isDark,
    required this.onTapCard,
    required this.onTogglePaused,
    required this.onDelete,
    this.onTakeNextDose,
    this.onLogAsNeeded,
  });

  final Medicine med;
  final DoseRecord? nextScheduledDose;
  final bool isDark;
  final VoidCallback onTapCard;
  final ValueChanged<bool> onTogglePaused;
  final VoidCallback? onTakeNextDose;
  final VoidCallback? onLogAsNeeded;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final accentColor = Color(med.colorValue);
    final syncLabel = switch (med.syncStatus) {
      SyncStatus.synced => 'Synced',
      SyncStatus.failed => 'Sync failed',
      _ => 'Pending sync',
    };
    final subtitleSummary =
        '${med.dosage} ${med.unit} · ${med.frequency.label}';
    final statusBadgeBg = med.isPaused
        ? (isDark ? const Color(0xFF27352E) : Colors.grey.shade200)
        : (isDark ? const Color(0xFF143824) : Colors.green.shade50);
    final statusBadgeFg = med.isPaused
        ? colorScheme.onSurfaceVariant
        : (isDark ? const Color(0xFF6EE7B7) : Colors.green.shade800);
    final instructionIcon = instructionVisualIcon(med.instructions);
    final takeColor = isDark
        ? const Color(0xFF22C55E)
        : const Color(0xFF15803D);
    final takeFg = isDark ? const Color(0xFF052E16) : Colors.white;

    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTapCard,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: med.isPaused
                    ? accentColor.withValues(alpha: 0.4)
                    : accentColor,
                width: 4,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(11, 10, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    MedicinePhotoAvatar(
                      medicineName: med.name,
                      accentColor: accentColor,
                      photoBase64: med.photoBase64,
                      fallbackIcon: medicineUnitIcon(med.unit),
                      subtitle: med.instructions?.trim().isNotEmpty == true
                          ? '$subtitleSummary · ${med.instructions}'
                          : subtitleSummary,
                      size: 48,
                      borderRadius: 12,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  med.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: med.isPaused
                                        ? colorScheme.onSurfaceVariant
                                        : colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: statusBadgeBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  med.isPaused ? 'Paused' : 'Active',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: statusBadgeFg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitleSummary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (med.instructions != null &&
                              med.instructions!.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Icon(
                                  instructionIcon ?? Icons.info_outline_rounded,
                                  size: 13,
                                  color: accentColor,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    med.instructions!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    Transform.scale(
                      scale: 0.85,
                      child: Switch(
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        value: !med.isPaused,
                        onChanged: onTogglePaused,
                      ),
                    ),
                  ],
                ),
                if (med.scheduleTimes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: med.scheduleTimes.map((t) {
                      final period = dayPeriodVisualForSchedule(t);
                      final tileBg = period.background(isDark);
                      final tileFg = period.foreground(isDark);
                      return InkWell(
                        onTap: onTapCard,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: med.isPaused
                                ? (isDark
                                      ? const Color(0xFF1D2822)
                                      : Colors.grey.shade100)
                                : tileBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: med.isPaused
                                  ? colorScheme.outlineVariant
                                  : tileFg.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                period.icon,
                                size: 14,
                                color: med.isPaused
                                    ? colorScheme.onSurfaceVariant
                                    : tileFg,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                period.label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: med.isPaused
                                      ? colorScheme.onSurfaceVariant
                                      : tileFg,
                                ),
                              ),
                              Text(
                                ' · ',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: med.isPaused
                                      ? colorScheme.onSurfaceVariant
                                      : tileFg,
                                ),
                              ),
                              Text(
                                formatScheduleTime12h(t),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: med.isPaused
                                      ? colorScheme.onSurfaceVariant
                                      : tileFg,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ] else if (med.frequency == MedicineFrequency.asNeeded) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.touch_app_rounded,
                        size: 14,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'As needed',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    if (onTakeNextDose != null &&
                        nextScheduledDose != null) ...[
                      FilledButton.icon(
                        onPressed: onTakeNextDose,
                        style: FilledButton.styleFrom(
                          backgroundColor: takeColor,
                          foregroundColor: takeFg,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: const Size(0, 32),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        icon: const Icon(Icons.check_circle_rounded, size: 15),
                        label: Text(
                          'Take ${DateFormat.jm().format(nextScheduledDose!.scheduledTime.toLocal())}',
                        ),
                      ),
                    ] else if (onLogAsNeeded != null) ...[
                      FilledButton.icon(
                        onPressed: onLogAsNeeded,
                        style: FilledButton.styleFrom(
                          backgroundColor: takeColor,
                          foregroundColor: takeFg,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: const Size(0, 32),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        icon: const Icon(Icons.check_circle_rounded, size: 15),
                        label: const Text('Log Dose'),
                      ),
                    ] else ...[
                      Icon(
                        med.syncStatus == SyncStatus.synced
                            ? Icons.cloud_done_outlined
                            : Icons.cloud_upload_outlined,
                        size: 13,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        med.isPaused ? 'Paused · $syncLabel' : syncLabel,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const Spacer(),
                    TextButton.icon(
                      onPressed: onTapCard,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        minimumSize: const Size(0, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 15),
                      label: const Text('Edit'),
                    ),
                    IconButton(
                      tooltip: 'Delete medicine',
                      visualDensity: VisualDensity.compact,
                      constraints: const BoxConstraints(
                        minWidth: 32,
                        minHeight: 32,
                      ),
                      padding: EdgeInsets.zero,
                      onPressed: onDelete,
                      icon: Icon(
                        Icons.delete_outline,
                        size: 19,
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
        ),
      ),
    );
  }
}
