import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:meditick/features/auth/forgot_password_screen.dart';
import 'package:meditick/features/auth/login_screen.dart';
import 'package:meditick/features/auth/register_screen.dart';
import 'package:meditick/features/auth/splash_screen.dart';
import 'package:meditick/features/auth/welcome_screen.dart';
import 'package:meditick/features/navigation/main_shell.dart';
import 'package:meditick/features/onboarding/onboarding_screen.dart';
import 'package:meditick/features/profile/profile_screen.dart';
import 'package:meditick/models/auth_state.dart';
import 'package:meditick/providers/app_state_providers.dart';
import 'package:meditick/providers/auth_provider.dart';
import 'package:meditick/providers/service_providers.dart';
import 'package:meditick/services/connectivity_service.dart';

class AppRoutes {
  AppRoutes._();

  static const String splash = '/splash';
  static const String onboarding = '/onboarding';
  static const String welcome = '/welcome';
  static const String login = '/login';
  static const String register = '/register';
  static const String forgotPassword = '/forgot-password';
  static const String home = '/home';
  static const String profile = '/profile';
  static const String settings = '/settings';
}

/// Pure, unit-testable redirect guard preventing redirect loops and keeping
/// guest/registered/logged-out routing deterministic.
String? evaluateAuthRedirect({
  required String location,
  required AuthStatus authStatus,
  required bool onboardingCompleted,
}) {
  if (authStatus == AuthStatus.initializing) {
    return location == AppRoutes.splash ? null : AppRoutes.splash;
  }

  if (authStatus == AuthStatus.signingIn ||
      authStatus == AuthStatus.signingOut) {
    return null;
  }

  final isSignedIn =
      authStatus == AuthStatus.guest || authStatus == AuthStatus.authenticated;

  if (isSignedIn) {
    // Guest users can visit /register (to upgrade), /login (to sign in & merge),
    // and /forgot-password when initiated from guest login/profile.
    if (authStatus == AuthStatus.guest &&
        (location == AppRoutes.register ||
            location == AppRoutes.login ||
            location == AppRoutes.forgotPassword)) {
      return null;
    }

    if (location == AppRoutes.splash ||
        location == AppRoutes.onboarding ||
        location == AppRoutes.welcome ||
        location == AppRoutes.login ||
        location == AppRoutes.register ||
        location == AppRoutes.forgotPassword) {
      return AppRoutes.home;
    }
    return null;
  }

  // Unauthenticated or auth error state
  if (!onboardingCompleted) {
    return location == AppRoutes.onboarding ? null : AppRoutes.onboarding;
  }

  const publicAuthRoutes = {
    AppRoutes.welcome,
    AppRoutes.login,
    AppRoutes.register,
    AppRoutes.forgotPassword,
  };

  if (publicAuthRoutes.contains(location)) {
    return null;
  }

  return AppRoutes.welcome;
}

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(this._ref) {
    _sub = _ref.listen<AuthState>(
      authControllerProvider,
      (_, _) => notifyListeners(),
    );
  }

  final Ref _ref;
  late final ProviderSubscription<AuthState> _sub;
  bool _disposed = false;

  void trigger() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub.close();
    super.dispose();
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      final onboardingCompleted = ref
          .read(settingsRepositoryProvider)
          .isOnboardingCompleted;
      return evaluateAuthRedirect(
        location: state.matchedLocation,
        authStatus: authState.status,
        onboardingCompleted: onboardingCompleted,
      );
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (context, state) => Consumer(
          builder: (context, innerRef, _) {
            final conn = innerRef
                .watch(connectivityStatusProvider)
                .asData
                ?.value;
            return SplashScreen(isOffline: conn == ConnectionStatus.offline);
          },
        ),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => OnboardingScreen(
          onCompleted: () async {
            await ref
                .read(settingsRepositoryProvider)
                .setOnboardingCompleted(true);
            refreshNotifier.trigger();
            if (context.mounted) context.go(AppRoutes.welcome);
          },
        ),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) {
          final extra = state.extra;
          String? initialEmail;
          var preserveGuestForMerge = false;
          if (extra is Map<String, dynamic>) {
            initialEmail = extra['email'] as String?;
            preserveGuestForMerge =
                (extra['preserveGuestForMerge'] as bool?) ?? false;
          }
          return LoginScreen(
            initialEmail: initialEmail,
            preserveGuestForMerge: preserveGuestForMerge,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: AppRoutes.home,
        builder: (context, state) => const MainShell(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (context, state) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            ref.read(navigationTabProvider.notifier).setTab(3);
          });
          return const MainShell();
        },
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => const ProfileScreen(),
      ),
    ],
  );
});
