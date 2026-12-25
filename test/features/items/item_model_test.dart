import 'package:expiryx/features/items/domain/item.dart';
import 'package:expiryx/features/items/domain/item_category.dart';
import 'package:expiryx/features/items/domain/item_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Item model & serialization', () {
    test('parses valid Supabase row JSON into Item', () {
      final item = Item.fromJson({
        'id': 'item-1',
        'user_id': 'user-1',
        'name': 'Paracetamol 500mg',
        'category': 'Medicine',
        'expiry_date': '2027-05-20',
        'quantity': 2,
        'notes': 'Keep in cool place',
        'created_at': '2026-12-14T10:00:00.000Z',
        'updated_at': '2026-12-14T10:00:00.000Z',
      });

      expect(item.id, 'item-1');
      expect(item.userId, 'user-1');
      expect(item.name, 'Paracetamol 500mg');
      expect(item.category, ItemCategory.medicine);
      expect(item.expiryDate, DateTime(2027, 5, 20));
      expect(item.quantity, 2);
      expect(item.notes, 'Keep in cool place');
    });

    test('throws FormatException for invalid expiry_date in JSON', () {
      expect(
        () => Item.fromJson({
          'id': 'item-1',
          'user_id': 'user-1',
          'name': 'Milk',
          'category': 'Food',
          'expiry_date': '2026-02-30',
          'quantity': 1,
        }),
        throwsFormatException,
      );
    });

    test('serializes ItemInput cleanly for insert and update', () {
      final input = ItemInput(
        name: '  Almond Milk  ',
        category: ItemCategory.food,
        expiryDate: DateTime(2027, 1, 5),
        quantity: 3,
        notes: '   ',
      );

      expect(input.toInsertJson(userId: 'user-99'), {
        'user_id': 'user-99',
        'name': 'Almond Milk',
        'category': 'Food',
        'expiry_date': '2027-01-05',
        'quantity': 3,
        'status': 'active',
        'notes': null,
      });

      expect(input.toUpdateJson(), {
        'name': 'Almond Milk',
        'category': 'Food',
        'expiry_date': '2027-01-05',
        'quantity': 3,
        'status': 'active',
        'notes': null,
      });
    });

    test('parses item status and defaults unknown/missing values to active',
        () {
      expect(ItemStatus.fromString(null), ItemStatus.active);
      expect(ItemStatus.fromString('used'), ItemStatus.used);
      expect(ItemStatus.fromString('discarded'), ItemStatus.discarded);
      expect(ItemStatus.active.isActiveInventory, isTrue);
      expect(ItemStatus.used.isActiveInventory, isFalse);
      expect(ItemStatus.discarded.isActiveInventory, isFalse);

      final usedItem = Item.fromJson({
        'id': 'item-2',
        'user_id': 'user-1',
        'name': 'Juice',
        'category': 'Food',
        'expiry_date': '2027-01-10',
        'quantity': 1,
        'status': 'used',
      });
      expect(usedItem.status, ItemStatus.used);
    });
  });
}
