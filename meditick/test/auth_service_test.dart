import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:meditick/core/routing/app_router.dart';
import 'package:meditick/core/utils/auth_validators.dart';
import 'package:meditick/models/auth_state.dart';
import 'package:meditick/models/medicine_frequency.dart';
import 'package:meditick/providers/auth_provider.dart';
import 'package:meditick/providers/service_providers.dart';
import 'package:meditick/services/auth_service.dart';
import 'package:meditick/services/connectivity_service.dart';
import 'package:meditick/services/database_service.dart';
import 'package:meditick/services/firebase_service.dart';
import 'package:meditick/services/notification_service.dart';
import 'package:meditick/services/timezone_service.dart';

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

class StatefulFakeAuthService implements AuthService {
  StatefulFakeAuthService({AuthUserInfo? initialUser}) : _current = initialUser;

  AuthUserInfo? _current;
  final Set<String> registeredEmails = {'existing@meditick.app'};
  bool failOffline = false;
  bool failDelete = false;
  String? lastPasswordResetEmail;
  int linkCalls = 0;

  @override
  AuthUserInfo? get currentUser => _current;

  @override
  String? get currentUserId => _current?.uid;

  @override
  bool get isAuthenticated => _current != null;

  @override
  Stream<AuthUserInfo?> authStateChanges() => Stream.value(_current);

  @override
  Stream<AuthUserInfo?> userChanges() => Stream.value(_current);

  @override
  Future<AuthUserInfo?> ensureSignedInAnonymously() async {
    if (failOffline) return null;
    _current ??= AuthUserInfo(
      uid: 'guest_uid_1',
      isAnonymous: true,
      createdAt: DateTime.utc(2026, 12, 2),
    );
    return _current;
  }

  @override
  Future<AuthUserInfo> signInAsGuest() async {
    if (failOffline) {
      throw const AuthException(
        code: 'network-request-failed',
        message: 'Network error.',
      );
    }
    _current ??= AuthUserInfo(
      uid: 'guest_uid_1',
      isAnonymous: true,
      createdAt: DateTime.utc(2026, 12, 2),
    );
    return _current!;
  }

  @override
  Future<AuthUserInfo> registerWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    if (registeredEmails.contains(normalized)) {
      throw const AuthException(
        code: 'email-already-in-use',
        message: 'An account with this email address already exists.',
      );
    }
    registeredEmails.add(normalized);
    _current = AuthUserInfo(
      uid: 'reg_${normalized.hashCode.abs()}',
      isAnonymous: false,
      email: normalized,
      displayName: fullName.trim(),
      createdAt: DateTime.utc(2026, 12, 2),
    );
    return _current!;
  }

  @override
  Future<AuthUserInfo> linkAnonymousWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final normalized = email.trim().toLowerCase();
    if (registeredEmails.contains(normalized)) {
      throw const AuthException(
        code: 'credential-already-in-use',
        message: 'An account with this email address already exists.',
      );
    }
    linkCalls++;
    registeredEmails.add(normalized);
    final preservedUid = _current?.uid ?? 'guest_uid_1';
    _current = AuthUserInfo(
      uid: preservedUid,
      isAnonymous: false,
      email: normalized,
      displayName: fullName.trim(),
      createdAt: _current?.createdAt ?? DateTime.utc(2026, 12, 2),
    );
    return _current!;
  }

  @override
  Future<AuthUserInfo?> linkOrCreateEmailAccount({
    required String email,
    required String password,
    String fullName = 'MediTick User',
  }) {
    if (_current != null && _current!.isAnonymous) {
      return linkAnonymousWithEmail(
        fullName: fullName,
        email: email,
        password: password,
      );
    }
    return registerWithEmail(
      fullName: fullName,
      email: email,
      password: password,
    );
  }

  @override
  Future<AuthUserInfo?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    if (password == 'wrongpass1') {
      throw const AuthException(
        code: 'wrong-password',
        message: 'The email or password you entered is incorrect.',
      );
    }
    final normalized = email.trim().toLowerCase();
    _current = AuthUserInfo(
      uid: 'reg_${normalized.hashCode.abs()}',
      isAnonymous: false,
      email: normalized,
      displayName: 'Existing User',
      createdAt: DateTime.utc(2026, 12, 1),
    );
    return _current;
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    lastPasswordResetEmail = email.trim().toLowerCase();
  }

  @override
  Future<void> sendEmailVerification() async {}

  @override
  Future<AuthUserInfo?> reloadCurrentUser() async => _current;

  @override
  Future<AuthUserInfo?> updateProfile({
    String? fullName,
    String? photoUrl,
  }) async {
    if (_current == null) return null;
    _current = AuthUserInfo(
      uid: _current!.uid,
      isAnonymous: _current!.isAnonymous,
      email: _current!.email,
      displayName: fullName?.trim() ?? _current!.displayName,
      photoUrl: photoUrl ?? _current!.photoUrl,
      createdAt: _current!.createdAt,
    );
    return _current;
  }

  @override
  Future<void> reauthenticateWithPassword(String password) async {}

  @override
  Future<void> deleteCurrentAuthUser() async {
    if (failDelete) {
      throw const AuthException(
        code: 'requires-recent-login',
        message: 'Reauthentication required.',
      );
    }
    _current = null;
  }

  @override
  Future<void> signOut() async {
    _current = null;
  }
}

