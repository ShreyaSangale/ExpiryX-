import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../data/notification_preferences_repository.dart';
import 'delivered_alert_store.dart';
import 'local_notification_service.dart';

/// Background FCM handler required by firebase_messaging when Firebase is
/// configured on the Android app.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Firebase options may not be present in unconfigured local builds.
  }

  final idempotencyKey = message.data['idempotency_key']?.toString();
  if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
    await DeliveredAlertStore().markDelivered(idempotencyKey);
  }
}

/// Manages Firebase Cloud Messaging (FCM) initialization, token registration,
/// and foreground duplicate suppression without crashing when Firebase is not
/// configured.
class PushNotificationService {
  PushNotificationService({
    required this.preferencesRepository,
    required this.localNotificationService,
    required DeliveredAlertStore deliveredAlertStore,
  }) : _deliveredStore = deliveredAlertStore;

  final NotificationPreferencesRepository preferencesRepository;
  final LocalNotificationService localNotificationService;
  final DeliveredAlertStore _deliveredStore;

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMessageSub;
  String? _currentToken;
  bool _initialized = false;
  bool _firebaseAvailable = false;

  bool get isAvailable => _firebaseAvailable;
  String? get currentToken => _currentToken;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _firebaseAvailable = Firebase.apps.isNotEmpty;
    } catch (error) {
      _firebaseAvailable = false;
      debugPrint(
        'Firebase Messaging not configured; push notifications skipped ($error).',
      );
      return;
    }

    if (!_firebaseAvailable) return;

    try {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();

      // Classic FCM registration tokens are active by default on Android unless
      // FID registration is explicitly opted in via AndroidManifest metadata.
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null && token.isNotEmpty) {
        _currentToken = token;
        await _syncToken(token);
      }

      // ignore: deprecated_member_use
      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        _currentToken = newToken;
        unawaited(_syncToken(newToken));
      });

      _foregroundMessageSub =
          FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
    } catch (error) {
      debugPrint('FCM setup skipped: $error');
    }
  }

  Future<void> syncCurrentToken() async {
    if (!_firebaseAvailable) return;
    // ignore: deprecated_member_use
    final token = _currentToken ?? await FirebaseMessaging.instance.getToken();
    if (token != null && token.isNotEmpty) {
      _currentToken = token;
      await _syncToken(token);
    }
  }

  Future<void> _syncToken(String token) async {
    try {
      final prefs = await preferencesRepository.getPreferences();
      final platform =
          defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
      await preferencesRepository.registerDeviceToken(
        token: token,
        platform: platform,
        timezone: prefs.timezone,
      );
    } catch (_) {
      // Ignored when unauthenticated or offline.
    }
  }

  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    final idempotencyKey = message.data['idempotency_key']?.toString();
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      final alreadyDelivered =
          await _deliveredStore.hasDelivered(idempotencyKey);
      if (alreadyDelivered) {
        return;
      }
      await _deliveredStore.markDelivered(idempotencyKey);
    }

    final title =
        message.notification?.title ?? message.data['title']?.toString();
    final body = message.notification?.body ?? message.data['body']?.toString();
    if (title == null && body == null) return;

    await localNotificationService.showImmediate(
      id: message.hashCode & 0x7fffffff,
      title: title ?? 'ExpiryX',
      body: body ?? '',
      payload: idempotencyKey,
    );
  }

  Future<void> deactivateOnSignOut() async {
    final token = _currentToken;
    if (token != null && token.isNotEmpty) {
      await preferencesRepository.deactivateDeviceToken(token);
    }
  }

  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
    await _foregroundMessageSub?.cancel();
  }
}
