import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:meditick/services/firebase_service.dart';

class AuthUserInfo {
  const AuthUserInfo({
    required this.uid,
    required this.isAnonymous,
    this.email,
    this.displayName,
    this.photoUrl,
    this.emailVerified = true,
    this.createdAt,
  });

  final String uid;
  final bool isAnonymous;
  final String? email;
  final String? displayName;
  final String? photoUrl;
  final bool emailVerified;
  final DateTime? createdAt;
}

class AuthException implements Exception {
  const AuthException({required this.code, required this.message});

  final String code;
  final String message;

  @override
  String toString() => message;
}

class AuthService {
  AuthService(this._firebaseService, {FirebaseAuth? firebaseAuth})
    : _firebaseAuthOverride = firebaseAuth;

  static const Duration _authTimeout = Duration(seconds: 20);

  final FirebaseService _firebaseService;
  final FirebaseAuth? _firebaseAuthOverride;

  FirebaseAuth? get _auth {
    if (_firebaseAuthOverride != null) return _firebaseAuthOverride;
    if (!_firebaseService.isInitialized) return null;
    return FirebaseAuth.instance;
  }

  AuthUserInfo? _mapUser(User? user) {
    if (user == null) return null;
    return AuthUserInfo(
      uid: user.uid,
      isAnonymous: user.isAnonymous,
      email: user.email,
      displayName: user.displayName,
      photoUrl: user.photoURL,
      emailVerified: user.isAnonymous || user.emailVerified,
      createdAt: user.metadata.creationTime?.toUtc(),
    );
  }

  AuthUserInfo? get currentUser => _mapUser(_auth?.currentUser);

  String? get currentUserId => _auth?.currentUser?.uid;
  bool get isAuthenticated => _auth?.currentUser != null;

  Stream<AuthUserInfo?> authStateChanges() {
    final auth = _auth;
    if (auth == null) {
      return Stream<AuthUserInfo?>.value(null);
    }
    return auth.authStateChanges().map(_mapUser);
  }

  Stream<AuthUserInfo?> userChanges() {
    final auth = _auth;
    if (auth == null) {
      return Stream<AuthUserInfo?>.value(null);
    }
    return auth.userChanges().map(_mapUser);
  }

  /// Ensures a user-scoped UID exists via anonymous authentication when
  /// online. Fails gracefully when offline so Hive remains fully functional.
  Future<AuthUserInfo?> ensureSignedInAnonymously() async {
    final auth = _auth;
    if (auth == null) return null;

    final existing = auth.currentUser;
    if (existing != null) {
      return _mapUser(existing);
    }

    try {
      final credential = await auth.signInAnonymously();
      return _mapUser(credential.user);
    } catch (_) {
      return null;
    }
  }

