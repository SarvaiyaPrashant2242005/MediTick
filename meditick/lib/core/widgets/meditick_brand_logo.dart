import 'package:flutter/material.dart';
import 'package:meditick/core/theme/app_theme.dart';

class MediTickBrandLogo extends StatelessWidget {
  const MediTickBrandLogo({
    super.key,
    this.size = 40,
    this.borderRadius = 12,
    this.withShadow = false,
  });

  final double size;
  final double borderRadius;
  final bool withShadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: withShadow
            ? [
                BoxShadow(
                  color: AppTheme.primaryGreen.withValues(alpha: 0.24),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Image.asset(
          'assets/MetTick.png',
          width: size,
          height: size,
          cacheWidth: 256,
          filterQuality: FilterQuality.medium,
          fit: BoxFit.cover,
          semanticLabel: 'MediTick App Icon',
          errorBuilder: (_, _, _) => Container(
            color: AppTheme.primaryGreen,
            alignment: Alignment.center,
            child: Icon(
              Icons.medical_services_rounded,
              color: Colors.white,
              size: size * 0.52,
            ),
          ),
        ),
      ),
    );
  }
}
