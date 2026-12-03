import 'package:flutter/material.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/core/widgets/meditick_brand_logo.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.isOffline = false});

  final bool isOffline;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
    _scaleAnimation = Tween<double>(
      begin: 0.86,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final subColor =
        Theme.of(context).textTheme.bodySmall?.color ?? AppTheme.secondaryText;
    return Scaffold(
      backgroundColor: scaffoldBg,
      body: SafeArea(
        child: Center(
          child: FadeTransition(
            opacity: reduceMotion
                ? const AlwaysStoppedAnimation(1.0)
                : _fadeAnimation,
            child: ScaleTransition(
              scale: reduceMotion
                  ? const AlwaysStoppedAnimation(1.0)
                  : _scaleAnimation,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Hero(
                    tag: 'meditick-brand-badge',
                    child: MediTickBrandLogo(
                      size: 96,
                      borderRadius: 26,
                      withShadow: true,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'MediTick',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Stay on Time. Stay Consistent.',
                    style: TextStyle(fontSize: 14, color: subColor),
                  ),
                  const SizedBox(height: 28),
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppTheme.primaryGreen,
                    ),
                  ),
                  if (widget.isOffline) ...[
                    const SizedBox(height: 16),
                    Semantics(
                      label: 'Offline mode: local storage ready',
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.lightGreen,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Offline mode · Local data ready',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.darkGreen,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
