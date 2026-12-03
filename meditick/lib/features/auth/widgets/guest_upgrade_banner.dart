import 'package:flutter/material.dart';
import 'package:meditick/core/theme/app_theme.dart';

class GuestUpgradeBanner extends StatelessWidget {
  const GuestUpgradeBanner({super.key, required this.onCreateAccount});

  final VoidCallback onCreateAccount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF133827) : AppTheme.lightGreen;
    final borderColor = isDark
        ? const Color(0xFF23533A)
        : AppTheme.primaryGreen.withValues(alpha: 0.25);
    final accentColor = isDark
        ? const Color(0xFF4ADE80)
        : AppTheme.primaryGreen;
    final titleColor = isDark ? AppTheme.darkPrimaryText : AppTheme.darkGreen;
    final bodyColor = isDark ? const Color(0xFFD1FAE5) : AppTheme.primaryText;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_upload_outlined, color: accentColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Guest Account · Back up your data',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: titleColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Create a free account to protect your medicines, schedules, and dose history across devices. Your existing data stays intact.',
            style: TextStyle(fontSize: 13, color: bodyColor),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: onCreateAccount,
            icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
            label: const Text('Create Free Account'),
          ),
        ],
      ),
    );
  }
}
