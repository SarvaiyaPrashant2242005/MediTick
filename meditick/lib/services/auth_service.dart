import 'package:firebase_auth/firebase_auth.dart';
import 'package:meditick/services/firebase_service.dart';

class AuthUserInfo {
  const AuthUserInfo({
    required this.uid,
    required this.isAnonymous,
    this.email,
  });

  final String uid;
  final bool isAnonymous;
  final String? email;
}

class AuthService {
  AuthService(this._firebaseService, {FirebaseAuth? firebaseAuth})
    : _firebaseAuthOverride = firebaseAuth;

  final FirebaseService _firebaseService;
  final FirebaseAuth? _firebaseAuthOverride;

  FirebaseAuth? get _auth {
    if (_firebaseAuthOverride != null) return _firebaseAuthOverride;
    if (!_firebaseService.isInitialized) return null;
    return FirebaseAuth.instance;
  }

  AuthUserInfo? get currentUser {
    final user = _auth?.currentUser;
    if (user == null) return null;
    return AuthUserInfo(
      uid: user.uid,
      isAnonymous: user.isAnonymous,
      email: user.email,
    );
  }

  String? get currentUserId => _auth?.currentUser?.uid;
  bool get isAuthenticated => _auth?.currentUser != null;

  Stream<AuthUserInfo?> authStateChanges() {
    final auth = _auth;
    if (auth == null) {
      return Stream<AuthUserInfo?>.value(null);
    }
    return auth.authStateChanges().map((user) {
      if (user == null) return null;
      return AuthUserInfo(
        uid: user.uid,
        isAnonymous: user.isAnonymous,
        email: user.email,
      );
    });
  }

  /// Ensures a user-scoped UID exists via anonymous authentication when
  /// online. Fails gracefully when offline so Hive remains fully functional.
  Future<AuthUserInfo?> ensureSignedInAnonymously() async {
    final auth = _auth;
    if (auth == null) return null;

    final existing = auth.currentUser;
    if (existing != null) {
      return AuthUserInfo(
        uid: existing.uid,
        isAnonymous: existing.isAnonymous,
        email: existing.email,
      );
    }

    try {
      final credential = await auth.signInAnonymously();
      final user = credential.user;
      if (user == null) return null;
      return AuthUserInfo(
        uid: user.uid,
        isAnonymous: user.isAnonymous,
        email: user.email,
      );
    } catch (_) {
      return null;
    }
  }

  Future<AuthUserInfo?> linkOrCreateEmailAccount({
    required String email,
    required String password,
  }) async {
    final auth = _auth;
    if (auth == null) {
      throw StateError('Firebase is not initialized.');
    }

    final trimmedEmail = email.trim();
    final current = auth.currentUser;

    if (current != null && current.isAnonymous) {
      final cred = EmailAuthProvider.credential(
        email: trimmedEmail,
        password: password,
      );
      final result = await current.linkWithCredential(cred);
      final user = result.user;
      if (user == null) return null;
      return AuthUserInfo(
        uid: user.uid,
        isAnonymous: user.isAnonymous,
        email: user.email,
      );
    }

    final result = await auth.createUserWithEmailAndPassword(
      email: trimmedEmail,
      password: password,
    );
    final user = result.user;
    if (user == null) return null;
    return AuthUserInfo(
      uid: user.uid,
      isAnonymous: user.isAnonymous,
      email: user.email,
    );
  }

  Future<AuthUserInfo?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final auth = _auth;
    if (auth == null) {
      throw StateError('Firebase is not initialized.');
    }

    final result = await auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final user = result.user;
    if (user == null) return null;
    return AuthUserInfo(
      uid: user.uid,
      isAnonymous: user.isAnonymous,
      email: user.email,
    );
  }

  Future<void> signOut() async {
    await _auth?.signOut();
  }
}
