import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/dose_status.dart';

class DoseCard extends StatelessWidget {
  const DoseCard({
    super.key,
    required this.dose,
    required this.onMarkTaken,
    required this.onSkip,
    required this.onResetScheduled,
  });

  final DoseRecord dose;
  final VoidCallback onMarkTaken;
  final VoidCallback onSkip;
  final VoidCallback onResetScheduled;

  @override
  Widget build(BuildContext context) {
    final timeLabel = DateFormat.jm().format(dose.scheduledTime.toLocal());
    final isScheduled = dose.status == DoseStatus.scheduled;
    final isTaken = dose.status == DoseStatus.taken;
    final isSkipped = dose.status == DoseStatus.skipped;

    final (
      Color badgeBg,
      Color badgeFg,
      String statusText,
    ) = switch (dose.status) {
      DoseStatus.taken => (
        Colors.green.shade50,
        Colors.green.shade800,
        'Taken',
      ),
      DoseStatus.skipped => (
        Colors.grey.shade200,
        Colors.grey.shade800,
        'Skipped',
      ),
      DoseStatus.missed => (Colors.red.shade50, Colors.red.shade800, 'Missed'),
      DoseStatus.scheduled => (
        AppTheme.lightGreen,
        AppTheme.primaryGreen,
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
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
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