void main() {
  group('AuthValidators and Firebase error mapping', () {
    test('validates full name, email, password, and strength accurately', () {
      expect(AuthValidators.validateFullName(' '), isNotNull);
      expect(AuthValidators.validateFullName(' A '), isNotNull);
      expect(AuthValidators.validateFullName('  Jane Doe  '), isNotNull);
      expect(AuthValidators.validateFullName('Jane Doe'), isNull);

      expect(AuthValidators.validateEmail('not-an-email'), isNotNull);
      expect(AuthValidators.validateEmail(' jane@meditick.app'), isNotNull);
      expect(AuthValidators.validateEmail('jane@meditick.app'), isNull);

      expect(AuthValidators.validateRegistrationPassword('short1'), isNotNull);
      expect(
        AuthValidators.validateRegistrationPassword('onlyletters'),
        isNotNull,
      );
      expect(
        AuthValidators.validateRegistrationPassword('12345678'),
        isNotNull,
      );
      expect(
        AuthValidators.validateRegistrationPassword('MediTick2026'),
        isNotNull,
      );
      expect(
        AuthValidators.validateRegistrationPassword('MediTick2026!'),
        isNull,
      );
      expect(
        AuthValidators.evaluatePasswordStrength('MediTick2026!'),
        PasswordStrength.strong,
      );
      expect(
        AuthValidators.validateConfirmPassword('Diff1234!', 'MediTick2026!'),
        isNotNull,
      );
      expect(AuthValidators.validateOptionalPhotoUrl(''), isNull);
      expect(AuthValidators.validateOptionalPhotoUrl('ftp://bad'), isNotNull);
      expect(
        AuthValidators.validateOptionalPhotoUrl('https://meditick.app/a.png'),
        isNull,
      );
      expect(
        AuthValidators.validateProfileImageFile(
          fileName: 'avatar.gif',
          byteLength: 1024,
        ),
        isNotNull,
      );
      expect(
        AuthValidators.validateProfileImageFile(
          fileName: 'avatar.png',
          byteLength: 6 * 1024 * 1024,
        ),
        isNotNull,
      );
      expect(
        AuthValidators.validateProfileImageFile(
          fileName: 'avatar.png',
          byteLength: 2048,
        ),
        isNull,
      );
    });

    test('maps FirebaseAuthException codes to user-friendly messages', () {
      final invalid = AuthService.mapFirebaseAuthException(
        fb.FirebaseAuthException(code: 'invalid-email'),
      );
      final wrong = AuthService.mapFirebaseAuthException(
        fb.FirebaseAuthException(code: 'wrong-password'),
      );
      final network = AuthService.mapFirebaseAuthException(
        fb.FirebaseAuthException(code: 'network-request-failed'),
      );
      final disabled = AuthService.mapFirebaseAuthException(
        fb.FirebaseAuthException(code: 'user-disabled'),
      );

      final notFound = AuthService.mapFirebaseAuthException(
        fb.FirebaseAuthException(code: 'user-not-found'),
      );
      final code400 = AuthService.mapFirebaseAuthException(
        fb.FirebaseAuthException(code: '400'),
      );
      final code403 = AuthService.mapFirebaseAuthException(
        fb.FirebaseAuthException(code: '403'),
      );
      final code500 = AuthService.mapFirebaseAuthException(
        fb.FirebaseAuthException(code: '500'),
      );
      final timeout = AuthService.mapFirebaseAuthException(
        fb.FirebaseAuthException(code: 'timeout'),
      );
      expect(invalid.message, contains('valid email'));
      expect(wrong.message.toLowerCase(), contains('incorrect'));
      expect(notFound.message, contains('not registered yet'));
      expect(network.message, contains('Network error'));
      expect(disabled.message, contains('disabled'));
      expect(code400.message, contains('400'));
      expect(code403.message, contains('403'));
      expect(code500.message, contains('500'));
      expect(timeout.message.toLowerCase(), contains('timed out'));
    });
  });

  group('evaluateAuthRedirect route guards', () {
    test(
      'enforces splash, onboarding, welcome, guest, and registered guards',
      () {
        expect(
          evaluateAuthRedirect(
            location: AppRoutes.home,
            authStatus: AuthStatus.initializing,
            onboardingCompleted: false,
          ),
          AppRoutes.splash,
        );

        expect(
          evaluateAuthRedirect(
            location: AppRoutes.welcome,
            authStatus: AuthStatus.unauthenticated,
            onboardingCompleted: false,
          ),
          AppRoutes.onboarding,
        );

        expect(
          evaluateAuthRedirect(
            location: AppRoutes.home,
            authStatus: AuthStatus.unauthenticated,
            onboardingCompleted: true,
          ),
          AppRoutes.welcome,
        );

        // Guest is allowed on /home, /profile, and /register (upgrade)
        expect(
          evaluateAuthRedirect(
            location: AppRoutes.home,
            authStatus: AuthStatus.guest,
            onboardingCompleted: true,
          ),
          isNull,
        );
        expect(
          evaluateAuthRedirect(
            location: AppRoutes.register,
            authStatus: AuthStatus.guest,
            onboardingCompleted: true,
          ),
          isNull,
        );
        expect(
          evaluateAuthRedirect(
            location: AppRoutes.login,
            authStatus: AuthStatus.guest,
            onboardingCompleted: true,
          ),
          isNull,
        );
        expect(
          evaluateAuthRedirect(
            location: AppRoutes.welcome,
            authStatus: AuthStatus.guest,
            onboardingCompleted: true,
          ),
          AppRoutes.home,
        );

        // Registered user is redirected away from /login and /register to /home
        expect(
          evaluateAuthRedirect(
            location: AppRoutes.register,
            authStatus: AuthStatus.authenticated,
            onboardingCompleted: true,
          ),
          AppRoutes.home,
        );
        expect(
          evaluateAuthRedirect(
            location: AppRoutes.profile,
            authStatus: AuthStatus.authenticated,
            onboardingCompleted: true,
          ),
          isNull,
        );
      },
    );
  });

  group('AuthController session, linking, merge, logout, and deletion', () {
    late Directory tempDir;
    late DatabaseService db;
    late StatefulFakeAuthService fakeAuth;
    late InMemoryRemoteDataSource remote;
    late MutableConnectivityService connectivity;
    late ProviderContainer container;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('meditick_auth_unit_');
      db = DatabaseService();
      await db.init(testPath: tempDir.path);
      fakeAuth = StatefulFakeAuthService();
      remote = InMemoryRemoteDataSource();
      connectivity = MutableConnectivityService(
        status: ConnectionStatus.online,
      );

      container = ProviderContainer(
        overrides: [
          databaseServiceProvider.overrideWithValue(db),
          timezoneServiceProvider.overrideWithValue(
            TimezoneService(timezoneNameLoader: () async => 'UTC'),
          ),
          firebaseServiceProvider.overrideWithValue(FirebaseService()),
          authServiceProvider.overrideWithValue(fakeAuth),
          remoteDataSourceProvider.overrideWithValue(remote),
          connectivityServiceProvider.overrideWithValue(connectivity),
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
      );
    });

    tearDown(() async {
      await Future<void>.delayed(const Duration(milliseconds: 25));
      container.dispose();
      await connectivity.dispose();
      await db.close();
      await Hive.deleteFromDisk();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'guest sign-in, medicine creation, and UID-preserving account linking',
      () async {
        final authCtrl = container.read(authControllerProvider.notifier);
        await authCtrl.initializeSession();
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );

        await authCtrl.continueAsGuest();
        final guestState = container.read(authControllerProvider);
        expect(guestState.status, AuthStatus.guest);
        expect(guestState.uid, 'guest_uid_1');

        // Add medicine as guest
        final med = await container
            .read(medicineRepositoryProvider)
            .addMedicine(
              name: 'Metformin',
              dosage: '500',
              unit: 'mg',
              frequency: MedicineFrequency.daily,
              scheduleTimes: const ['08:00'],
              startDate: DateTime(2026, 12, 2),
            );

        // Upgrade guest account -> must link credentials and keep SAME UID & data
        final ok = await authCtrl.registerWithEmail(
          fullName: 'Alice Care',
          email: 'alice@meditick.app',
          password: 'Password1',
        );
        expect(ok, isTrue);
        expect(fakeAuth.linkCalls, 1);

        final upgraded = container.read(authControllerProvider);
        expect(upgraded.status, AuthStatus.authenticated);
        expect(upgraded.uid, 'guest_uid_1');
        expect(upgraded.profile?.fullName, 'Alice Care');
        expect(
          container.read(medicineRepositoryProvider).getById(med.id)?.name,
          'Metformin',
        );
      },
    );

    test(
      'duplicate email during guest upgrade preserves guest data and merges after login',
      () async {
        final authCtrl = container.read(authControllerProvider.notifier);
        await authCtrl.initializeSession();
        await authCtrl.continueAsGuest();

        final guestMed = await container
            .read(medicineRepositoryProvider)
            .addMedicine(
              name: 'Guest Vitamin',
              dosage: '1000',
              unit: 'IU',
              startDate: DateTime(2026, 12, 2),
            );

        // Attempt upgrade with already-registered email
        final linkOk = await authCtrl.registerWithEmail(
          fullName: 'Existing User',
          email: 'existing@meditick.app',
          password: 'Password1',
        );
        expect(linkOk, isFalse);
        expect(
          container.read(authControllerProvider).errorCode,
          'credential-already-in-use',
        );
        expect(
          container.read(medicineRepositoryProvider).getById(guestMed.id),
          isNotNull,
        );

        // Sign in to existing account -> prompts controlled merge
        final loginOk = await authCtrl.signInWithEmail(
          email: 'existing@meditick.app',
          password: 'Password1',
          preserveGuestForMerge: true,
        );
        expect(loginOk, isTrue);
        expect(
          container.read(authControllerProvider).pendingGuestMerge,
          isTrue,
        );

        await authCtrl.resolvePendingGuestMerge(merge: true);
        expect(
          container.read(authControllerProvider).pendingGuestMerge,
          isFalse,
        );
        expect(
          container.read(medicineRepositoryProvider).getById(guestMed.id)?.name,
          'Guest Vitamin',
        );
      },
    );

    test(
      'logout preserves local medicines while switching to a different account isolates data',
      () async {
        final authCtrl = container.read(authControllerProvider.notifier);
        await authCtrl.initializeSession();
        await authCtrl.registerWithEmail(
          fullName: 'User One',
          email: 'one@meditick.app',
          password: 'Password1',
        );

        final med1 = await container
            .read(medicineRepositoryProvider)
            .addMedicine(
              name: 'UserOneMed',
              dosage: '10',
              unit: 'mg',
              startDate: DateTime(2026, 12, 2),
            );

        await authCtrl.signOut();
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
        // Local medicine is NOT deleted on logout!
        expect(
          container.read(medicineRepositoryProvider).getById(med1.id),
          isNotNull,
        );

        // Another account logs in on the same device -> User One's data is isolated!
        await authCtrl.signInWithEmail(
          email: 'two@meditick.app',
          password: 'Password1',
        );
        expect(
          container.read(medicineRepositoryProvider).getById(med1.id),
          isNull,
        );
      },
    );

    test(
      'account deletion cleans up cloud and local data and handles partial failure',
      () async {
        final authCtrl = container.read(authControllerProvider.notifier);
        await authCtrl.initializeSession();
        await authCtrl.registerWithEmail(
          fullName: 'Delete Me',
          email: 'delete@meditick.app',
          password: 'Password1',
        );
        final uid = container.read(authControllerProvider).uid!;

        final med = await container
            .read(medicineRepositoryProvider)
            .addMedicine(
              name: 'TempMed',
              dosage: '5',
              unit: 'mg',
              startDate: DateTime(2026, 12, 2),
            );
        await container.read(syncServiceProvider).syncNow();
        expect(remote.medicinesByUser[uid]?.containsKey(med.id), isTrue);

        // Partial failure (e.g. requires-recent-login) keeps account & local data intact
        fakeAuth.failDelete = true;
        final failed = await authCtrl.deleteAccount(password: 'Password1');
        expect(failed, isFalse);
        expect(
          container.read(medicineRepositoryProvider).getById(med.id),
          isNotNull,
        );

        // Succeeds when auth deletion succeeds
        fakeAuth.failDelete = false;
        final succeeded = await authCtrl.deleteAccount(password: 'Password1');
        expect(succeeded, isTrue);
        expect(
          container.read(authControllerProvider).status,
          AuthStatus.unauthenticated,
        );
        expect(remote.medicinesByUser[uid], isNull);
        expect(remote.profilesByUser[uid], isNull);
        expect(
          container.read(medicineRepositoryProvider).getAllMedicines(),
          isEmpty,
        );
      },
    );

    test(
      'password reset and offline guest restoration fallback work reliably',
      () async {
        final authCtrl = container.read(authControllerProvider.notifier);
        await authCtrl.sendPasswordResetEmail('  reset@meditick.app ');
        expect(fakeAuth.lastPasswordResetEmail, 'reset@meditick.app');

        // Simulate offline guest session persistence across restart
        await container
            .read(settingsRepositoryProvider)
            .setGuestSessionActive(true);
        fakeAuth.failOffline = true;
        await authCtrl.initializeSession();
        final restored = container.read(authControllerProvider);
        expect(restored.status, AuthStatus.guest);
        expect(restored.isOfflineFallback, isTrue);
      },
    );
  });
}
