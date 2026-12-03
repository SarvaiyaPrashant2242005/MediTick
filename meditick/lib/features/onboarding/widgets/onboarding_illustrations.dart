import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:meditick/core/theme/app_theme.dart';

class FloatingPillBackdrop extends StatelessWidget {
  const FloatingPillBackdrop({
    super.key,
    required this.animation,
    required this.child,
  });

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = reduceMotion ? 0.0 : animation.value * 2 * math.pi;
        return Stack(
          alignment: Alignment.center,
          children: [
            Transform.translate(
              offset: Offset(math.sin(t) * 10, math.cos(t) * 8),
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  color: AppTheme.lightGreen.withValues(alpha: 0.75),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Transform.translate(
              offset: Offset(-54 + math.cos(t) * 8, -76 + math.sin(t) * 6),
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: AppTheme.secondaryGreen.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Transform.translate(
              offset: Offset(74 + math.sin(t) * 6, 70 + math.cos(t) * 6),
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: AppTheme.primaryGreen.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
            child,
          ],
        );
      },
    );
  }
}

/// Screen 1 Illustration: Floating medicine cards & animated pill badge.
class OrganizedMedicinesIllustration extends StatelessWidget {
  const OrganizedMedicinesIllustration({super.key, required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return FloatingPillBackdrop(
      animation: animation,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final wave = reduceMotion
              ? 0.0
              : math.sin(animation.value * 2 * math.pi);
          return SizedBox(
            width: 260,
            height: 230,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.translate(
                  offset: Offset(-18, -32 + wave * 5),
                  child: _MedicinePreviewCard(
                    title: 'Metformin',
                    subtitle: '500 mg · 08:00 AM',
                    icon: Icons.medication_rounded,
                    accent: AppTheme.primaryGreen,
                  ),
                ),
                Transform.translate(
                  offset: Offset(20, 36 - wave * 5),
                  child: _MedicinePreviewCard(
                    title: 'Vitamin D3',
                    subtitle: '1000 IU · After meal',
                    icon: Icons.wb_sunny_outlined,
                    accent: AppTheme.secondaryGreen,
                  ),
                ),
                Transform.translate(
                  offset: Offset(78, -62 + wave * 4),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGreen,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.primaryGreen.withValues(alpha: 0.25),
                          blurRadius: 12,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.local_pharmacy_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MedicinePreviewCard extends StatelessWidget {
  const _MedicinePreviewCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 204,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderColor),
        boxShadow: [
          BoxShadow(
            color: AppTheme.darkGreen.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: AppTheme.lightGreen,
            child: Icon(icon, size: 19, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: AppTheme.primaryText,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Screen 2 Illustration: Clock & pulsing reminder card.
class ReminderPulseIllustration extends StatelessWidget {
  const ReminderPulseIllustration({super.key, required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return FloatingPillBackdrop(
      animation: animation,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final pulse = reduceMotion
              ? 0.0
              : (0.5 + 0.5 * math.sin(animation.value * 2 * math.pi));
          return SizedBox(
            width: 260,
            height: 230,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  width: 112 + pulse * 26,
                  height: 112 + pulse * 26,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppTheme.secondaryGreen.withValues(
                        alpha: 0.35 - pulse * 0.25,
                      ),
                      width: 2.5,
                    ),
                  ),
                ),
                Positioned(
                  top: 26,
                  child: Container(
                    width: 84,
                    height: 84,
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppTheme.primaryGreen,
                        width: 2.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.alarm_on_rounded,
                      color: AppTheme.primaryGreen,
                      size: 42,
                    ),
                  ),
                ),
                Positioned(
                  bottom: 24,
                  child: Transform.scale(
                    scale: 0.98 + pulse * 0.03,
                    child: Container(
                      width: 222,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.borderColor),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.darkGreen.withValues(alpha: 0.1),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: AppTheme.lightGreen,
                            child: Icon(
                              Icons.notifications_active_rounded,
                              color: AppTheme.primaryGreen,
                              size: 20,
                            ),
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Time for Morning Dose',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: AppTheme.primaryText,
                                  ),
                                ),
                                Text(
                                  '08:00 AM · Tap to confirm',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.secondaryText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Screen 3 Illustration: Animated progress ring & adherence chart bars.
class ProgressTrackingIllustration extends StatelessWidget {
  const ProgressTrackingIllustration({super.key, required this.animation});

  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return FloatingPillBackdrop(
      animation: animation,
      child: AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final progress = reduceMotion
              ? 0.92
              : 0.65 +
                    0.27 *
                        (0.5 + 0.5 * math.sin(animation.value * 2 * math.pi));
          return SizedBox(
            width: 260,
            height: 230,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 116,
                  height: 116,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 86,
                        height: 86,
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 8,
                          backgroundColor: AppTheme.lightGreen,
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            AppTheme.primaryGreen,
                          ),
                          strokeCap: StrokeCap.round,
                        ),
                      ),
                      Text(
                        '${(progress * 100).round()}%',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 20,
                          color: AppTheme.darkGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  width: 210,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final h in const [
                        20.0,
                        28.0,
                        24.0,
                        32.0,
                        26.0,
                        34.0,
                      ])
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          width: 14,
                          height: reduceMotion
                              ? h
                              : h * (0.85 + 0.15 * progress),
                          decoration: BoxDecoration(
                            color: h >= 28
                                ? AppTheme.primaryGreen
                                : AppTheme.secondaryGreen.withValues(
                                    alpha: 0.6,
                                  ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
