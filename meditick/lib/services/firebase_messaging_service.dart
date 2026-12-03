import 'dart:async';

import 'package:firebase_core/firebase_core.dart' as fc;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:meditick/firebase_options.dart';
import 'package:meditick/models/device_registration.dart';
import 'package:meditick/repositories/settings_repository.dart';
import 'package:meditick/services/auth_service.dart';
import 'package:meditick/services/firebase_service.dart';
import 'package:meditick/services/firestore_service.dart';
import 'package:meditick/services/notification_service.dart';

/// Top-level FCM background handler.
/// Initializes Firebase safely and performs only lightweight event handling
/// without heavy Hive/Firestore synchronization.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (fc.Firebase.apps.isEmpty) {
    try {
      await fc.Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } catch (_) {
      // Ignore if already initialized or unsupported on current target.
    }
  }
  // Lightweight event acknowledgement only; avoid heavy DB/sync work here.
  debugPrint('FCM background message received: ${message.messageId}');
}

class MessagingState {
  const MessagingState({
    this.isInitialized = false,
    this.permissionStatus = AuthorizationStatus.notDetermined,
    this.fcmToken,
    this.lastMessageTitle,
    this.lastError,
  });

  final bool isInitialized;
  final AuthorizationStatus permissionStatus;
  final String? fcmToken;
  final String? lastMessageTitle;
  final String? lastError;

  bool get isAuthorized =>
      permissionStatus == AuthorizationStatus.authorized ||
      permissionStatus == AuthorizationStatus.provisional;

