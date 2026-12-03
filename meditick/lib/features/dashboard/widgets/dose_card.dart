import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/features/medicines/widgets/medicine_photo_preview.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/dose_status.dart';

class DoseCard extends StatelessWidget {
  const DoseCard({
    super.key,
    required this.dose,
    required this.onMarkTaken,
    required this.onSkip,
    required this.onResetScheduled,
    this.medicinePhotoBase64,
  });

  final DoseRecord dose;
  final VoidCallback onMarkTaken;
  final VoidCallback onSkip;
  final VoidCallback onResetScheduled;
  final String? medicinePhotoBase64;

  @override
  Widget build(BuildContext context) {
    final timeLabel = DateFormat.jm().format(dose.scheduledTime.toLocal());
    final isScheduled = dose.status == DoseStatus.scheduled;
    final isTaken = dose.status == DoseStatus.taken;
    final isSkipped = dose.status == DoseStatus.skipped;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    final (
      Color badgeBg,
      Color badgeFg,
      String statusText,
    ) = switch (dose.status) {
      DoseStatus.taken => (
        isDark ? const Color(0xFF143824) : Colors.green.shade50,
        isDark ? const Color(0xFF6EE7B7) : Colors.green.shade800,
        'Taken',
      ),
      DoseStatus.skipped => (
        isDark ? const Color(0xFF27352E) : Colors.grey.shade200,
        isDark ? const Color(0xFFD1D5DB) : Colors.grey.shade800,
        'Skipped',
      ),
      DoseStatus.missed => (
        isDark ? const Color(0xFF3F1D20) : Colors.red.shade50,
        isDark ? const Color(0xFFFCA5A5) : Colors.red.shade800,
        'Missed',
      ),
      DoseStatus.scheduled => (
        isDark ? const Color(0xFF133827) : AppTheme.lightGreen,
        isDark ? const Color(0xFF4ADE80) : AppTheme.primaryGreen,
        'Scheduled',
      ),
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 52,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Icon(
                    isTaken
                        ? Icons.check_circle
                        : isSkipped
                        ? Icons.fast_forward
                        : Icons.medication_outlined,
                    color: badgeFg,
                    size: 20,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    timeLabel,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: badgeFg,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (decodeMedicinePhoto(medicinePhotoBase64) != null) ...[
              MedicinePhotoAvatar(
                medicineName: dose.medicineName,
                accentColor: badgeFg,
                photoBase64: medicinePhotoBase64,
                subtitle: '${dose.dosage} · $timeLabel',
                size: 46,
                borderRadius: 12,
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dose.medicineName,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dose.dosage,
                    style: TextStyle(
                      fontSize: 13,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: badgeFg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (isScheduled) ...[
              IconButton(
                tooltip: 'Skip dose',
                onPressed: onSkip,
                icon: const Icon(Icons.close_rounded),
              ),
              FilledButton.tonalIcon(
                onPressed: onMarkTaken,
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Take'),
              ),
            ] else
              TextButton(
                onPressed: onResetScheduled,
                child: const Text('Undo'),
              ),
          ],
        ),
      ),
    );
  }
}
