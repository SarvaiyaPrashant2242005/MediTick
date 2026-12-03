import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meditick/core/theme/app_theme.dart';
import 'package:meditick/core/widgets/meditick_brand_logo.dart';
import 'package:meditick/features/auth/forgot_password_screen.dart';
import 'package:meditick/features/auth/login_screen.dart';
import 'package:meditick/features/auth/register_screen.dart';
import 'package:meditick/features/auth/splash_screen.dart';
import 'package:meditick/features/auth/welcome_screen.dart';
import 'package:meditick/features/onboarding/onboarding_screen.dart';
import 'package:meditick/features/profile/profile_screen.dart';
import 'package:meditick/features/settings/settings_screen.dart';
import 'package:meditick/models/auth_state.dart';
import 'package:meditick/models/user_profile.dart';
import 'package:meditick/providers/app_state_providers.dart';
import 'package:meditick/providers/auth_provider.dart';
import 'package:meditick/providers/service_providers.dart';
import 'package:meditick/services/connectivity_service.dart';
import 'package:meditick/services/database_service.dart';
import 'package:meditick/services/firebase_service.dart';
import 'package:meditick/services/notification_service.dart';
import 'package:meditick/services/timezone_service.dart';

import 'auth_service_test.dart';
import 'sync_service_test.dart';

class _NoopNotifGateway extends Fake implements NotificationGateway {
  @override
  Future<bool?> initialize({
    required settings,
    onDidReceiveNotificationResponse,
    onDidReceiveBackgroundNotificationResponse,
  }) async => true;

  @override
  Future<void> createAndroidChannel(channel) async {}

  @override
  Future<bool?> areNotificationsEnabled() async => true;

  @override
  Future<bool?> canScheduleExactNotifications() async => true;

  @override
  Future<List<PendingNotificationRequest>>
  pendingNotificationRequests() async => [];

  @override
  Future<void> cancel({required int id}) async {}
}

class _FixedAuthController extends AuthController {
  _FixedAuthController(this._initial);
  final AuthState _initial;

  @override
  AuthState build() => _initial;
}

