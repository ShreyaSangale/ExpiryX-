import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../../core/utils/date_formatter.dart';
import '../../items/domain/item.dart';
import 'expiry_alert.dart';
import 'notification_preferences.dart';

/// Pure, timezone-aware engine for computing ExpiryX notification triggers,
/// deterministic local notification IDs, and idempotency keys.
class NotificationScheduleCalculator {
  NotificationScheduleCalculator._();

  static bool _timeZonesInitialized = false;

  /// Ensures the IANA timezone database is loaded once before lookups.
  static void ensureTimeZonesInitialized() {
    if (_timeZonesInitialized) return;
    tz_data.initializeTimeZones();
    _timeZonesInitialized = true;
  }

  /// Resolves an IANA [timezoneName] safely, falling back to UTC if unknown.
  static tz.Location resolveLocation(String timezoneName) {
    ensureTimeZonesInitialized();
    final trimmed = timezoneName.trim();
    if (trimmed.isEmpty) {
      return tz.UTC;
    }
    try {
      return tz.getLocation(trimmed);
    } catch (_) {
      return tz.UTC;
    }
  }

  /// Returns a list of common IANA timezone identifiers for settings selection.
  static List<String> availableTimezones() {
    ensureTimeZonesInitialized();
    final names = tz.timeZoneDatabase.locations.keys.toList()..sort();
    return names;
  }

  /// Calculates remaining calendar days between [expiryDate] and today's
  /// calendar date in [timezoneName].
  static int calculateRemainingDaysInTimezone(
    DateTime expiryDate, {
    required String timezoneName,
    DateTime? now,
  }) {
    final location = resolveLocation(timezoneName);
    final instantUtc = (now ?? DateTime.now()).toUtc();
    final localInZone = tz.TZDateTime.from(instantUtc, location);

    final todayUtc = DateTime.utc(
      localInZone.year,
      localInZone.month,
      localInZone.day,
    );
    final expiryUtc = DateTime.utc(
      expiryDate.year,
      expiryDate.month,
      expiryDate.day,
    );
    return expiryUtc.difference(todayUtc).inDays;
  }

