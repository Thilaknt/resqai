import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'api_service.dart';
import '../models/notification_model.dart';
import '../providers/notification_provider.dart';

/// Top-level background message handler for FCM
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('🔔 [FCM Background] Message received: ${message.messageId} - ${message.notification?.title}');
}

/// Service for Mobile Push Notifications via Firebase Cloud Messaging (FCM)
/// Manages:
/// - Notification permissions
/// - Device registration token retrieval
/// - Token refresh listening & backend synchronization
/// - Role-based association (ADMIN, EMERGENCY_SERVICE, RESPONDER)
/// - Foreground notification presentation & in-app synchronization
/// - Token invalidation & cleanup on logout/role switch
class PushNotificationService {
  static final PushNotificationService _instance = PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  PushNotificationService._internal();

  FirebaseMessaging? _messaging;
  String? _fcmToken;
  String _currentRole = 'CITIZEN';
  String? _currentUserId;
  String? _currentAgencyId;
  String? _currentPhone;
  String? _currentAuthToken;
  bool _isInitialized = false;

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMessageSub;
  StreamSubscription<RemoteMessage>? _messageOpenedAppSub;

  String? get fcmToken => _fcmToken;
  String get currentRole => _currentRole;
  bool get isInitialized => _isInitialized;

  /// Initialize FCM push notification service
  Future<void> initialize({
    NotificationProvider? notificationProvider,
  }) async {
    if (_isInitialized) return;

    try {
      _messaging = FirebaseMessaging.instance;

      // 1. Request notification permissions
      final settings = await _messaging!.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: true,
        provisional: false,
        sound: true,
      );

      debugPrint('🔔 Notification permission status: ${settings.authorizationStatus}');

      // 2. Retrieve initial FCM device token
      try {
        _fcmToken = await _messaging!.getToken();
        debugPrint('📱 FCM Device Token obtained: ${_fcmToken != null ? "${_fcmToken!.substring(0, 10)}..." : "null"}');
      } catch (tokenErr) {
        debugPrint('⚠️ Could not obtain FCM token (emulator or no Google Play Services): $tokenErr');
      }

      // 3. Listen for token refresh events
      _tokenRefreshSub = _messaging!.onTokenRefresh.listen((newToken) {
        _fcmToken = newToken;
        debugPrint('🔄 FCM Token refreshed: ${newToken.substring(0, 10)}...');
        syncDeviceTokenToBackend();
      });

      // 4. Foreground message listener
      _foregroundMessageSub = FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint('🔔 [FCM Foreground] Message received: ${message.notification?.title} - ${message.data}');
        
        if (notificationProvider != null) {
          final notif = NotificationModel(
            id: message.messageId ?? 'fcm_${DateTime.now().millisecondsSinceEpoch}',
            userId: _currentUserId ?? 'user',
            title: message.notification?.title ?? 'Emergency Alert',
            body: message.notification?.body ?? (message.data['severity'] ?? 'Incident Reported'),
            type: message.data['incidentType']?.toString().toLowerCase().contains('assign') ?? false
                ? 'assignment'
                : 'alert',
            createdAt: DateTime.now(),
            data: message.data,
          );
          notificationProvider.addNotification(notif);
        }
      });

      // 5. Background message handler
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      // 6. Notification tapped when app is in background
      _messageOpenedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        debugPrint('👆 Notification tapped from background: ${message.data}');
      });

      _isInitialized = true;
    } catch (e) {
      debugPrint('⚠️ PushNotificationService initialization note: $e');
    }
  }

  /// Update active user operational role and sync device token to backend
  Future<void> updateOperationalRole({
    required String role,
    String? userId,
    String? agencyId,
    String? phone,
    String? authToken,
  }) async {
    _currentRole = role.toUpperCase();
    _currentUserId = userId;
    _currentAgencyId = agencyId;
    _currentPhone = phone;
    _currentAuthToken = authToken;

    await syncDeviceTokenToBackend();
  }

  /// Register current device token with backend associating it with operational role
  Future<bool> syncDeviceTokenToBackend() async {
    if (_fcmToken == null || _fcmToken!.isEmpty) {
      debugPrint('ℹ️ No FCM token available to register with backend.');
      return false;
    }

    try {
      final success = await ApiService.registerDeviceToken(
        token: _fcmToken!,
        role: _currentRole,
        userId: _currentUserId,
        agencyId: _currentAgencyId,
        phone: _currentPhone,
        authToken: _currentAuthToken,
      );
      return success;
    } catch (e) {
      debugPrint('⚠️ Sync device token error: $e');
      return false;
    }
  }

  /// Invalidate and cleanup device token on logout
  Future<void> cleanup() async {
    _tokenRefreshSub?.cancel();
    _foregroundMessageSub?.cancel();
    _messageOpenedAppSub?.cancel();
    _fcmToken = null;
    _isInitialized = false;
  }
}
