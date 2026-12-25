import 'item.dart';
import 'item_category.dart';
import 'item_status.dart';

/// Dashboard section buckets for active inventory classification.
enum DashboardSection {
  expiringSoon('Expiring Soon'),
  active('Active'),
  expired('Expired');

  const DashboardSection(this.title);

  final String title;
}

/// Granular expiry urgency tier derived from remaining calendar days.
enum ExpiryUrgency {
  expiresToday('Expires Today', 0),
  highUrgency('High Urgency', 1),
  upcoming('Upcoming Expiry', 2),
  active('Active', 3),
  expired('Expired', 4);

  const ExpiryUrgency(this.badgeLabel, this.sortPriority);

  final String badgeLabel;
  final int sortPriority;
}

/// An active-inventory [Item] paired with its calculated expiry metadata.
class ClassifiedItem {
  const ClassifiedItem({
    required this.item,
    required this.remainingDays,
    required this.urgency,
    required this.section,
  });

  final Item item;
  final int remainingDays;
  final ExpiryUrgency urgency;
  final DashboardSection section;

  /// Human-readable countdown badge subtitle for the item card.
  String get countdownLabel {
    if (remainingDays < 0) {
      final daysAgo = remainingDays.abs();
      return daysAgo == 1 ? 'Expired 1d ago' : 'Expired ${daysAgo}d ago';
    }
    if (remainingDays == 0) {
      return 'Expires Today';
    }
    if (remainingDays == 1) {
      return '1d left';
    }
    return '${remainingDays}d left';
  }
}

/// Grouped dashboard sections after classification, filtering, and sorting.
class DashboardBuckets {
  const DashboardBuckets({
    required this.expiringSoon,
    required this.active,
    required this.expired,
  });

  final List<ClassifiedItem> expiringSoon;
  final List<ClassifiedItem> active;
  final List<ClassifiedItem> expired;

  int get totalCount => expiringSoon.length + active.length + expired.length;
  bool get isEmpty => totalCount == 0;
}

/// Calendar-timezone-aware expiry day calculation and urgency classification.
class ExpiryClassifier {
  const ExpiryClassifier._();

  /// Resolves the calendar date (`yyyy-mm-dd` in UTC representation) for [now]
  /// in the user's local timezone or an explicit [timeZoneOffset].
  static DateTime resolveCalendarToday({
    DateTime? now,
    Duration? timeZoneOffset,
  }) {
    final instant = now ?? DateTime.now();
    final calendar = timeZoneOffset == null
        ? instant
        : instant.toUtc().add(timeZoneOffset);
    return DateTime.utc(calendar.year, calendar.month, calendar.day);
  }

  /// Calculates remaining calendar days between the user's calendar today and
  /// [expiryDate].
  ///
  /// Uses UTC midnight normalization so Daylight Saving Time transitions do not
  /// skew day differences by 1 hour.
  static int calculateRemainingDays(
    DateTime expiryDate, {
    DateTime? now,
    Duration? timeZoneOffset,
  }) {
    final todayUtc = resolveCalendarToday(
      now: now,
      timeZoneOffset: timeZoneOffset,
    );
    final expiryUtc = DateTime.utc(
      expiryDate.year,
      expiryDate.month,
      expiryDate.day,
    );
    return expiryUtc.difference(todayUtc).inDays;
  }

  /// Classifies a single [Item]. Returns `null` for `used` or `discarded` items
  /// so they are never treated as active inventory.
  static ClassifiedItem? classify(
    Item item, {
    DateTime? now,
    Duration? timeZoneOffset,
  }) {
    if (item.status.isCompletedOrDiscarded) {
      return null;
    }

    final remainingDays = calculateRemainingDays(
      item.expiryDate,
      now: now,
      timeZoneOffset: timeZoneOffset,
    );

    final ExpiryUrgency urgency;
    final DashboardSection section;

    if (item.status == ItemStatus.expired || remainingDays < 0) {
      urgency = ExpiryUrgency.expired;
      section = DashboardSection.expired;
    } else if (remainingDays == 0) {
      urgency = ExpiryUrgency.expiresToday;
      section = DashboardSection.expiringSoon;
    } else if (remainingDays <= 3) {
      urgency = ExpiryUrgency.highUrgency;
      section = DashboardSection.expiringSoon;
    } else if (remainingDays <= 7) {
      urgency = ExpiryUrgency.upcoming;
      section = DashboardSection.expiringSoon;
    } else {
      urgency = ExpiryUrgency.active;
      section = DashboardSection.active;
    }

    return ClassifiedItem(
      item: item,
      remainingDays: remainingDays,
      urgency: urgency,
      section: section,
    );
  }

  /// Compares two [ClassifiedItem]s by urgency with nearest expiry first.
  static int compareByUrgency(ClassifiedItem a, ClassifiedItem b) {
    final priorityCompare =
        a.urgency.sortPriority.compareTo(b.urgency.sortPriority);
    if (priorityCompare != 0) {
      return priorityCompare;
    }

    // Within Expired, -1 (most recently expired) is nearest to today.
    final daysCompare = a.section == DashboardSection.expired
        ? b.remainingDays.compareTo(a.remainingDays)
        : a.remainingDays.compareTo(b.remainingDays);
    if (daysCompare != 0) {
      return daysCompare;
    }

    return a.item.name.toLowerCase().compareTo(b.item.name.toLowerCase());
  }

  /// Filters, classifies, and sorts [items] into Expiring Soon, Active, and
  /// Expired dashboard buckets.
  static DashboardBuckets buildDashboard(
    List<Item> items, {
    DateTime? now,
    Duration? timeZoneOffset,
    ItemCategory? categoryFilter,
    String searchQuery = '',
  }) {
    final normalizedQuery = searchQuery.trim().toLowerCase();
    final expiringSoon = <ClassifiedItem>[];
    final active = <ClassifiedItem>[];
    final expired = <ClassifiedItem>[];

    for (final item in items) {
      final classified = classify(
        item,
        now: now,
        timeZoneOffset: timeZoneOffset,
      );
      if (classified == null) {
        continue;
      }

      if (categoryFilter != null && item.category != categoryFilter) {
        continue;
      }

      if (normalizedQuery.isNotEmpty) {
        final nameMatches = item.name.toLowerCase().contains(normalizedQuery);
        final notesMatches =
            (item.notes ?? '').toLowerCase().contains(normalizedQuery);
        if (!nameMatches && !notesMatches) {
          continue;
        }
      }

      switch (classified.section) {
        case DashboardSection.expiringSoon:
          expiringSoon.add(classified);
        case DashboardSection.active:
          active.add(classified);
        case DashboardSection.expired:
          expired.add(classified);
      }
    }

    expiringSoon.sort(compareByUrgency);
    active.sort(compareByUrgency);
    expired.sort(compareByUrgency);

    return DashboardBuckets(
      expiringSoon: expiringSoon,
      active: active,
      expired: expired,
    );
  }
}
