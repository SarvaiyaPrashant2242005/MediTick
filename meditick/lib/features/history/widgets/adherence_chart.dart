import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/providers/app_state_providers.dart';

class AdherenceChart extends StatelessWidget {
  const AdherenceChart({super.key, required this.points});

  final List<DailyAdherencePoint> points;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Last 7 Days Adherence',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 140,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: points.map((p) {
                  final dayLabel = DateFormat.E().format(p.day);
                  final heightFactor = p.total == 0
                      ? 0.08
                      : p.rate.clamp(0.1, 1.0);
                  final barColor = p.total == 0
                      ? (isDark ? AppTheme.darkBorder : Colors.grey.shade200)
                      : p.rate >= 0.8
                      ? AppTheme.primaryGreen
                      : p.rate >= 0.5
                      ? AppTheme.warningAmber
                      : AppTheme.errorRed;

                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            p.total == 0 ? '-' : '${(p.rate * 100).round()}%',
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: heightFactor,
                                widthFactor: 0.6,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: barColor,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            dayLabel,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
