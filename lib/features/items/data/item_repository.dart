import '../domain/item.dart';
import '../domain/item_status.dart';

/// Contract for CRUD persistence and real-time sync of expiry-tracked items.
abstract class ItemRepository {
  Future<List<Item>> getItems();

  Future<Item?> getItemById(String id);

  Future<Item> createItem(ItemInput input);

  Future<Item> updateItem({
    required String id,
    required ItemInput input,
  });

  Future<Item> updateItemStatus({
    required String id,
    required ItemStatus status,
  });

  Future<void> deleteItem(String id);

  /// Emits an event whenever the signed-in user's items change remotely.
  Stream<void> watchItemChanges();
}
