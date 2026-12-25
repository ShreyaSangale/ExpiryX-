/// Reminder stage relative to an item's expiry date.
enum ExpiryAlertType {
  before7Days('before_7d', 7),
  before3Days('before_3d', 3),
  before1Day('before_1d', 1),
  expiryDay('expiry_day', 0),
  expired('expired', -1);

  const ExpiryAlertType(this.key, this.daysBeforeExpiry);

  /// Stable database/idempotency identifier.
  final String key;

  /// Calendar days before `expiry_date` (`-1` means 1 day after `expiry_date`).
  final int daysBeforeExpiry;
}

/// A deterministic, deduplicated notification scheduled for an item.
class ScheduledExpiryAlert {
  const ScheduledExpiryAlert({
    required this.notificationId,
    required this.itemId,
    required this.alertType,
    required this.expiryDate,
    required this.scheduledAtUtc,
    required this.timezoneName,
    required this.idempotencyKey,
    required this.title,
    required this.body,
    this.isDueNow = false,
  });

  final int notificationId;
  final String itemId;
  final ExpiryAlertType alertType;
  final DateTime expiryDate;
  final DateTime scheduledAtUtc;
  final String timezoneName;
  final String idempotencyKey;
  final String title;
  final String body;
  final bool isDueNow;
}
