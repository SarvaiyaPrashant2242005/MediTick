import 'package:meditick/models/user_profile.dart';
import 'package:meditick/services/auth_service.dart';

enum AuthStatus {
  initializing,
  unauthenticated,
  guest,
  authenticated,
  signingIn,
  signingOut,
  error,
}

class AuthState {
  const AuthState({
    this.status = AuthStatus.initializing,
    this.user,
    this.profile,
    this.errorMessage,
    this.errorCode,
    this.isOfflineFallback = false,
    this.pendingGuestMerge = false,
  });

  final AuthStatus status;
  final AuthUserInfo? user;
  final UserProfile? profile;
  final String? errorMessage;
  final String? errorCode;
  final bool isOfflineFallback;
  final bool pendingGuestMerge;

  bool get isBusy =>
      status == AuthStatus.initializing ||
      status == AuthStatus.signingIn ||
      status == AuthStatus.signingOut;

  bool get isGuest => status == AuthStatus.guest;
  bool get isRegistered => status == AuthStatus.authenticated;
  bool get isSignedIn => isGuest || isRegistered;

  String? get uid => user?.uid ?? profile?.uid;

  AuthState copyWith({
    AuthStatus? status,
    AuthUserInfo? user,
    bool clearUser = false,
    UserProfile? profile,
    bool clearProfile = false,
    String? errorMessage,
    bool clearError = false,
    String? errorCode,
    bool? isOfflineFallback,
    bool? pendingGuestMerge,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      profile: clearProfile ? null : (profile ?? this.profile),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
      isOfflineFallback: isOfflineFallback ?? this.isOfflineFallback,
      pendingGuestMerge: pendingGuestMerge ?? this.pendingGuestMerge,
    );
  }
}
