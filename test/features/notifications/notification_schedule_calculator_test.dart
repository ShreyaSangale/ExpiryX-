import 'package:expiryx/features/items/domain/item.dart';
import 'package:expiryx/features/items/domain/item_category.dart';
import 'package:expiryx/features/items/domain/item_status.dart';
import 'package:expiryx/features/notifications/domain/expiry_alert.dart';
import 'package:expiryx/features/notifications/domain/notification_preferences.dart';
import 'package:expiryx/features/notifications/domain/notification_schedule_calculator.dart';
import 'package:flutter_test/flutter_test.dart';

Item _buildItem({
  String id = 'item-1',
  String name = 'Milk',
  ItemCategory category = ItemCategory.food,
  required DateTime expiryDate,
  ItemStatus status = ItemStatus.active,
}) {
  return Item(
    id: id,
    userId: 'user-1',
    name: name,
    category: category,
    expiryDate: expiryDate,
    quantity: 1,
    status: status,
  );
}

void main() {
  group('NotificationScheduleCalculator - alert triggers & lead times', () {
    test('schedules 7, 3, 1-day, expiry-day, and expired alerts in UTC', () {
      final now = DateTime.utc(2026, 12, 1, 8, 0);
      final item = _buildItem(
        name: 'Milk',
        expiryDate: DateTime(2026, 12, 15),
      );
      const prefs = NotificationPreferences(
        timezone: 'UTC',
        reminderHour: 9,
        reminderMinute: 0,
      );

      final alerts = NotificationScheduleCalculator.computeAlertsForItem(
        item,
        prefs,
        now: now,
      );

      expect(alerts, hasLength(4));
      expect(
        alerts.map((a) => a.alertType).toList(),
        [
          ExpiryAlertType.before7Days,
          ExpiryAlertType.before3Days,
          ExpiryAlertType.before1Day,
          ExpiryAlertType.expiryDay,
         
        ],
      );

      expect(alerts[0].scheduledAtUtc, DateTime.utc(2026, 12, 8, 9, 0));
      expect(alerts[1].scheduledAtUtc, DateTime.utc(2026, 12, 12, 9, 0));
      expect(alerts[2].scheduledAtUtc, DateTime.utc(2026, 12, 14, 9, 0));
      expect(alerts[3].scheduledAtUtc, DateTime.utc(2026, 12, 15, 9, 0));
      
    });

    test('generates expected informative copy without medical/dosage advice',
        () {
      final milk = _buildItem(
        name: 'milk',
        expiryDate: DateTime(2026, 12, 15),
      );
      final med = _buildItem(
        id: 'med-1',
        name: 'medicine',
        category: ItemCategory.medicine,
        expiryDate: DateTime(2026, 12, 15),
      );

      expect(
        NotificationScheduleCalculator.buildContent(
          milk,
          ExpiryAlertType.before3Days,
        ).body,
        'Your milk expires in 3 days.',
      );
      expect(
        NotificationScheduleCalculator.buildContent(
          med,
          ExpiryAlertType.before1Day,
        ).body,
        'Your medicine expires tomorrow.',
      );
      expect(
        NotificationScheduleCalculator.buildContent(
          med,
          ExpiryAlertType.expiryDay,
        ).body,
        'Your medicine expires today.',
      );
      expect(
        NotificationScheduleCalculator.buildContent(
          med,
          ExpiryAlertType.expired,
        ).title,
        'An item in your inventory has expired.',
      );

      for (final type in ExpiryAlertType.values) {
        final content = NotificationScheduleCalculator.buildContent(med, type);
        final combined = '${content.title} ${content.body}'.toLowerCase();
        expect(combined, isNot(contains('dose')));
        expect(combined, isNot(contains('dosage')));
        expect(combined, isNot(contains('take ')));
      }
    });

    test('respects disabled reminder preference flags', () {
      final now = DateTime.utc(2026, 12, 1, 8, 0);
      final item = _buildItem(expiryDate: DateTime(2026, 12, 15));
      const prefs = NotificationPreferences(
        remind7Days: false,
        remind3Days: true,
        remind1Day: false,
        remindOnExpiryDay: true,
        remindExpired: false,
        timezone: 'UTC',
      );

      final alerts = NotificationScheduleCalculator.computeAlertsForItem(
        item,
        prefs,
        now: now,
      );

      expect(
        alerts.map((a) => a.alertType).toList(),
        [ExpiryAlertType.before3Days, ExpiryAlertType.expiryDay],
      );
    });

    test('triggers due expiry-day and expired-item alerts once', () {
      final nowAfterHour = DateTime.utc(2026, 12, 15, 11, 0);
      final expiringToday = _buildItem(
        id: 'today-1',
        name: 'Bread',
        expiryDate: DateTime(2026, 12, 15),
      );
      final alreadyExpired = _buildItem(
        id: 'exp-1',
        name: 'Yogurt',
        expiryDate: DateTime(2026, 12, 14),
      );
      const prefs = NotificationPreferences(
        timezone: 'UTC',
        reminderHour: 9,
      );

      final todayAlerts = NotificationScheduleCalculator.computeAlertsForItem(
        expiringToday,
        prefs,
        now: nowAfterHour,
      );
     expect(
  todayAlerts.map((a) => a.alertType),
  [ExpiryAlertType.expiryDay],
);
      expect(todayAlerts.first.isDueNow, isTrue);

      final expiredAlerts =
          NotificationScheduleCalculator.computeAlertsForItem(
        alreadyExpired,
        prefs,
        now: nowAfterHour,
      );
      expect(
        expiredAlerts.map((a) => a.alertType),
        [ExpiryAlertType.expired],
      );
      expect(expiredAlerts.single.isDueNow, isTrue);
    });
  });

  group('NotificationScheduleCalculator - suppression, dedup, updates & TZ',
      () {
    test('suppresses all notifications for used and discarded items', () {
      final now = DateTime.utc(2026, 12, 1, 8, 0);
      const prefs = NotificationPreferences(timezone: 'UTC');

      final used = _buildItem(
        id: 'u1',
        expiryDate: DateTime(2026, 12, 10),
        status: ItemStatus.used,
      );
      final discarded = _buildItem(
        id: 'd1',
        expiryDate: DateTime(2026, 12, 10),
        status: ItemStatus.discarded,
      );

      expect(
        NotificationScheduleCalculator.computeAlertsForItem(
          used,
          prefs,
          now: now,
        ),
        isEmpty,
      );
      expect(
        NotificationScheduleCalculator.computeAlertsForItem(
          discarded,
          prefs,
          now: now,
        ),
        isEmpty,
      );
    });

    test('prevents duplicate alerts via idempotency keys', () {
      final now = DateTime.utc(2026, 12, 1, 8, 0);
      const prefs = NotificationPreferences(timezone: 'UTC');
      final item = _buildItem(
        id: 'dup-1',
        expiryDate: DateTime(2026, 12, 15),
      );

      final key3d = NotificationScheduleCalculator.buildIdempotencyKey(
        itemId: 'dup-1',
        alertType: ExpiryAlertType.before3Days,
        expiryDate: DateTime(2026, 12, 15),
      );

      final filtered = NotificationScheduleCalculator.computeAlertsForInventory(
        [item, item],
        prefs,
        now: now,
        alreadyDeliveredKeys: {key3d},
      );

      expect(
        filtered.where((a) => a.alertType == ExpiryAlertType.before3Days),
        isEmpty,
      );
      expect(filtered, hasLength(3));
    });

    test('recomputes trigger dates and idempotency keys when expiry date changes',
        () {
      final now = DateTime.utc(2026, 12, 1, 8, 0);
      const prefs = NotificationPreferences(timezone: 'UTC');
      final original = _buildItem(
        id: 'edit-1',
        expiryDate: DateTime(2026, 12, 10),
      );
      final updated = _buildItem(
        id: 'edit-1',
        expiryDate: DateTime(2026, 12, 20),
      );

      final originalAlerts =
          NotificationScheduleCalculator.computeAlertsForItem(
        original,
        prefs,
        now: now,
      );
      final updatedAlerts =
          NotificationScheduleCalculator.computeAlertsForItem(
        updated,
        prefs,
        now: now,
      );

      final orig3d = originalAlerts
          .firstWhere((a) => a.alertType == ExpiryAlertType.before3Days);
      final upd3d = updatedAlerts
          .firstWhere((a) => a.alertType == ExpiryAlertType.before3Days);

      // Same deterministic local notification ID cancels/replaces cleanly.
      expect(orig3d.notificationId, upd3d.notificationId);
      // Different scheduled instant & idempotency key allow updated alert delivery.
      expect(orig3d.scheduledAtUtc, DateTime.utc(2026, 12, 7, 9, 0));
      expect(upd3d.scheduledAtUtc, DateTime.utc(2026, 12, 17, 9, 0));
      expect(orig3d.idempotencyKey, isNot(upd3d.idempotencyKey));
    });

    test('calculates remaining days and trigger instants across timezone boundaries',
        () {
      // 2026-12-15 20:00 UTC:
      // - America/Los_Angeles (-08:00): Dec 15 12:00 -> Dec 16 expiry is 1 day left
      // - Asia/Kolkata (+05:30): Dec 16 01:30 -> Dec 16 expiry is 0 days left (today)
      final instantUtc = DateTime.utc(2026, 12, 15, 20, 0);
      final expiry = DateTime(2026, 12, 16);

      expect(
        NotificationScheduleCalculator.calculateRemainingDaysInTimezone(
          expiry,
          timezoneName: 'America/Los_Angeles',
          now: instantUtc,
        ),
        1,
      );
      expect(
        NotificationScheduleCalculator.calculateRemainingDaysInTimezone(
          expiry,
          timezoneName: 'Asia/Kolkata',
          now: instantUtc,
        ),
        0,
      );

      final item = _buildItem(id: 'tz-1', expiryDate: expiry);
      final kolkataAlerts =
          NotificationScheduleCalculator.computeAlertsForItem(
        item,
        const NotificationPreferences(
          timezone: 'Asia/Kolkata',
          reminderHour: 9,
          reminderMinute: 0,
        ),
        now: instantUtc,
      );
      final expiryDayAlert = kolkataAlerts
          .firstWhere((a) => a.alertType == ExpiryAlertType.expiryDay);
      // 09:00 IST on 2026-12-16 == 03:30 UTC on 2026-12-16.
      expect(expiryDayAlert.scheduledAtUtc, DateTime.utc(2026, 12, 16, 3, 30));
    });
  });
}
