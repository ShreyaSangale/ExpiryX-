import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../items/domain/item.dart';
import '../domain/expiry_alert.dart';
import '../domain/notification_preferences.dart';
import '../domain/notification_schedule_calculator.dart';
import 'delivered_alert_store.dart';

/// Contract for device-local expiry notification scheduling.
abstract class LocalNotificationService {
  Future<void> initialize({
    void Function(String? payload)? onSelectNotification,
  });

  Future<bool> requestPermissions();

  Future<void> syncItemAlerts(
    Item item,
    NotificationPreferences preferences, {
    DateTime? now,
  });

  Future<void> cancelItemAlerts(String itemId);

  Future<void> rescheduleAll(
    List<Item> items,
    NotificationPreferences preferences, {
    DateTime? now,
  });

  Future<void> cancelAll();

  Future<void> showImmediate({
    required int id,
    required String title,
    required String body,
    String? payload,
  });
}

/// Android/device implementation backed by [FlutterLocalNotificationsPlugin].
class FlutterLocalNotificationService implements LocalNotificationService {
  FlutterLocalNotificationService({
    FlutterLocalNotificationsPlugin? plugin,
    DeliveredAlertStore? deliveredAlertStore,
  })  : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
        _deliveredStore = deliveredAlertStore ?? DeliveredAlertStore();

  static const String _channelId = 'expiryx_reminders';
  static const String _channelName = 'Expiry Reminders';
  static const String _channelDescription =
      'Notifications for upcoming and expired inventory items.';

  final FlutterLocalNotificationsPlugin _plugin;
  final DeliveredAlertStore _deliveredStore;
  Future<void> checkPendingNotifications() async {
  await initialize();

  final pending = await _plugin.pendingNotificationRequests();

  debugPrint('EXPIRYX PENDING NOTIFICATIONS: ${pending.length}');

  for (final notification in pending) {
    debugPrint(
      'Pending ID: ${notification.id}, '
      'Title: ${notification.title}, '
      'Body: ${notification.body}',
    );
  }
}
  bool _initialized = false;

  NotificationDetails get _notificationDetails => const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      );

  @override
  Future<void> initialize({
    void Function(String? payload)? onSelectNotification,
  }) async {
    if (_initialized) return;
    NotificationScheduleCalculator.ensureTimeZonesInitialized();

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );

    try {
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (response) {
          onSelectNotification?.call(response.payload);
        },
      );
      _initialized = true;
    } catch (error) {
      debugPrint('Local notifications initialization skipped: $error');
    }
  }

  @override
  Future<bool> requestPermissions() async {
    await initialize();
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        final granted = await androidPlugin?.requestNotificationsPermission();
        return granted ?? true;
      }
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        final granted = await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? true;
      }
    } catch (error) {
      debugPrint('Notification permission request failed: $error');
    }
    return true;
  }

  Future<void> _scheduleAlert(ScheduledExpiryAlert alert) async {
    final location =
        NotificationScheduleCalculator.resolveLocation(alert.timezoneName);
    final tzDate = tz.TZDateTime.from(alert.scheduledAtUtc, location);

    try {
      await _plugin.zonedSchedule(
        id: alert.notificationId,
        title: alert.title,
        body: alert.body,
        scheduledDate: tzDate,
        notificationDetails: _notificationDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: alert.idempotencyKey,
      );
    } catch (_) {
      // Fall back to inexact alarm if SCHEDULE_EXACT_ALARM is denied on Android 14+.
      try {
        await _plugin.zonedSchedule(
          id: alert.notificationId,
          title: alert.title,
          body: alert.body,
          scheduledDate: tzDate,
          notificationDetails: _notificationDetails,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: alert.idempotencyKey,
        );
      } catch (error) {
        debugPrint('Failed to schedule local alert ${alert.idempotencyKey}: $error');
      }
    }

    if (alert.isDueNow) {
      await _deliveredStore.markDelivered(alert.idempotencyKey);
    }
  }

  @override
  Future<void> syncItemAlerts(
    Item item,
    NotificationPreferences preferences, {
    DateTime? now,
  }) async {
    await initialize();
    if (!_initialized) return;
    await cancelItemAlerts(item.id);

    final deliveredKeys = await _deliveredStore.getDeliveredKeys();
    final alerts = NotificationScheduleCalculator.computeAlertsForItem(
      item,
      preferences,
      now: now,
      alreadyDeliveredKeys: deliveredKeys,
    );

    for (final alert in alerts) {
      await _scheduleAlert(alert);
    }
  }

  @override
  Future<void> cancelItemAlerts(String itemId) async {
    await initialize();
    if (!_initialized) return;
    final ids = NotificationScheduleCalculator.allNotificationIdsForItem(itemId);
    for (final id in ids) {
      try {
        await _plugin.cancel(id: id);
      } catch (_) {
        // Ignore platform errors in unsupported/test environments.
      }
    }
  }

  @override
  Future<void> rescheduleAll(
    List<Item> items,
    NotificationPreferences preferences, {
    DateTime? now,
  }) async {
    await initialize();
    if (!_initialized) return;
    await cancelAll();

    final deliveredKeys = await _deliveredStore.getDeliveredKeys();
    final alerts = NotificationScheduleCalculator.computeAlertsForInventory(
      items,
      preferences,
      now: now,
      alreadyDeliveredKeys: deliveredKeys,
    );

    for (final alert in alerts) {
      await _scheduleAlert(alert);
    }
    await checkPendingNotifications();
  }

  @override
  Future<void> cancelAll() async {
    await initialize();
    if (!_initialized) return;
    try {
      await _plugin.cancelAll();
    } catch (_) {
      // Ignore platform errors in unsupported/test environments.
    }
  }

  @override
  Future<void> showImmediate({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await initialize();
    if (!_initialized) return;
    try {
      await _plugin.show(
        id: id,
        title: title,
        body: body,
        notificationDetails: _notificationDetails,
        payload: payload,
      );
    } catch (error) {
      debugPrint('Failed to show local notification: $error');
    }
  }
}
