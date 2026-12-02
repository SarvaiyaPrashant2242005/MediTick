import 'package:flutter/material.dart';
import 'package:meditick/core/theme/app_theme.dart';

class GuestUpgradeBanner extends StatelessWidget {
  const GuestUpgradeBanner({super.key, required this.onCreateAccount});

  final VoidCallback onCreateAccount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.lightGreen,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.primaryGreen.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.cloud_upload_outlined, color: AppTheme.primaryGreen),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Guest Account · Back up your data',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppTheme.darkGreen,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Create a free account to protect your medicines, schedules, and dose history across devices. Your existing data stays intact.',
            style: TextStyle(fontSize: 13, color: AppTheme.primaryText),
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