  /// Builds a deterministic positive 32-bit notification ID for an
  /// `(itemId, alertType)` pair so rescheduling or cancelling never leaks IDs.
  static int deterministicNotificationId(
    String itemId,
    ExpiryAlertType alertType,
  ) {
    final input = '$itemId:${alertType.key}';
    var hash = 0x811c9dc5;
    for (final codeUnit in input.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  /// All deterministic notification IDs owned by [itemId].
  static List<int> allNotificationIdsForItem(String itemId) {
    return ExpiryAlertType.values
        .map((type) => deterministicNotificationId(itemId, type))
        .toList();
  }

  /// Deterministic idempotency key shared across local & remote channels.
  static String buildIdempotencyKey({
    required String itemId,
    required ExpiryAlertType alertType,
    required DateTime expiryDate,
  }) {
    return '$itemId:${alertType.key}:${DateFormatter.toIsoDateString(expiryDate)}';
  }

  /// Builds informative, non-medical notification title and body copy.
  static ({String title, String body}) buildContent(
    Item item,
    ExpiryAlertType alertType,
  ) {
    final name = item.name.trim();
    switch (alertType) {
      case ExpiryAlertType.before7Days:
        return (
          title: 'Expiry Reminder',
          body: 'Your $name expires in 7 days.',
        );
      case ExpiryAlertType.before3Days:
        return (
          title: 'Expiry Reminder',
          body: 'Your $name expires in 3 days.',
        );
      case ExpiryAlertType.before1Day:
        return (
          title: 'Expiry Reminder',
          body: 'Your $name expires tomorrow.',
        );
      case ExpiryAlertType.expiryDay:
        return (
          title: 'Expires Today',
          body: 'Your $name expires today.',
        );
      case ExpiryAlertType.expired:
        return (
          title: 'An item in your inventory has expired.',
          body:
              '$name expired on ${DateFormatter.formatDisplay(item.expiryDate)}.',
        );
    }
  }

  static bool _isEnabled(
    ExpiryAlertType type,
    NotificationPreferences prefs,
  ) {
    switch (type) {
      case ExpiryAlertType.before7Days:
        return prefs.remind7Days;
      case ExpiryAlertType.before3Days:
        return prefs.remind3Days;
      case ExpiryAlertType.before1Day:
        return prefs.remind1Day;
      case ExpiryAlertType.expiryDay:
        return prefs.remindOnExpiryDay;
      case ExpiryAlertType.expired:
        return prefs.remindExpired;
    }
  }

  /// Computes all active reminder alerts for [item] under [prefs].
  ///
  /// Returns an empty list if [item] is marked `used` or `discarded`.
  static List<ScheduledExpiryAlert> computeAlertsForItem(
    Item item,
    NotificationPreferences prefs, {
    DateTime? now,
    Set<String> alreadyDeliveredKeys = const {},
  }) {
    if (!item.status.isActiveInventory) {
      return const [];
    }

    final location = resolveLocation(prefs.timezone);
    final instantUtc = (now ?? DateTime.now()).toUtc();
    final nowInZone = tz.TZDateTime.from(instantUtc, location);
    final todayUtc = DateTime.utc(
      nowInZone.year,
      nowInZone.month,
      nowInZone.day,
    );
    final expiryUtc = DateTime.utc(
      item.expiryDate.year,
      item.expiryDate.month,
      item.expiryDate.day,
    );

    final alerts = <ScheduledExpiryAlert>[];

    for (final alertType in ExpiryAlertType.values) {
      if (!_isEnabled(alertType, prefs)) {
        continue;
      }

      final idempotencyKey = buildIdempotencyKey(
        itemId: item.id,
        alertType: alertType,
        expiryDate: item.expiryDate,
      );
      if (alreadyDeliveredKeys.contains(idempotencyKey)) {
        continue;
      }

      final triggerDate = expiryUtc.subtract(
        Duration(days: alertType.daysBeforeExpiry),
      );
      final scheduledInZone = tz.TZDateTime(
        location,
        triggerDate.year,
        triggerDate.month,
        triggerDate.day,
        prefs.reminderHour,
        prefs.reminderMinute,
      );

      final isSameCalendarDay = triggerDate == todayUtc;
      final isAlreadyExpiredAlert =
          alertType == ExpiryAlertType.expired && expiryUtc.isBefore(todayUtc);
      if (alertType == ExpiryAlertType.expired &&
    !isAlreadyExpiredAlert) {
  continue;
}  
      if (scheduledInZone.isAfter(nowInZone)) {
        final content = buildContent(item, alertType);
        alerts.add(
          ScheduledExpiryAlert(
            notificationId: deterministicNotificationId(item.id, alertType),
            itemId: item.id,
            alertType: alertType,
            expiryDate: DateFormatter.dateOnly(item.expiryDate),
            scheduledAtUtc: scheduledInZone.toUtc(),
            timezoneName: location.name,
            idempotencyKey: idempotencyKey,
            title: content.title,
            body: content.body,
            isDueNow: false,
          ),
        );
      } else if (isSameCalendarDay || isAlreadyExpiredAlert) {
        final content = buildContent(item, alertType);
        alerts.add(
          ScheduledExpiryAlert(
            notificationId: deterministicNotificationId(item.id, alertType),
            itemId: item.id,
            alertType: alertType,
            expiryDate: DateFormatter.dateOnly(item.expiryDate),
            scheduledAtUtc: instantUtc.add(const Duration(seconds: 5)),
            timezoneName: location.name,
            idempotencyKey: idempotencyKey,
            title: content.title,
            body: content.body,
            isDueNow: true,
          ),
        );
      }
    }

    return alerts;
  }

  /// Computes deduplicated alerts across an entire inventory list.
  static List<ScheduledExpiryAlert> computeAlertsForInventory(
    List<Item> items,
    NotificationPreferences prefs, {
    DateTime? now,
    Set<String> alreadyDeliveredKeys = const {},
  }) {
    final seenKeys = <String>{...alreadyDeliveredKeys};
    final result = <ScheduledExpiryAlert>[];

    for (final item in items) {
      final itemAlerts = computeAlertsForItem(
        item,
        prefs,
        now: now,
        alreadyDeliveredKeys: seenKeys,
      );
      for (final alert in itemAlerts) {
        if (seenKeys.add(alert.idempotencyKey)) {
          result.add(alert);
        }
      }
    }
    return result;
  }
}
