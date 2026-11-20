import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Local notification bridge.
///
/// Firebase Cloud Messaging was removed for the production release, so this
/// service only handles local notification setup. The class surface used by
/// `main.dart` (constructor, `attachUser`, `detachUser`) is preserved so app
/// wiring stays unchanged; push (FCM) delivery is disabled by design.
class PushNotificationService {
  PushNotificationService();

  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  String? _userId;

  static Future<void> _initLocalNotifications() async {
    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(),
    );
    await _localNotifications.initialize(settings: settings);
  }

  /// One-time setup for local notifications, including the Android 13+
  /// runtime permission prompt.
  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    await _initLocalNotifications();
    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  /// Kept for app-wiring compatibility. Without FCM there are no device
  /// tokens to register, so this only ensures local notifications are ready.
  Future<void> attachUser(String userId) async {
    if (_userId == userId) return;
    _userId = userId;
    try {
      await initialize();
    } catch (_) {
      // Notification setup must never throw into app flows.
    }
  }

  Future<void> detachUser() async {
    _userId = null;
  }
}
