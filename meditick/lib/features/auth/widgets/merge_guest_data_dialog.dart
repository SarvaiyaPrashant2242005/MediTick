import 'package:flutter/material.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/providers/auth_provider.dart';

class MergeGuestDataDialog extends StatelessWidget {
  const MergeGuestDataDialog({super.key, required this.snapshot});

  final GuestDataSnapshot snapshot;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(
        Icons.merge_type_rounded,
        color: AppTheme.primaryGreen,
        size: 32,
      ),
      title: const Text('Merge Guest Data?'),
      content: Text(
        'You have ${snapshot.medicines.length} medicine(s) and ${snapshot.doses.length} dose record(s) created while using MediTick as a guest.\n\n'
        'Would you like to merge them into your registered account? Existing cloud records are kept safely and conflicts follow latest-edit priority.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Keep Cloud Only'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Merge Guest Data'),
        ),
      ],
    );
  }
}
