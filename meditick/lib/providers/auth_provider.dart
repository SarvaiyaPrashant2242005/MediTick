import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meditick/models/auth_state.dart';
import 'package:meditick/models/dose_record.dart';
import 'package:meditick/models/medicine.dart';
import 'package:meditick/models/sync_operation.dart';
import 'package:meditick/models/sync_status.dart';
import 'package:meditick/models/user_profile.dart';
import 'package:meditick/providers/service_providers.dart';
import 'package:meditick/services/auth_service.dart';

class GuestDataSnapshot {
  const GuestDataSnapshot({required this.medicines, required this.doses});

  final List<Medicine> medicines;
  final List<DoseRecord> doses;

  bool get isEmpty => medicines.isEmpty && doses.isEmpty;
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends Notifier<AuthState> {
  StreamSubscription<AuthUserInfo?>? _authSub;
  GuestDataSnapshot? _pendingGuestSnapshot;

  GuestDataSnapshot? get pendingGuestSnapshot => _pendingGuestSnapshot;

  @override
  AuthState build() {
    ref.onDispose(() {
      unawaited(_authSub?.cancel());
    });
    return const AuthState(status: AuthStatus.initializing);
  }

  /// Restores Firebase auth session & local guest preferences at startup.
  /// Holds [AuthStatus.initializing] for at least [minimumSplashDuration] so
  /// the Splash screen renders smoothly on cold launch.
  Future<void> initializeSession({
    Duration minimumSplashDuration = Duration.zero,
  }) async {
    final splashHold = minimumSplashDuration > Duration.zero
        ? Future<void>.delayed(minimumSplashDuration)
        : Future<void>.value();

    final authService = ref.read(authServiceProvider);
    final settingsRepo = ref.read(settingsRepositoryProvider);

    // Check connectivity & notification permissions up front alongside session restoration.
    unawaited(
      ref
          .read(connectivityServiceProvider)
          .checkStatus()
          .then<void>((_) {}, onError: (_) {}),
    );
    unawaited(
      ref
          .read(notificationServiceProvider)
          .getPermissionStatus()
          .then<void>((_) {}, onError: (_) {}),
    );

    final current = authService.currentUser;
    if (current != null) {
      await Future.wait([_applySignedInUser(current), splashHold]);
      if (!ref.mounted) return;
      _authSub ??= authService.userChanges().listen(_onFirebaseUserChanged);
      return;
    }

    // If user previously chose guest mode while offline (so Firebase anonymous
    // user wasn't created yet), keep offline guest mode usable without blocking.
    if (settingsRepo.isGuestSessionActive) {
      final restoredGuest = await authService.ensureSignedInAnonymously();
      await splashHold;
      if (!ref.mounted) return;
      if (restoredGuest != null) {
        await _applySignedInUser(restoredGuest);
      } else {
        state = AuthState(
          status: AuthStatus.guest,
          isOfflineFallback: true,
          profile: UserProfile(
            uid: settingsRepo.activeAccountUid ?? 'local_guest',
            fullName: 'Guest User',
            isAnonymous: true,
            createdAt: settingsRepo.getSettings().createdAt,
            updatedAt: settingsRepo.getSettings().updatedAt,
          ),
        );
      }
      _authSub ??= authService.userChanges().listen(_onFirebaseUserChanged);
      return;
    }

    await splashHold;
    if (!ref.mounted) return;
    _authSub ??= authService.userChanges().listen(_onFirebaseUserChanged);
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  void _onFirebaseUserChanged(AuthUserInfo? user) {
    if (state.status == AuthStatus.signingIn ||
        state.status == AuthStatus.signingOut) {
      return;
    }
    if (user == null) {
      final settingsRepo = ref.read(settingsRepositoryProvider);
      if (settingsRepo.isGuestSessionActive && state.isOfflineFallback) {
        return;
      }
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }
    unawaited(_applySignedInUser(user));
  }

  Future<void> _applySignedInUser(AuthUserInfo user) async {
    if (!ref.mounted) return;
    final settingsRepo = ref.read(settingsRepositoryProvider);
    final remote = ref.read(remoteDataSourceProvider);

    await settingsRepo.setGuestSessionActive(user.isAnonymous);
    await settingsRepo.setActiveAccountUid(user.uid);
    if (!ref.mounted) return;

    UserProfile? profile;
    try {
      profile = await remote.fetchUserProfile(user.uid);
    } catch (_) {
      // Offline or rules fallback — construct local representation safely.
    }
    if (!ref.mounted) return;

    final now = DateTime.now().toUtc();
    profile ??= UserProfile(
      uid: user.uid,
      fullName: user.isAnonymous
          ? 'Guest User'
          : (user.displayName?.trim().isNotEmpty == true
                ? user.displayName!.trim()
                : 'MediTick User'),
      email: user.email,
      photoUrl: user.photoUrl,
      isAnonymous: user.isAnonymous,
      createdAt: user.createdAt ?? now,
      updatedAt: now,
    );

    if (!user.isAnonymous) {
      try {
        await remote.upsertUserProfile(profile);
      } catch (_) {}
    }

    state = AuthState(
      status: user.isAnonymous ? AuthStatus.guest : AuthStatus.authenticated,
      user: user,
      profile: profile,
      pendingGuestMerge:
          _pendingGuestSnapshot != null && !_pendingGuestSnapshot!.isEmpty,
    );
  }

  Future<void> continueAsGuest() async {
    state = state.copyWith(status: AuthStatus.signingIn, clearError: true);
    final settingsRepo = ref.read(settingsRepositoryProvider);
    final authService = ref.read(authServiceProvider);

    await settingsRepo.setOnboardingCompleted(true);
    await settingsRepo.setGuestSessionActive(true);
    if (!ref.mounted) return;

    try {
      final user = await authService.signInAsGuest();
      await _applySignedInUser(user);
      if (!ref.mounted) return;
      unawaited(
        ref
            .read(firebaseMessagingServiceProvider)
            .registerDeviceIfAuthenticated(),
      );
      unawaited(ref.read(syncServiceProvider).syncNow());
    } on AuthException catch (e) {
      // Offline-first guarantee: guest can still use the full app offline!
      if (e.code == 'firebase-unavailable' ||
          e.code == 'network-request-failed') {
        final now = DateTime.now().toUtc();
        state = AuthState(
          status: AuthStatus.guest,
          isOfflineFallback: true,
          profile: UserProfile(
            uid: settingsRepo.activeAccountUid ?? 'local_guest',
            fullName: 'Guest User',
            isAnonymous: true,
            createdAt: now,
            updatedAt: now,
          ),
        );
      } else {
        state = state.copyWith(
          status: AuthStatus.error,
          errorMessage: e.message,
          errorCode: e.code,
        );
      }
    }
  }

  Future<bool> registerWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final wasGuest = state.isGuest;
    final previousUid = state.uid;
    state = state.copyWith(status: AuthStatus.signingIn, clearError: true);

    final authService = ref.read(authServiceProvider);
    final settingsRepo = ref.read(settingsRepositoryProvider);
    final remote = ref.read(remoteDataSourceProvider);

    try {
      await settingsRepo.setOnboardingCompleted(true);
      final AuthUserInfo user;
      if (wasGuest && authService.currentUser?.isAnonymous == true) {
        // Critical: Link credentials on the existing anonymous user so UID &
        // all Hive/Firestore records stay intact!
        user = await authService.linkAnonymousWithEmail(
          fullName: fullName,
          email: email,
          password: password,
        );
      } else {
        user = await authService.registerWithEmail(
          fullName: fullName,
          email: email,
          password: password,
        );
        // Ensure any prior registered user's data is isolated if switching accounts.
        if (previousUid != null && !wasGuest && previousUid != user.uid) {
          await _clearLocalUserData();
        }
      }

      final now = DateTime.now().toUtc();
      final normalizedEmail = (user.email ?? email).trim().toLowerCase();
      final profile = UserProfile(
        uid: user.uid,
        fullName: fullName.trim(),
        email: normalizedEmail,
        photoUrl: user.photoUrl,
        isAnonymous: false,
        createdAt: user.createdAt ?? now,
        updatedAt: now,
      );

      try {
        await remote.upsertUserProfile(profile);
      } catch (_) {}

      await settingsRepo.setGuestSessionActive(false);
      await settingsRepo.setActiveAccountUid(user.uid);

      state = AuthState(
        status: AuthStatus.authenticated,
        user: user,
        profile: profile,
      );

      unawaited(
        ref
            .read(firebaseMessagingServiceProvider)
            .registerDeviceIfAuthenticated(),
      );
      unawaited(ref.read(syncServiceProvider).syncNow());
      return true;
    } on AuthException catch (e) {
      if (wasGuest &&
          (e.code == 'credential-already-in-use' ||
              e.code == 'email-already-in-use')) {
        // Capture guest data safely without discarding it!
        _captureGuestSnapshotIfAny();
        state = state.copyWith(
          status: AuthStatus.guest,
          errorCode: e.code,
          errorMessage:
              'This email already belongs to an existing MediTick account. Sign in to load your cloud data and merge your local guest medicines.',
        );
      } else {
        state = state.copyWith(
          status: wasGuest ? AuthStatus.guest : AuthStatus.error,
          errorCode: e.code,
          errorMessage: e.message,
        );
      }
      return false;
    } catch (e) {
      state = state.copyWith(
        status: wasGuest ? AuthStatus.guest : AuthStatus.error,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  Future<bool> signInWithEmail({
    required String email,
    required String password,
    bool preserveGuestForMerge = false,
  }) async {
    final wasGuest = state.isGuest || preserveGuestForMerge;
    final previousUid = ref.read(settingsRepositoryProvider).activeAccountUid;
    if (wasGuest) {
      _captureGuestSnapshotIfAny();
    }

    state = state.copyWith(status: AuthStatus.signingIn, clearError: true);

    final authService = ref.read(authServiceProvider);
    final settingsRepo = ref.read(settingsRepositoryProvider);

    try {
      await settingsRepo.setOnboardingCompleted(true);
      final user = await authService.signInWithEmail(
        email: email,
        password: password,
      );
      if (user == null) {
        state = state.copyWith(
          status: wasGuest ? AuthStatus.guest : AuthStatus.error,
          errorMessage: 'Unable to sign in. Please try again.',
        );
        return false;
      }

      // Account isolation: never expose previous user's local records to a
      // different account! (Guest records were snapshotted above for controlled merge.)
      if (previousUid != null && previousUid != user.uid) {
        await _clearLocalUserData();
      }

      await settingsRepo.setGuestSessionActive(false);
      await settingsRepo.setActiveAccountUid(user.uid);
      await _applySignedInUser(user);

      await ref.read(syncServiceProvider).syncNow();
      await ref.read(notificationServiceProvider).reconcileReminders();
      unawaited(
        ref
            .read(firebaseMessagingServiceProvider)
            .registerDeviceIfAuthenticated(),
      );

      if (_pendingGuestSnapshot != null && !_pendingGuestSnapshot!.isEmpty) {
        state = state.copyWith(pendingGuestMerge: true);
      }
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        status: wasGuest ? AuthStatus.guest : AuthStatus.error,
        errorCode: e.code,
        errorMessage: e.message,
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        status: wasGuest ? AuthStatus.guest : AuthStatus.error,
        errorMessage: e.toString(),
      );
      return false;
    }
  }

  void _captureGuestSnapshotIfAny() {
    final medRepo = ref.read(medicineRepositoryProvider);
    final doseRepo = ref.read(doseRepositoryProvider);
    final meds = medRepo.getAllMedicines();
    final doses = doseRepo.getAllDoses();
    if (meds.isNotEmpty || doses.isNotEmpty) {
      _pendingGuestSnapshot = GuestDataSnapshot(medicines: meds, doses: doses);
    }
  }

  /// Controlled merge of guest-local medicines & doses after signing into an
  /// existing account, using stable IDs and LWW conflict resolution.
  Future<void> resolvePendingGuestMerge({required bool merge}) async {
    final snapshot = _pendingGuestSnapshot;
    _pendingGuestSnapshot = null;
    state = state.copyWith(pendingGuestMerge: false);

    if (!merge || snapshot == null || snapshot.isEmpty) return;

    final medRepo = ref.read(medicineRepositoryProvider);
    final doseRepo = ref.read(doseRepositoryProvider);
    final syncRepo = ref.read(syncRepositoryProvider);
    final now = DateTime.now().toUtc();

    for (final guestMed in snapshot.medicines) {
      final existing = medRepo.getById(guestMed.id, includeDeleted: true);
      if (existing == null || guestMed.updatedAt.isAfter(existing.updatedAt)) {
        await medRepo.applyRemoteMedicine(
          guestMed.copyWith(
            syncStatus: existing == null
                ? SyncStatus.pendingCreate
                : SyncStatus.pendingUpdate,
          ),
        );
        await syncRepo.enqueue(
          entityType: SyncEntityType.medicine,
          entityId: guestMed.id,
          operationType: existing == null
              ? SyncOperationType.create
              : SyncOperationType.update,
          now: now,
        );
      }
    }

    for (final guestDose in snapshot.doses) {
      final existing = doseRepo.getById(guestDose.id, includeDeleted: true);
      if (existing == null || guestDose.updatedAt.isAfter(existing.updatedAt)) {
        await doseRepo.applyRemoteDoseRecord(
          guestDose.copyWith(
            syncStatus: existing == null
                ? SyncStatus.pendingCreate
                : SyncStatus.pendingUpdate,
          ),
        );
        await syncRepo.enqueue(
          entityType: SyncEntityType.doseRecord,
          entityId: guestDose.id,
          operationType: existing == null
              ? SyncOperationType.create
              : SyncOperationType.update,
          now: now,
        );
      }
    }

    await ref.read(notificationServiceProvider).reconcileReminders();
    await ref.read(syncServiceProvider).syncNow();
  }

  Future<void> sendPasswordResetEmail(String email) async {
    await ref.read(authServiceProvider).sendPasswordResetEmail(email);
  }

  Future<void> sendEmailVerification() async {
    await ref.read(authServiceProvider).sendEmailVerification();
  }

  Future<bool> refreshEmailVerificationStatus() async {
    final refreshed = await ref.read(authServiceProvider).reloadCurrentUser();
    if (refreshed != null) {
      state = state.copyWith(user: refreshed);
      return refreshed.emailVerified;
    }
    return state.user?.emailVerified ?? false;
  }

  Future<bool> updateProfile({
    required String fullName,
    String? photoUrl,
  }) async {
    final currentProfile = state.profile;
    final uid = state.uid;
    if (uid == null) return false;

    try {
      final updatedUser = await ref
          .read(authServiceProvider)
          .updateProfile(fullName: fullName, photoUrl: photoUrl);

      final now = DateTime.now().toUtc();
      final nextProfile =
          (currentProfile ??
                  UserProfile(
                    uid: uid,
                    fullName: fullName.trim(),
                    email: state.user?.email,
                    isAnonymous: state.isGuest,
                    createdAt: now,
                    updatedAt: now,
                  ))
              .copyWith(
                fullName: fullName.trim(),
                photoUrl: photoUrl?.trim().isEmpty == true
                    ? null
                    : photoUrl?.trim(),
                clearPhotoUrl: photoUrl != null && photoUrl.trim().isEmpty,
                updatedAt: now,
              );

      await ref.read(remoteDataSourceProvider).upsertUserProfile(nextProfile);
      state = state.copyWith(
        user: updatedUser ?? state.user,
        profile: nextProfile,
        clearError: true,
      );
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(errorCode: e.code, errorMessage: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
      return false;
    }
  }

  Future<void> signOut() async {
    state = state.copyWith(status: AuthStatus.signingOut, clearError: true);
    final settingsRepo = ref.read(settingsRepositoryProvider);

    try {
      await ref.read(firebaseMessagingServiceProvider).cleanupToken();
    } catch (_) {}

    // Preserve local medicines/doses during logout as required while clearing
    // guest flag & in-memory auth state; GoRouter blocks /home & /profile until login,
    // and switching to a different UID clears prior user's local records.
    await settingsRepo.setGuestSessionActive(false);
    await ref.read(authServiceProvider).signOut();

    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  /// Secure account deletion:
  /// 1. Reauthenticate if password provided (required by Firebase for sensitive ops).
  /// 2. Clean up FCM token & Firestore user data first (while auth token is still valid!).
  /// 3. Delete Firebase Auth user.
  /// 4. Clear local user data and cancel scheduled notifications ONLY after steps 2-3 succeed.
  Future<bool> deleteAccount({String? password}) async {
    final uid = state.uid;
    if (uid == null) return false;

    state = state.copyWith(status: AuthStatus.signingOut, clearError: true);
    final authService = ref.read(authServiceProvider);
    final remote = ref.read(remoteDataSourceProvider);
    final settingsRepo = ref.read(settingsRepositoryProvider);

    try {
      if (password != null && password.isNotEmpty) {
        await authService.reauthenticateWithPassword(password);
      }

      await ref.read(firebaseMessagingServiceProvider).cleanupToken();
      await remote.deleteUserCloudData(uid);
      await authService.deleteCurrentAuthUser();

      await _clearLocalUserData();
      await settingsRepo.setGuestSessionActive(false);
      await settingsRepo.setActiveAccountUid(null);
      await ref.read(notificationServiceProvider).reconcileReminders();

      state = const AuthState(status: AuthStatus.unauthenticated);
      return true;
    } on AuthException catch (e) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        errorCode: e.code,
        errorMessage: e.message,
      );
      return false;
    } catch (e) {
      state = state.copyWith(
        status: AuthStatus.authenticated,
        errorMessage:
            'Account deletion could not be completed cleanly: $e. Please verify your connection and try again.',
      );
      return false;
    }
  }

  Future<void> _clearLocalUserData() async {
    await ref.read(databaseServiceProvider).clearUserScopedData();
    await ref.read(settingsRepositoryProvider).clearSyncState();
  }

  void clearError() {
    if (state.errorMessage == null &&
        state.errorCode == null &&
        state.status != AuthStatus.error) {
      return;
    }
    state = state.copyWith(
      status: state.status == AuthStatus.error
          ? AuthStatus.unauthenticated
          : null,
      clearError: true,
    );
  }
}
