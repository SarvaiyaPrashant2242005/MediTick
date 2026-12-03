import 'package:flutter/material.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/providers/app_state_providers.dart';

class AdherenceSummaryCard extends StatelessWidget {
  const AdherenceSummaryCard({
    super.key,
    required this.todayDoses,
    required this.stats,
  });

  final List<DoseRecord> todayDoses;
  final AdherenceStats stats;

  @override
  Widget build(BuildContext context) {
    final totalToday = todayDoses.length;
    final takenToday = todayDoses
        .where((d) => d.status == DoseStatus.taken)
        .length;
    final progress = totalToday == 0 ? 0.0 : takenToday / totalToday;
    final percent = (stats.adherenceRate * 100).round();

    return Semantics(
      container: true,
      label:
          'Today schedule summary: $takenToday of $totalToday doses taken, 30 day adherence $percent percent, ${stats.streakDays} day streak',
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [AppTheme.darkGreen, AppTheme.primaryGreen],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    "Today's Schedule",
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${stats.streakDays}d streak',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              totalToday == 0
                  ? 'No scheduled doses for today'
                  : '$takenToday of $totalToday doses taken today',
              style: const TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 8,
                backgroundColor: Colors.white.withValues(alpha: 0.25),
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _StatPill(label: '30d Adherence', value: '$percent%'),
                const SizedBox(width: 12),
                _StatPill(label: 'Taken', value: '${stats.takenCount}'),
                const SizedBox(width: 12),
                _StatPill(label: 'Skipped', value: '${stats.skippedCount}'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
