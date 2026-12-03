import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

Uint8List? decodeMedicinePhoto(String? photoBase64) {
  if (photoBase64 == null || photoBase64.isEmpty) return null;
  try {
    return base64Decode(photoBase64);
  } catch (_) {
    return null;
  }
}

Future<void> showMedicinePhotoDialog(
  BuildContext context, {
  required String medicineName,
  required Uint8List bytes,
  String? subtitle,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(20),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBar(
            automaticallyImplyLeading: false,
            title: Text(
              medicineName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.of(ctx).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: Image.memory(bytes, fit: BoxFit.contain),
          ),
          if (subtitle != null && subtitle.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Text(
                subtitle,
                style: TextStyle(
                  fontSize: 13.5,
                  color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class MedicinePhotoAvatar extends StatelessWidget {
  const MedicinePhotoAvatar({
    super.key,
    required this.medicineName,
    required this.accentColor,
    this.photoBase64,
    this.subtitle,
    this.fallbackIcon = Icons.medication_rounded,
    this.size = 52,
    this.borderRadius = 14,
  });

  final String medicineName;
  final Color accentColor;
  final String? photoBase64;
  final String? subtitle;
  final IconData fallbackIcon;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final bytes = decodeMedicinePhoto(photoBase64);
    if (bytes == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(borderRadius),
          border: Border.all(color: accentColor.withValues(alpha: 0.45)),
        ),
        child: Icon(fallbackIcon, color: accentColor, size: size * 0.52),
      );
    }

    return Semantics(
      button: true,
      label: 'View photo for $medicineName',
      child: InkWell(
        onTap: () => showMedicinePhotoDialog(
          context,
          medicineName: medicineName,
          bytes: bytes,
          subtitle: subtitle,
        ),
        borderRadius: BorderRadius.circular(borderRadius),
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(borderRadius),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.65),
              width: 1.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(bytes, fit: BoxFit.cover),
              Positioned(
                right: 3,
                bottom: 3,
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.zoom_in_rounded,
                    size: 12,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
