import 'package:flutter/material.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/core/widgets/meditick_brand_logo.dart';
import 'package:meditick/features/onboarding/widgets/onboarding_illustrations.dart';

class _OnboardingPageData {
  const _OnboardingPageData({
    required this.title,
    required this.subtitle,
    required this.badge,
  });

  final String title;
  final String subtitle;
  final String badge;
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.onCompleted});

  final Future<void> Function()? onCompleted;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  late final AnimationController _ambientController;
  int _currentPage = 0;
  bool _buttonPressed = false;
  bool _completing = false;

  static const _pages = [
    _OnboardingPageData(
      badge: 'Your Medicines, Organized',
      title: 'Your Health Routine, Simplified.',
      subtitle:
          'Keep all your medicines organized in one simple place. Manage schedules, dosage information and medication instructions.',
    ),
    _OnboardingPageData(
      badge: 'Never Miss a Reminder',
      title: 'Right Reminder, Right Time.',
      subtitle:
          'Set personalized medicine reminders and receive timely notifications to stay on track with your medication schedule.',
    ),
    _OnboardingPageData(
      badge: 'Track Your Daily Progress',
      title: 'Stay Consistent Every Day.',
      subtitle:
          'Track taken, skipped and missed doses while reviewing your medication history and daily progress.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  Future<void> _finishOnboarding() async {
    if (_completing) return;
    setState(() => _completing = true);
    try {
      await widget.onCompleted?.call();
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }

  void _nextPage() {
    if (_currentPage < _pages.length - 1) {
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      _pageController.animateToPage(
        _currentPage + 1,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    } else {
      _finishOnboarding();
    }
  }

  void _previousPage() {
    if (_currentPage > 0) {
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      _pageController.animateToPage(
        _currentPage - 1,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Widget _buildIllustration(int index) {
    switch (index) {
      case 0:
        return OrganizedMedicinesIllustration(animation: _ambientController);
      case 1:
        return ReminderPulseIllustration(animation: _ambientController);
      default:
        return ProgressTrackingIllustration(animation: _ambientController);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isLastPage = _currentPage == _pages.length - 1;

    return PopScope(
      canPop: _currentPage == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _currentPage > 0) {
          _previousPage();
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Hero(
                        tag: 'meditick-brand-badge',
                        child: Material(
                          color: Colors.transparent,
                          child: Row(
                            children: [
                              const MediTickBrandLogo(
                                size: 36,
                                borderRadius: 10,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'MediTick',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                        color: Theme.of(
                                          context,
                                        ).textTheme.titleLarge?.color,
                                      ),
                                    ),
                                    const Text(
                                      'Stay on Time. Stay Consistent.',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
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
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: _completing ? null : _finishOnboarding,
                      child: const Text('Skip'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _pages.length,
                  onPageChanged: (index) =>
                      setState(() => _currentPage = index),
                  itemBuilder: (context, index) {
                    final page = _pages[index];
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        return SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: constraints.maxHeight,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const SizedBox(height: 12),
                                TweenAnimationBuilder<double>(
                                  key: ValueKey('illus_$index'),
                                  tween: Tween(
                                    begin: reduceMotion ? 1.0 : 0.92,
                                    end: 1.0,
                                  ),
                                  duration: reduceMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 420),
                                  curve: Curves.easeOutBack,
                                  builder: (context, scale, child) {
                                    return Transform.scale(
                                      scale: scale,
                                      child: child,
                                    );
                                  },
                                  child: ExcludeSemantics(
                                    child: MediaQuery.withClampedTextScaling(
                                      maxScaleFactor: 1.15,
                                      child: _buildIllustration(index),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 28),
                                AnimatedOpacity(
                                  opacity: 1.0,
                                  duration: reduceMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 320),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.lightGreen,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      page.badge,
                                      style: const TextStyle(
                                        color: AppTheme.darkGreen,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                TweenAnimationBuilder<double>(
                                  key: ValueKey('title_$index'),
                                  tween: Tween(
                                    begin: reduceMotion ? 0.0 : 14.0,
                                    end: 0.0,
                                  ),
                                  duration: reduceMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 350),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, dy, child) {
                                    return Transform.translate(
                                      offset: Offset(0, dy),
                                      child: child,
                                    );
                                  },
                                  child: Text(
                                    page.title,
                                    textAlign: TextAlign.center,
                                    style: Theme.of(context)
                                        .textTheme
                                        .headlineMedium
                                        ?.copyWith(fontSize: 26),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                TweenAnimationBuilder<double>(
                                  key: ValueKey('desc_$index'),
                                  tween: Tween(
                                    begin: reduceMotion ? 0.0 : 20.0,
                                    end: 0.0,
                                  ),
                                  duration: reduceMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 440),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, dy, child) {
                                    return Transform.translate(
                                      offset: Offset(0, dy),
                                      child: child,
                                    );
                                  },
                                  child: Text(
                                    page.subtitle,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      height: 1.5,
                                      color: AppTheme.secondaryText,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 20),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(_pages.length, (i) {
                        final active = i == _currentPage;
                        return AnimatedContainer(
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 260),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          height: 8,
                          width: active ? 26 : 8,
                          decoration: BoxDecoration(
                            color: active
                                ? AppTheme.primaryGreen
                                : AppTheme.lightGreen,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        if (_currentPage > 0) ...[
                          OutlinedButton(
                            onPressed: _completing ? null : _previousPage,
                            child: const Text('Back'),
                          ),
                          const SizedBox(width: 12),
                        ],
                        Expanded(
                          child: GestureDetector(
                            onTapDown: (_) =>
                                setState(() => _buttonPressed = true),
                            onTapUp: (_) =>
                                setState(() => _buttonPressed = false),
                            onTapCancel: () =>
                                setState(() => _buttonPressed = false),
                            child: AnimatedScale(
                              scale: (_buttonPressed && !reduceMotion)
                                  ? 0.97
                                  : 1,
                              duration: const Duration(milliseconds: 100),
                              child: FilledButton(
                                onPressed: _completing ? null : _nextPage,
                                child: Text(
                                  isLastPage ? 'Get Started' : 'Next',
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
