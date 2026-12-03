import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/features/history/widgets/adherence_chart.dart';
import 'package:meditick/models/dose_status.dart';
import 'package:meditick/providers/app_state_providers.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  DoseStatus? _filter;

  @override
  Widget build(BuildContext context) {
    final allDoses = ref.watch(allDosesProvider).asData?.value ?? const [];
    final stats = ref.watch(adherenceStatsProvider);

    // Show past & acted doses in history (plus filtered status if selected).
    final now = DateTime.now();
    final historyDoses = allDoses.where((d) {
      if (_filter != null) return d.status == _filter;
      return d.status != DoseStatus.scheduled ||
          !d.scheduledTime.toLocal().isAfter(now);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('History & Analytics')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AdherenceChart(points: stats.last7Days),
          const SizedBox(height: 12),
          Row(
            children: [
              _MiniMetricCard(
                label: 'Adherence',
                value: '${(stats.adherenceRate * 100).round()}%',
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF4ADE80)
                    : AppTheme.primaryGreen,
              ),
              const SizedBox(width: 8),
              _MiniMetricCard(
                label: 'Taken',
                value: '${stats.takenCount}',
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.green.shade300
                    : Colors.green.shade700,
              ),
              const SizedBox(width: 8),
              _MiniMetricCard(
                label: 'Skipped',
                value: '${stats.skippedCount}',
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.orange.shade300
                    : Colors.orange.shade800,
              ),
            ],
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: const Text('All'),
                  selected: _filter == null,
                  onSelected: (_) => setState(() => _filter = null),
                ),
                const SizedBox(width: 8),
                ...DoseStatus.values.map(
                  (status) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(
                        status.name[0].toUpperCase() + status.name.substring(1),
                      ),
                      selected: _filter == status,
                      onSelected: (_) => setState(() => _filter = status),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (historyDoses.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'No dose history records match the current filter.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            ...historyDoses.map((dose) {
              final scheduledStr = DateFormat.yMMMd().add_jm().format(
                dose.scheduledTime.toLocal(),
              );
              final isDark = Theme.of(context).brightness == Brightness.dark;
              final (IconData icon, Color color) = switch (dose.status) {
                DoseStatus.taken => (
                  Icons.check_circle,
                  isDark ? Colors.green.shade300 : Colors.green.shade700,
                ),
                DoseStatus.skipped => (
                  Icons.fast_forward,
                  isDark ? Colors.orange.shade300 : Colors.orange.shade700,
                ),
                DoseStatus.missed => (
                  Icons.cancel,
                  isDark ? Colors.red.shade300 : Colors.red.shade700,
                ),
                DoseStatus.scheduled => (
                  Icons.schedule,
                  isDark ? const Color(0xFF4ADE80) : AppTheme.primaryGreen,
                ),
              };
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(icon, color: color),
                  title: Text(
                    dose.medicineName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text('${dose.dosage} · $scheduledStr'),
                  trailing: Text(
                    dose.status.name.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _MiniMetricCard extends StatelessWidget {
  const _MiniMetricCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
