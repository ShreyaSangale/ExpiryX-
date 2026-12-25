import 'package:expiryx/core/errors/app_exception.dart';
import 'package:expiryx/features/items/domain/expiry_classifier.dart';
import 'package:expiryx/features/items/domain/item.dart';
import 'package:expiryx/features/items/domain/item_category.dart';
import 'package:expiryx/features/items/domain/item_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ItemStatus & ItemStatusTransitionValidator', () {
    test('supports active, used, expired, and discarded statuses', () {
      expect(ItemStatus.fromString('active'), ItemStatus.active);
      expect(ItemStatus.fromString('used'), ItemStatus.used);
      expect(ItemStatus.fromString('expired'), ItemStatus.expired);
      expect(ItemStatus.fromString('discarded'), ItemStatus.discarded);
      expect(ItemStatus.fromString('unknown'), ItemStatus.active);

      expect(ItemStatus.active.isActiveInventory, isTrue);
      expect(ItemStatus.expired.isActiveInventory, isFalse);
      expect(ItemStatus.used.isCompletedOrDiscarded, isTrue);
      expect(ItemStatus.discarded.isCompletedOrDiscarded, isTrue);
    });

    test('allows valid lifecycle transitions', () {
      expect(
        () => ItemStatusTransitionValidator.validate(
          from: ItemStatus.active,
          to: ItemStatus.used,
        ),
        returnsNormally,
      );
      expect(
        () => ItemStatusTransitionValidator.validate(
          from: ItemStatus.active,
          to: ItemStatus.discarded,
        ),
        returnsNormally,
      );
      expect(
        () => ItemStatusTransitionValidator.validate(
          from: ItemStatus.active,
          to: ItemStatus.expired,
        ),
        returnsNormally,
      );
      expect(
        () => ItemStatusTransitionValidator.validate(
          from: ItemStatus.expired,
          to: ItemStatus.discarded,
        ),
        returnsNormally,
      );
      expect(
        () => ItemStatusTransitionValidator.validate(
          from: ItemStatus.expired,
          to: ItemStatus.used,
        ),
        returnsNormally,
      );
    });

    test('rejects invalid and redundant status transitions', () {
      final invalidPairs = <(ItemStatus, ItemStatus)>[
        (ItemStatus.active, ItemStatus.active),
        (ItemStatus.used, ItemStatus.used),
        (ItemStatus.used, ItemStatus.active),
        (ItemStatus.used, ItemStatus.discarded),
        (ItemStatus.used, ItemStatus.expired),
        (ItemStatus.discarded, ItemStatus.discarded),
        (ItemStatus.discarded, ItemStatus.active),
        (ItemStatus.discarded, ItemStatus.used),
        (ItemStatus.discarded, ItemStatus.expired),
        (ItemStatus.expired, ItemStatus.expired),
        (ItemStatus.expired, ItemStatus.active),
      ];

      for (final (from, to) in invalidPairs) {
        expect(
          ItemStatusTransitionValidator.canTransition(from: from, to: to),
          isFalse,
          reason: '$from -> $to should be disallowed',
        );
        expect(
          () => ItemStatusTransitionValidator.validate(from: from, to: to),
          throwsA(isA<AppException>()),
          reason: '$from -> $to should throw AppException',
        );
      }
    });

    test('classifies expired status into Expired section and hides used/discarded',
        () {
      final today = DateTime(2026, 12, 24);
      final expiredItem = Item(
        id: '1',
        userId: 'u1',
        name: 'Milk',
        category: ItemCategory.food,
        expiryDate: DateTime(2026, 12, 26),
        quantity: 1,
        status: ItemStatus.expired,
      );
      final usedItem = expiredItem.copyWith(id: '2', status: ItemStatus.used);
      final discardedItem =
          expiredItem.copyWith(id: '3', status: ItemStatus.discarded);

      final classifiedExpired = ExpiryClassifier.classify(
        expiredItem,
        now: today,
      );
      expect(classifiedExpired, isNotNull);
      expect(classifiedExpired!.section, DashboardSection.expired);
      expect(classifiedExpired.urgency, ExpiryUrgency.expired);

      expect(ExpiryClassifier.classify(usedItem, now: today), isNull);
      expect(ExpiryClassifier.classify(discardedItem, now: today), isNull);
    });
  });
}