  /// Explicit guest login used when the user chooses "Continue as Guest".
  Future<AuthUserInfo> signInAsGuest() async {
    final auth = _auth;
    if (auth == null) {
      throw const AuthException(
        code: 'firebase-unavailable',
        message:
            'Cloud services are unavailable right now. You can continue offline.',
      );
    }

    final existing = auth.currentUser;
    if (existing != null) {
      return _mapUser(existing)!;
    }

    try {
      final credential = await auth.signInAnonymously();
      final mapped = _mapUser(credential.user);
      if (mapped == null) {
        throw const AuthException(
          code: 'unknown',
          message: 'Unable to start guest session. Please try again.',
        );
      }
      return mapped;
    } on FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e);
    }
  }

  Future<AuthUserInfo> registerWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final auth = _auth;
    if (auth == null) {
      throw const AuthException(
        code: 'firebase-unavailable',
        message: 'Authentication service is unavailable while offline.',
      );
    }

    final normalizedEmail = email.trim().toLowerCase();
    try {
      final result = await auth
          .createUserWithEmailAndPassword(
            email: normalizedEmail,
            password: password,
          )
          .timeout(
            _authTimeout,
            onTimeout: () => throw const AuthException(
              code: 'timeout',
              message:
                  'Request timed out. Please check your internet connection.',
            ),
          );
      final user = result.user;
      if (user == null) {
        throw const AuthException(
          code: 'unknown',
          message: 'Account creation failed. Please try again.',
        );
      }
      await user.updateDisplayName(fullName.trim());
      if (!user.emailVerified) {
        unawaited(user.sendEmailVerification().catchError((_) {}));
      }
      await user.reload();
      return _mapUser(auth.currentUser ?? user)!;
    } on FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e);
    }
  }

  /// Links the active anonymous Firebase user to Email/Password credentials,
  /// preserving the exact UID and all existing Firestore/Hive data.
  Future<AuthUserInfo> linkAnonymousWithEmail({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final auth = _auth;
    if (auth == null) {
      throw const AuthException(
        code: 'firebase-unavailable',
        message: 'Authentication service is unavailable while offline.',
      );
    }

    final current = auth.currentUser;
    if (current == null || !current.isAnonymous) {
      return registerWithEmail(
        fullName: fullName,
        email: email,
        password: password,
      );
    }

    final normalizedEmail = email.trim().toLowerCase();
    try {
      final cred = EmailAuthProvider.credential(
        email: normalizedEmail,
        password: password,
      );
      final result = await current
          .linkWithCredential(cred)
          .timeout(
            _authTimeout,
            onTimeout: () => throw const AuthException(
              code: 'timeout',
              message:
                  'Request timed out. Please check your internet connection.',
            ),
          );
      final user = result.user ?? current;
      await user.updateDisplayName(fullName.trim());
      if (!user.emailVerified) {
        unawaited(user.sendEmailVerification().catchError((_) {}));
      }
      await user.reload();
      return _mapUser(auth.currentUser ?? user)!;
    } on FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e);
    }
  }

  Future<AuthUserInfo?> linkOrCreateEmailAccount({
    required String email,
    required String password,
    String fullName = 'MediTick User',
  }) async {
    final current = _auth?.currentUser;
    if (current != null && current.isAnonymous) {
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

  Future<AuthUserInfo?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final auth = _auth;
    if (auth == null) {
      throw const AuthException(
        code: 'firebase-unavailable',
        message: 'Authentication service is unavailable while offline.',
      );
    }

    try {
      final result = await auth
          .signInWithEmailAndPassword(
            email: email.trim().toLowerCase(),
            password: password,
          )
          .timeout(
            _authTimeout,
            onTimeout: () => throw const AuthException(
              code: 'timeout',
              message:
                  'Login timed out. Please check your internet connection.',
            ),
          );
      return _mapUser(result.user);
    } on FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e);
    }
  }

  Future<void> sendPasswordResetEmail(String email) async {
    final auth = _auth;
    if (auth == null) {
      throw const AuthException(
        code: 'firebase-unavailable',
        message: 'Password reset requires an internet connection.',
      );
    }

    try {
      await auth
          .sendPasswordResetEmail(email: email.trim().toLowerCase())
          .timeout(
            _authTimeout,
            onTimeout: () => throw const AuthException(
              code: 'timeout',
              message:
                  'Reset request timed out. Please check your internet connection.',
            ),
          );
    } on FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e);
    }
  }

  Future<void> sendEmailVerification() async {
    final user = _auth?.currentUser;
    if (user == null || user.isAnonymous || user.emailVerified) return;
    try {
      await user.sendEmailVerification();
    } on FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e);
    }
  }

  Future<AuthUserInfo?> reloadCurrentUser() async {
    final auth = _auth;
    final user = auth?.currentUser;
    if (auth == null || user == null) return null;
    try {
      await user.reload();
      return _mapUser(auth.currentUser ?? user);
    } on FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e);
    }
  }

  Future<AuthUserInfo?> updateProfile({
    String? fullName,
    String? photoUrl,
  }) async {
    final auth = _auth;
    final user = auth?.currentUser;
    if (auth == null || user == null) {
      throw const AuthException(
        code: 'unauthenticated',
        message: 'Sign in to update your profile.',
      );
    }

    try {
      if (fullName != null) {
        await user.updateDisplayName(fullName.trim());
      }
      if (photoUrl != null) {
        await user.updatePhotoURL(
          photoUrl.trim().isEmpty ? null : photoUrl.trim(),
        );
      }
      await user.reload();
      return _mapUser(auth.currentUser ?? user);
    } on FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e);
    }
  }

  Future<void> reauthenticateWithPassword(String password) async {
    final auth = _auth;
    final user = auth?.currentUser;
    if (auth == null || user == null || user.email == null) {
      throw const AuthException(
        code: 'unauthenticated',
        message: 'No signed-in email account found.',
      );
    }

    try {
      final cred = EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );
      await user.reauthenticateWithCredential(cred);
    } on FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e);
    }
  }

  Future<void> deleteCurrentAuthUser() async {
    final user = _auth?.currentUser;
    if (user == null) {
      throw const AuthException(
        code: 'unauthenticated',
        message: 'No authenticated user to delete.',
      );
    }

    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      throw mapFirebaseAuthException(e);
    }
  }

  Future<void> signOut() async {
    await _auth?.signOut();
  }

  static AuthException mapFirebaseAuthException(FirebaseAuthException e) {
    final message = switch (e.code) {
      'invalid-email' => 'Please enter a valid email address.',
      'user-not-found' =>
        'Account with this email is not registered yet. Please create an account first.',
      'wrong-password' =>
        'Incorrect password. Please try again or use Forgot Password.',
      'invalid-credential' =>
        'Incorrect email or password, or no account exists with this email. Please verify or register.',
      'email-already-in-use' || 'credential-already-in-use' =>
        'An account with this email address already exists.',
      'weak-password' =>
        'Please choose a stronger password (at least 8 chars with uppercase, lowercase, number, and symbol).',
      'user-disabled' =>
        'This account has been disabled. Please contact support.',
      'too-many-requests' =>
        'Too many attempts. Please wait a moment and try again.',
      '400' || 'invalid-argument' =>
        'Invalid request format (400). Please check your entered details.',
      '401' || 'unauthenticated' =>
        'Authentication required (401). Please sign in again.',
      '403' || 'permission-denied' || 'app-not-authorized' =>
        'Access denied (403). Your account or app lacks permission for this action.',
      '500' || '503' || 'unavailable' =>
        'Service temporarily unavailable (500). Please try again shortly.',
      'timeout' =>
        'Request timed out. Please check your internet connection and try again.',
      'network-request-failed' =>
        'Network error. Please check your internet connection and try again.',
      'requires-recent-login' =>
        'For your security, please enter your password again to continue.',
      'operation-not-allowed' =>
        'This sign-in method is currently not enabled.',
      'internal-error'
          when (e.message ?? '').contains('CONFIGURATION_NOT_FOUND') =>
        'Firebase Authentication is not fully configured yet. Please enable Email/Password & Anonymous sign-in in Firebase Console and register your Android SHA-1 key.',
      _ => e.message ?? 'Authentication failed. Please try again.',
    };
    return AuthException(code: e.code, message: message);
  }
}