  MessagingState copyWith({
    bool? isInitialized,
    AuthorizationStatus? permissionStatus,
    String? fcmToken,
    bool clearToken = false,
    String? lastMessageTitle,
    String? lastError,
    bool clearError = false,
  }) {
    return MessagingState(
      isInitialized: isInitialized ?? this.isInitialized,
      permissionStatus: permissionStatus ?? this.permissionStatus,
      fcmToken: clearToken ? null : (fcmToken ?? this.fcmToken),
      lastMessageTitle: lastMessageTitle ?? this.lastMessageTitle,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

class FcmNavigationEvent {
  const FcmNavigationEvent({required this.route, this.messageId});

  final String route;
  final String? messageId;
}

abstract class MessagingGateway {
  Future<NotificationSettings> requestPermission();
  Future<NotificationSettings> getNotificationSettings();
  Future<void> register();
  Future<void> unregister();
  Stream<String> get onRegistered;
  Stream<String> get onUnregistered;
  Stream<RemoteMessage> get onMessage;
  Stream<RemoteMessage> get onMessageOpenedApp;
  Future<RemoteMessage?> getInitialMessage();
}

class FlutterMessagingGateway implements MessagingGateway {
  FlutterMessagingGateway({FirebaseMessaging? messaging})
    : _messaging = messaging ?? FirebaseMessaging.instance;

  final FirebaseMessaging _messaging;

  @override
  Future<NotificationSettings> requestPermission() {
    return _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
  }

  @override
  Future<NotificationSettings> getNotificationSettings() {
    return _messaging.getNotificationSettings();
  }

  @override
  Future<void> register() => _messaging.register();

  @override
  Future<void> unregister() => _messaging.unregister();

  @override
  Stream<String> get onRegistered => _messaging.onRegistered;

  @override
  Stream<String> get onUnregistered => _messaging.onUnregistered;

  @override
  Stream<RemoteMessage> get onMessage => FirebaseMessaging.onMessage;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp =>
      FirebaseMessaging.onMessageOpenedApp;

  @override
  Future<RemoteMessage?> getInitialMessage() => _messaging.getInitialMessage();
}

class FirebaseMessagingService {
  FirebaseMessagingService({
    required FirebaseService firebaseService,
    required AuthService authService,
    required RemoteDataSource remoteDataSource,
    required SettingsRepository settingsRepository,
    required this.notificationService,
    MessagingGateway? gateway,
    this.onRemoteSyncRequested,
  }) : _firebase = firebaseService,
       _auth = authService,
       _remote = remoteDataSource,
       _settingsRepo = settingsRepository,
       _gatewayOverride = gateway;

  final FirebaseService _firebase;
  final AuthService _auth;
  final RemoteDataSource _remote;
  final SettingsRepository _settingsRepo;
  final NotificationService notificationService;
  final MessagingGateway? _gatewayOverride;
  final Future<void> Function()? onRemoteSyncRequested;

  MessagingGateway? _resolvedGateway;
  MessagingGateway? get _gateway {
    if (_gatewayOverride != null) return _gatewayOverride;
    if (!_firebase.isInitialized) return null;
    return _resolvedGateway ??= FlutterMessagingGateway();
  }

  final StreamController<MessagingState> _stateController =
      StreamController<MessagingState>.broadcast();
  final StreamController<FcmNavigationEvent> _navController =
      StreamController<FcmNavigationEvent>.broadcast();

  MessagingState _state = const MessagingState();
  MessagingState get currentState => _state;
  Stream<MessagingState> get stateStream {
    return Stream<MessagingState>.multi((controller) {
      controller.add(_state);
      final sub = _stateController.stream.listen(
        (event) {
          if (!controller.isClosed) controller.add(event);
        },
        onError: controller.addError,
        onDone: controller.close,
      );
      controller.onCancel = sub.cancel;
    });
  }

  Stream<FcmNavigationEvent> get navigationEvents => _navController.stream;

  StreamSubscription<String>? _registeredSub;
  StreamSubscription<String>? _unregisteredSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  bool _initialized = false;

  void _emit(MessagingState next) {
    _state = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  Future<void> initialize() async {
    if (_initialized) return;

    final gateway = _gateway;
    if (gateway == null) {
      _emit(
        _state.copyWith(
          isInitialized: false,
          lastError: 'Firebase is not initialized; FCM disabled.',
        ),
      );
      return;
    }

    try {
      if (_gatewayOverride == null) {
        FirebaseMessaging.onBackgroundMessage(
          firebaseMessagingBackgroundHandler,
        );
      }

      final storedToken = _settingsRepo.getSettings().fcmToken;
      final notifSettings = await gateway.getNotificationSettings();
      _emit(
        _state.copyWith(
          isInitialized: true,
          permissionStatus: notifSettings.authorizationStatus,
          fcmToken: storedToken,
          clearError: true,
        ),
      );

      _registeredSub = gateway.onRegistered.listen((newToken) {
        unawaited(_handleToken(newToken));
      });

      _unregisteredSub = gateway.onUnregistered.listen((_) {
        unawaited(_handleUnregistered());
      });

      _foregroundSub = gateway.onMessage.listen((message) {
        unawaited(handleForegroundMessage(message));
      });

      _openedAppSub = gateway.onMessageOpenedApp.listen((message) {
        handleNotificationTap(message);
      });

      final initialMessage = await gateway.getInitialMessage();
      if (initialMessage != null) {
        handleNotificationTap(initialMessage);
      }

      if (_settingsRepo.getSettings().fcmEnabled) {
        await refreshAndRegisterToken();
      }

      _initialized = true;
    } catch (e) {
      _emit(_state.copyWith(isInitialized: false, lastError: e.toString()));
    }
  }

  Future<AuthorizationStatus> requestPermission() async {
    final gateway = _gateway;
    if (gateway == null) return AuthorizationStatus.denied;
    try {
      final result = await gateway.requestPermission();
      _emit(
        _state.copyWith(
          permissionStatus: result.authorizationStatus,
          clearError: true,
        ),
      );
      if (result.authorizationStatus == AuthorizationStatus.authorized ||
          result.authorizationStatus == AuthorizationStatus.provisional) {
        await refreshAndRegisterToken();
      }
      return result.authorizationStatus;
    } catch (e) {
      _emit(_state.copyWith(lastError: e.toString()));
      return _state.permissionStatus;
    }
  }

  Future<String?> refreshAndRegisterToken() async {
    final gateway = _gateway;
    if (gateway == null) return null;
    if (!_settingsRepo.getSettings().fcmEnabled) return null;

    try {
      final tokenCompleter = Completer<String?>();
      late final StreamSubscription<String> sub;
      sub = gateway.onRegistered.listen((token) {
        if (!tokenCompleter.isCompleted) {
          tokenCompleter.complete(token);
        }
      });

      await gateway.register();

      String? token;
      try {
        token = await tokenCompleter.future.timeout(
          const Duration(seconds: 5),
          onTimeout: () => _settingsRepo.getSettings().fcmToken,
        );
      } finally {
        await sub.cancel();
      }

      if (token != null && token.isNotEmpty) {
        await _handleToken(token);
      }
      return token;
    } catch (e) {
      _emit(_state.copyWith(lastError: e.toString()));
      return null;
    }
  }

  Future<void> _handleToken(String? token) async {
    if (token == null || token.trim().isEmpty) return;
    await _settingsRepo.updateLocalFcmToken(token);
    _emit(_state.copyWith(fcmToken: token, clearError: true));
    await registerDeviceIfAuthenticated(token);
  }

  Future<void> _handleUnregistered() async {
    await _settingsRepo.updateLocalFcmToken(null);
    _emit(_state.copyWith(clearToken: true));
  }

  /// Registers the FCM device token ONLY in a user-scoped Firestore path
  /// (`users/{userId}/devices/{deviceId}`) when authenticated & FCM enabled.
  Future<void> registerDeviceIfAuthenticated([String? tokenOverride]) async {
    final settings = _settingsRepo.getSettings();
    final userId = _auth.currentUserId;
    if (userId == null) return;

    final token = tokenOverride ?? settings.fcmToken ?? _state.fcmToken;
    if (!settings.fcmEnabled) {
      await _safeClearRemoteToken(userId, settings.deviceId);
      return;
    }
    if (token == null || token.isEmpty) return;

    final now = DateTime.now().toUtc();
    final device = DeviceRegistration(
      deviceId: settings.deviceId,
      platform: defaultTargetPlatform.name,
      fcmToken: token,
      fcmEnabled: settings.fcmEnabled,
      createdAt: now,
      updatedAt: now,
    );

    try {
      await _remote.upsertDevice(userId, device);
    } catch (e) {
      _emit(_state.copyWith(lastError: e.toString()));
    }
  }

  Future<void> setFcmEnabled(bool enabled) async {
    await _settingsRepo.updatePreferences(fcmEnabled: enabled);
    if (enabled) {
      await refreshAndRegisterToken();
    } else {
      await cleanupToken();
    }
  }

  /// Cleans up remote & local FCM token without affecting local reminders.
  Future<void> cleanupToken() async {
    final settings = _settingsRepo.getSettings();
    final userId = _auth.currentUserId;
    if (userId != null) {
      await _safeClearRemoteToken(userId, settings.deviceId);
    }
    await _settingsRepo.updateLocalFcmToken(null);
    try {
      await _gateway?.unregister();
    } catch (_) {
      // Ignore if unregistration fails while offline.
    }
    _emit(_state.copyWith(clearToken: true));
  }

  Future<void> _safeClearRemoteToken(String userId, String deviceId) async {
    try {
      await _remote.clearDeviceToken(userId, deviceId);
    } catch (_) {
      // Will reconcile when back online.
    }
  }

  Future<void> handleForegroundMessage(RemoteMessage message) async {
    if (!_settingsRepo.getSettings().fcmEnabled) return;

    // Prefer generic privacy-safe notification copy so sensitive medication
    // details are not exposed through remote push payloads.
    final title = message.notification?.title ?? 'MediTick Update';
    final body =
        message.notification?.body ??
        'You have a new update in your MediTick account.';
    final route = message.data['route'] as String? ?? '/dashboard';

    _emit(_state.copyWith(lastMessageTitle: title));
    await notificationService.showFcmNotification(
      title: title,
      body: body,
      route: route,
    );

    if (message.data['action'] == 'sync' && onRemoteSyncRequested != null) {
      await onRemoteSyncRequested!();
    }
  }

  void handleNotificationTap(RemoteMessage message) {
    final route = message.data['route'] as String? ?? '/dashboard';
    if (!_navController.isClosed) {
      _navController.add(
        FcmNavigationEvent(route: route, messageId: message.messageId),
      );
    }
  }

  Future<void> dispose() async {
    await _registeredSub?.cancel();
    await _unregisteredSub?.cancel();
    await _foregroundSub?.cancel();
    await _openedAppSub?.cancel();
    await _stateController.close();
    await _navController.close();
  }
}
