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
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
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
              size: 46,
              borderRadius: 12,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dose.medicineName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    dose.dosage,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: periodBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(period.icon, size: 13, color: periodFg),
                            const SizedBox(width: 4),
                            Text(
                              timeLabel,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: periodFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isScheduled)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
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
            const SizedBox(width: 6),
            if (isScheduled) ...[
              IconButton(
                tooltip: 'Skip dose',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: EdgeInsets.zero,
                onPressed: onSkip,
                icon: const Icon(Icons.close_rounded, size: 19),
              ),
              const SizedBox(width: 2),
              FilledButton.icon(
                onPressed: onMarkTaken,
                style: FilledButton.styleFrom(
                  backgroundColor: takeBg,
                  foregroundColor: takeFg,
                  visualDensity: VisualDensity.compact,
                  minimumSize: const Size(0, 34),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  textStyle: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(Icons.check_rounded, size: 16),
                label: const Text('Take'),
              ),
            ] else
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
                onPressed: onResetScheduled,
                child: const Text('Undo'),
              ),
          ],
        ),
      ),
    );
  }
}
