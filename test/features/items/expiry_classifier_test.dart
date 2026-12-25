import 'package:expiryx/features/items/domain/expiry_classifier.dart';
import 'package:expiryx/features/items/domain/item.dart';
import 'package:expiryx/features/items/domain/item_category.dart';
import 'package:expiryx/features/items/domain/item_status.dart';
import 'package:flutter_test/flutter_test.dart';

Item _makeItem({
  required String id,
  required String name,
  required DateTime expiryDate,
  ItemCategory category = ItemCategory.food,
  ItemStatus status = ItemStatus.active,
  String? notes,
}) {
  return Item(
    id: id,
    userId: 'user-1',
    name: name,
    category: category,
    expiryDate: expiryDate,
    quantity: 1,
    status: status,
    notes: notes,
  );
}

void main() {
  final today = DateTime(2026, 12, 15, 14, 30);

  group('ExpiryClassifier - remaining days and boundaries', () {
    test('expiry date equal to today yields 0 days and Expires Today', () {
      final item = _makeItem(
        id: '1',
        name: 'Fresh Berries',
        expiryDate: DateTime(2026, 12, 15),
      );

      final result = ExpiryClassifier.classify(item, now: today)!;

      expect(result.remainingDays, 0);
      expect(result.urgency, ExpiryUrgency.expiresToday);
      expect(result.section, DashboardSection.expiringSoon);
      expect(result.countdownLabel, 'Expires Today');
    });

    test("yesterday's expiry date yields -1 days and Expired", () {
      final item = _makeItem(
        id: '2',
        name: 'Sourdough Bread',
        expiryDate: DateTime(2026, 12, 14),
      );

      final result = ExpiryClassifier.classify(item, now: today)!;

      expect(result.remainingDays, -1);
      expect(result.urgency, ExpiryUrgency.expired);
      expect(result.section, DashboardSection.expired);
      expect(result.countdownLabel, 'Expired 1d ago');
    });

    test("tomorrow's expiry date yields 1 day and High Urgency", () {
      final item = _makeItem(
        id: '3',
        name: 'Whole Milk',
        expiryDate: DateTime(2026, 12, 16),
      );

      final result = ExpiryClassifier.classify(item, now: today)!;

      expect(result.remainingDays, 1);
      expect(result.urgency, ExpiryUrgency.highUrgency);
      expect(result.section, DashboardSection.expiringSoon);
      expect(result.countdownLabel, '1d left');
    });

    test('three-day and four-day urgency transition boundaries', () {
      final day3 = ExpiryClassifier.classify(
        _makeItem(id: 'd3', name: 'A', expiryDate: DateTime(2026, 12, 18)),
        now: today,
      )!;
      final day4 = ExpiryClassifier.classify(
        _makeItem(id: 'd4', name: 'B', expiryDate: DateTime(2026, 12, 19)),
        now: today,
      )!;

      expect(day3.remainingDays, 3);
      expect(day3.urgency, ExpiryUrgency.highUrgency);
      expect(day3.section, DashboardSection.expiringSoon);

      expect(day4.remainingDays, 4);
      expect(day4.urgency, ExpiryUrgency.upcoming);
      expect(day4.section, DashboardSection.expiringSoon);
    });

    test('seven-day boundary classifies 7d as Upcoming and 8d as Active', () {
      final day7 = ExpiryClassifier.classify(
        _makeItem(id: 'd7', name: 'Yogurt', expiryDate: DateTime(2026, 12, 22)),
        now: today,
      )!;
      final day8 = ExpiryClassifier.classify(
        _makeItem(id: 'd8', name: 'Cheddar', expiryDate: DateTime(2026, 12, 23)),
        now: today,
      )!;

      expect(day7.remainingDays, 7);
      expect(day7.urgency, ExpiryUrgency.upcoming);
      expect(day7.section, DashboardSection.expiringSoon);

      expect(day8.remainingDays, 8);
      expect(day8.urgency, ExpiryUrgency.active);
      expect(day8.section, DashboardSection.active);
    });

    test('handles calendar timezone changes around midnight accurately', () {
      // 2026-12-15 20:00 UTC:
      // - In UTC (+00:00): Dec 15 -> Dec 16 expiry is 1 day left (High Urgency)
      // - In PST (-08:00): Dec 15 12:00 -> Dec 16 expiry is 1 day left
      // - In IST (+05:30): Dec 16 01:30 -> Dec 16 expiry is 0 days left (Expires Today)
      // - In JST (+09:00): Dec 16 05:00 -> Dec 15 expiry is -1 days (Expired)
      final instantUtc = DateTime.utc(2026, 12, 15, 20, 0);
      final dec16Item = _makeItem(
        id: 'tz-1',
        name: 'Oat Milk',
        expiryDate: DateTime(2026, 12, 16),
      );
      final dec15Item = _makeItem(
        id: 'tz-2',
        name: 'Spinach',
        expiryDate: DateTime(2026, 12, 15),
      );

      final utcClassified = ExpiryClassifier.classify(
        dec16Item,
        now: instantUtc,
        timeZoneOffset: Duration.zero,
      )!;
      final pstClassified = ExpiryClassifier.classify(
        dec16Item,
        now: instantUtc,
        timeZoneOffset: const Duration(hours: -8),
      )!;
      final istClassified = ExpiryClassifier.classify(
        dec16Item,
        now: instantUtc,
        timeZoneOffset: const Duration(hours: 5, minutes: 30),
      )!;
      final jstExpired = ExpiryClassifier.classify(
        dec15Item,
        now: instantUtc,
        timeZoneOffset: const Duration(hours: 9),
      )!;

      expect(utcClassified.remainingDays, 1);
      expect(utcClassified.urgency, ExpiryUrgency.highUrgency);

      expect(pstClassified.remainingDays, 1);

      expect(istClassified.remainingDays, 0);
      expect(istClassified.urgency, ExpiryUrgency.expiresToday);

      expect(jstExpired.remainingDays, -1);
      expect(jstExpired.urgency, ExpiryUrgency.expired);
    });

    test('excludes used and discarded items from active inventory', () {
      final usedItem = _makeItem(
        id: 'u1',
        name: 'Finished Milk',
        expiryDate: DateTime(2026, 12, 25),
        status: ItemStatus.used,
      );
      final discardedItem = _makeItem(
        id: 'd1',
        name: 'Spoiled Juice',
        expiryDate: DateTime(2026, 12, 16),
        status: ItemStatus.discarded,
      );
      final activeItem = _makeItem(
        id: 'a1',
        name: 'Vitamin C',
        category: ItemCategory.medicine,
        expiryDate: DateTime(2026, 12, 30),
      );

      expect(ExpiryClassifier.classify(usedItem, now: today), isNull);
      expect(ExpiryClassifier.classify(discardedItem, now: today), isNull);

      final dashboard = ExpiryClassifier.buildDashboard(
        [usedItem, discardedItem, activeItem],
        now: today,
      );
      expect(dashboard.totalCount, 1);
      expect(dashboard.active.single.item.id, 'a1');
      expect(dashboard.expiringSoon, isEmpty);
      expect(dashboard.expired, isEmpty);
    });
  });

  group('ExpiryClassifier - sorting, category filtering, and search', () {
    final inventory = [
      _makeItem(
        id: 'act-30',
        name: 'Olive Oil',
        category: ItemCategory.food,
        expiryDate: DateTime(2027, 1, 14),
        notes: 'Pantry bottle',
      ),
      _makeItem(
        id: 'exp-5',
        name: 'Cough Syrup',
        category: ItemCategory.medicine,
        expiryDate: DateTime(2026, 12, 10),
      ),
      _makeItem(
        id: 'soon-5',
        name: 'Greek Yogurt',
        category: ItemCategory.food,
        expiryDate: DateTime(2026, 12, 20),
      ),
      _makeItem(
        id: 'soon-0',
        name: 'Ibuprofen',
        category: ItemCategory.medicine,
        expiryDate: DateTime(2026, 12, 15),
        notes: 'First aid kit',
      ),
      _makeItem(
        id: 'soon-2',
        name: 'AA Batteries',
        category: ItemCategory.other,
        expiryDate: DateTime(2026, 12, 17),
      ),
      _makeItem(
        id: 'act-10',
        name: 'Bandages',
        category: ItemCategory.medicine,
        expiryDate: DateTime(2026, 12, 25),
      ),
      _makeItem(
        id: 'exp-1',
        name: 'Bagels',
        category: ItemCategory.food,
        expiryDate: DateTime(2026, 12, 14),
      ),
    ];

    test('sorts each dashboard section by urgency with nearest expiry first',
        () {
      final dashboard = ExpiryClassifier.buildDashboard(inventory, now: today);

      expect(
        dashboard.expiringSoon.map((e) => e.item.id).toList(),
        ['soon-0', 'soon-2', 'soon-5'],
      );
      expect(
        dashboard.active.map((e) => e.item.id).toList(),
        ['act-10', 'act-30'],
      );
      expect(
        dashboard.expired.map((e) => e.item.id).toList(),
        ['exp-1', 'exp-5'],
      );
    });

    test('filters dashboard sections by category', () {
      final foodOnly = ExpiryClassifier.buildDashboard(
        inventory,
        now: today,
        categoryFilter: ItemCategory.food,
      );
      expect(foodOnly.expiringSoon.map((e) => e.item.id), ['soon-5']);
      expect(foodOnly.active.map((e) => e.item.id), ['act-30']);
      expect(foodOnly.expired.map((e) => e.item.id), ['exp-1']);

      final medicineOnly = ExpiryClassifier.buildDashboard(
        inventory,
        now: today,
        categoryFilter: ItemCategory.medicine,
      );
      expect(medicineOnly.expiringSoon.map((e) => e.item.id), ['soon-0']);
      expect(medicineOnly.active.map((e) => e.item.id), ['act-10']);
      expect(medicineOnly.expired.map((e) => e.item.id), ['exp-5']);

      final otherOnly = ExpiryClassifier.buildDashboard(
        inventory,
        now: today,
        categoryFilter: ItemCategory.other,
      );
      expect(otherOnly.expiringSoon.map((e) => e.item.id), ['soon-2']);
      expect(otherOnly.active, isEmpty);
      expect(otherOnly.expired, isEmpty);
    });

    test('searches products case-insensitively across name and notes', () {
      final byName = ExpiryClassifier.buildDashboard(
        inventory,
        now: today,
        searchQuery: '  yogurt ',
      );
      expect(byName.totalCount, 1);
      expect(byName.expiringSoon.single.item.name, 'Greek Yogurt');

      final byNotes = ExpiryClassifier.buildDashboard(
        inventory,
        now: today,
        searchQuery: 'first aid',
      );
      expect(byNotes.totalCount, 1);
      expect(byNotes.expiringSoon.single.item.name, 'Ibuprofen');

      final combined = ExpiryClassifier.buildDashboard(
        inventory,
        now: today,
        categoryFilter: ItemCategory.food,
        searchQuery: 'first aid',
      );
      expect(combined.isEmpty, isTrue);
    });
  });
}
