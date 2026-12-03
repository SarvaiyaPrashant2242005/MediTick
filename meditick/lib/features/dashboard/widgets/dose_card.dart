import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/core/utils/time_format.dart';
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
    final localTime = dose.scheduledTime.toLocal();
    final timeLabel = DateFormat.jm().format(localTime);
    final period = dayPeriodVisualForHour(localTime.hour);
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

    final periodBg = period.background(isDark);
    final periodFg = period.foreground(isDark);
    final takeBg = isDark ? const Color(0xFF22C55E) : const Color(0xFF15803D);
    final takeFg = isDark ? const Color(0xFF052E16) : Colors.white;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                MedicinePhotoAvatar(
                  medicineName: dose.medicineName,
                  accentColor: badgeFg,
                  photoBase64: medicinePhotoBase64,
                  subtitle: '${dose.dosage} · $timeLabel',
                  fallbackIcon: isTaken
                      ? Icons.check_circle_rounded
                      : isSkipped
                      ? Icons.fast_forward_rounded
                      : Icons.medication_rounded,
                  size: 60,
                  borderRadius: 15,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dose.medicineName,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dose.dosage,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: periodBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(period.icon, size: 15, color: periodFg),
                                const SizedBox(width: 5),
                                Text(
                                  '${period.label} · $timeLabel',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: periodFg,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              statusText,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: badgeFg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                if (isScheduled) ...[
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onMarkTaken,
                      style: FilledButton.styleFrom(
                        backgroundColor: takeBg,
                        foregroundColor: takeFg,
                        minimumSize: const Size(0, 42),
                      ),
                      icon: const Icon(Icons.check_circle_rounded, size: 19),
                      label: const Text('Take Now'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: onSkip,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Skip'),
                  ),
                ] else ...[
                  const Spacer(),
                  TextButton.icon(
                    onPressed: onResetScheduled,
                    icon: const Icon(Icons.undo_rounded, size: 18),
                    label: const Text('Undo'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
