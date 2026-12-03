import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/core/widgets/meditick_brand_logo.dart';
import 'package:meditick/providers/auth_provider.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  void _showLegalDialog(
    BuildContext context, {
    required String title,
    required String body,
  }) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final isBusy = authState.isBusy;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 40,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      children: [
                        const SizedBox(height: 20),
                        Container(
                          width: 140,
                          height: 140,
                          decoration: const BoxDecoration(
                            color: AppTheme.lightGreen,
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Hero(
                              tag: 'meditick-brand-badge',
                              child: MediTickBrandLogo(
                                size: 84,
                                borderRadius: 22,
                                withShadow: true,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          'Welcome to MediTick',
                          textAlign: TextAlign.center,
                          style: Theme.of(
                            context,
                          ).textTheme.headlineMedium?.copyWith(fontSize: 28),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Your personal companion for a more organized medication routine.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.5,
                            color: AppTheme.secondaryText,
                          ),
                        ),
                        if (authState.errorMessage != null) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.red.shade200),
                            ),
                            child: Text(
                              authState.errorMessage!,
                              style: TextStyle(
                                color: Colors.red.shade800,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 28),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton.icon(
                          onPressed: isBusy
                              ? null
                              : () {
                                  ref
                                      .read(authControllerProvider.notifier)
                                      .clearError();
                                  context.push('/login');
                                },
                          icon: const Icon(Icons.email_outlined),
                          label: const Text('Continue with Email'),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: isBusy
                              ? null
                              : () {
                                  ref
                                      .read(authControllerProvider.notifier)
                                      .clearError();
                                  context.push('/register');
                                },
                          icon: const Icon(Icons.person_add_alt_1_outlined),
                          label: const Text('Create an Account'),
                        ),
                        const SizedBox(height: 14),
                        TextButton.icon(
                          onPressed: isBusy
                              ? null
                              : () async {
                                  await ref
                                      .read(authControllerProvider.notifier)
                                      .continueAsGuest();
                                },
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.darkGreen,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: const BorderSide(
                                color: AppTheme.borderColor,
                              ),
                            ),
                            backgroundColor: AppTheme.surface,
                          ),
                          icon: isBusy
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.arrow_forward_rounded),
                          label: const Text(
                            'Continue as Guest',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          alignment: WrapAlignment.center,
                          children: [
                            TextButton(
                              onPressed: isBusy
                                  ? null
                                  : () {
                                      ref
                                          .read(authControllerProvider.notifier)
                                          .clearError();
                                      context.push('/login');
                                    },
                              child: const Text(
                                'Already have an account? Sign In',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TextButton(
                              onPressed: () => _showLegalDialog(
                                context,
                                title: 'Terms and Conditions',
                                body:
                                    'MediTick helps you organize medication schedules and reminders. Always follow your licensed healthcare provider’s medical instructions.',
                              ),
                              child: const Text(
                                'Terms & Conditions',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                            const Text(
                              '·',
                              style: TextStyle(color: AppTheme.secondaryText),
                            ),
                            TextButton(
                              onPressed: () => _showLegalDialog(
                                context,
                                title: 'Privacy Policy',
                                body:
                                    'Your medication schedules are stored locally on your device and synced only to your private user-scoped cloud profile when enabled.',
                              ),
                              child: const Text(
                                'Privacy Policy',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