void main() {
  testWidgets('SplashScreen renders MediTick brand logo and tagline', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const SplashScreen()),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(MediTickBrandLogo), findsOneWidget);
    expect(find.text('MediTick'), findsOneWidget);
    expect(find.text('Stay on Time. Stay Consistent.'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'OnboardingScreen navigates 3 pages, supports Back, and triggers Get Started',
    (tester) async {
      var completed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: OnboardingScreen(
            onCompleted: () async {
              completed = true;
            },
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Your Health Routine, Simplified.'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Right Reminder, Right Time.'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);

      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Stay Consistent Every Day.'), findsOneWidget);
      expect(find.text('Get Started'), findsOneWidget);

      await tester.tap(find.text('Get Started'));
      await tester.pump();
      expect(completed, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('OnboardingScreen Skip completes onboarding immediately', (
    tester,
  ) async {
    var skipped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OnboardingScreen(
          onCompleted: () async {
            skipped = true;
          },
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(skipped, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'WelcomeScreen displays Email, Create Account, and Guest actions',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _FixedAuthController(
                const AuthState(status: AuthStatus.unauthenticated),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const WelcomeScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Welcome to MediTick'), findsOneWidget);
      expect(find.text('Continue with Email'), findsOneWidget);
      expect(find.text('Create an Account'), findsOneWidget);
      expect(find.text('Continue as Guest'), findsOneWidget);
      expect(find.text('Terms & Conditions'), findsOneWidget);
      expect(find.text('Privacy Policy'), findsOneWidget);
    },
  );

  testWidgets('LoginScreen validates fields and toggles password visibility', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FixedAuthController(
              const AuthState(status: AuthStatus.unauthenticated),
            ),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const LoginScreen()),
      ),
    );
    await tester.pump();

    await tester.tap(find.widgetWithText(FilledButton, 'Sign In'));
    await tester.pump();
    expect(find.text('Email address is required.'), findsOneWidget);
    expect(find.text('Password is required.'), findsOneWidget);

    final passwordField = find.byType(TextFormField).at(1);
    await tester.enterText(passwordField, 'MediTick1');
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pump();
    expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
  });

  testWidgets(
    'RegisterScreen validates form, shows strength indicator, and shows guest banner',
    (tester) async {
      final now = DateTime.utc(2026, 12, 2);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(
              () => _FixedAuthController(
                AuthState(
                  status: AuthStatus.guest,
                  profile: UserProfile(
                    uid: 'g1',
                    fullName: 'Guest User',
                    isAnonymous: true,
                    createdAt: now,
                    updatedAt: now,
                  ),
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const RegisterScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Upgrade Guest Account'), findsOneWidget);

      // Enter strong password and check indicator
      await tester.enterText(find.byType(TextFormField).at(2), 'MediTick2026!');
      await tester.pump();
      expect(find.text('Strength: Strong'), findsOneWidget);

      // Trigger validation with empty name/terms
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Upgrade Account'),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Upgrade Account'));
      await tester.pump();
      expect(
        find.text('Please accept the Terms and Privacy Policy.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ForgotPasswordScreen validates email and shows reset confirmation',
    (tester) async {
      final fakeAuth = StatefulFakeAuthService();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authServiceProvider.overrideWithValue(fakeAuth)],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const ForgotPasswordScreen(),
          ),
        ),
      );
      await tester.pump();

      // Empty field keeps Submit button disabled
      final submitBtnEmpty = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Send Reset Link'),
      );
      expect(submitBtnEmpty.onPressed, isNull);

      await tester.enterText(find.byType(TextFormField), 'user@meditick.app');
      await tester.pump();
      await tester.tap(find.text('Send Reset Link'));
      await tester.pump();

      expect(fakeAuth.lastPasswordResetEmail, 'user@meditick.app');
      expect(find.textContaining('reset link has been sent'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  group('Profile and Settings Account UI', () {
    late Directory tempDir;
    late DatabaseService db;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('meditick_prof_w_');
      db = DatabaseService();
      await db.init(inMemory: true);
    });

    tearDown(() async {
      await db.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    testWidgets(
      'ProfileScreen displays guest upgrade banner',
      timeout: const Timeout(Duration(seconds: 15)),
      (tester) async {
        final now = DateTime.utc(2026, 12, 2);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(
                () => _FixedAuthController(
                  AuthState(
                    status: AuthStatus.guest,
                    profile: UserProfile(
                      uid: 'g1',
                      fullName: 'Guest User',
                      isAnonymous: true,
                      createdAt: now,
                      updatedAt: now,
                    ),
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const ProfileScreen(),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Guest User'), findsOneWidget);
        expect(find.text('Create Free Account'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'SettingsScreen displays registered account and logout confirmation dialog',
      timeout: const Timeout(Duration(seconds: 15)),
      (tester) async {
        final now = DateTime.utc(2026, 12, 2);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseServiceProvider.overrideWithValue(db),
              timezoneServiceProvider.overrideWithValue(
                TimezoneService(timezoneNameLoader: () async => 'UTC'),
              ),
              firebaseServiceProvider.overrideWithValue(FirebaseService()),
              connectivityServiceProvider.overrideWithValue(
                MutableConnectivityService(status: ConnectionStatus.offline),
              ),
              authControllerProvider.overrideWith(
                () => _FixedAuthController(
                  AuthState(
                    status: AuthStatus.authenticated,
                    profile: UserProfile(
                      uid: 'u1',
                      fullName: 'Dr. Jane',
                      email: 'jane@meditick.app',
                      isAnonymous: false,
                      createdAt: now,
                      updatedAt: now,
                    ),
                  ),
                ),
              ),
              notificationServiceProvider.overrideWith((ref) {
                return NotificationService(
                  databaseService: db,
                  timezoneService: ref.read(timezoneServiceProvider),
                  medicineRepository: ref.read(medicineRepositoryProvider),
                  doseRepository: ref.read(doseRepositoryProvider),
                  settingsRepository: ref.read(settingsRepositoryProvider),
                  gateway: _NoopNotifGateway(),
                );
              }),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('Dr. Jane'), findsOneWidget);
        await tester.tap(find.text('Sign Out'));
        await tester.pump();
        expect(find.text('Sign Out?'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'SettingsScreen switches theme mode and confirms Reset Settings',
      timeout: const Timeout(Duration(seconds: 15)),
      (tester) async {
        final now = DateTime.utc(2026, 12, 2);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseServiceProvider.overrideWithValue(db),
              timezoneServiceProvider.overrideWithValue(
                TimezoneService(timezoneNameLoader: () async => 'UTC'),
              ),
              firebaseServiceProvider.overrideWithValue(FirebaseService()),
              connectivityServiceProvider.overrideWithValue(
                MutableConnectivityService(status: ConnectionStatus.offline),
              ),
              authControllerProvider.overrideWith(
                () => _FixedAuthController(
                  AuthState(
                    status: AuthStatus.authenticated,
                    profile: UserProfile(
                      uid: 'u1',
                      fullName: 'Dr. Jane',
                      email: 'jane@meditick.app',
                      isAnonymous: false,
                      createdAt: now,
                      updatedAt: now,
                    ),
                  ),
                ),
              ),
              notificationServiceProvider.overrideWith((ref) {
                return NotificationService(
                  databaseService: db,
                  timezoneService: ref.read(timezoneServiceProvider),
                  medicineRepository: ref.read(medicineRepositoryProvider),
                  doseRepository: ref.read(doseRepositoryProvider),
                  settingsRepository: ref.read(settingsRepositoryProvider),
                  gateway: _NoopNotifGateway(),
                );
              }),
            ],
            child: MaterialApp(
              theme: AppTheme.light(),
              darkTheme: AppTheme.dark(),
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        final container = ProviderScope.containerOf(
          tester.element(find.byType(SettingsScreen)),
        );

        await tester.scrollUntilVisible(find.text('Dark'), 200);
        await tester.tap(find.text('Dark'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(container.read(themeModeProvider), ThemeMode.dark);

        await tester.scrollUntilVisible(find.text('Reset Settings'), 200);
        await tester.tap(find.text('Reset Settings'));
        await tester.pump();
        expect(find.text('Reset Settings?'), findsOneWidget);

        await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
        for (
          var i = 0;
          i < 20 && container.read(themeModeProvider) != ThemeMode.light;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump();
        }
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(container.read(themeModeProvider), ThemeMode.light);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );
  });
}
