import 'package:expiryx/features/items/domain/item.dart';
import 'package:expiryx/features/items/domain/item_category.dart';
import 'package:expiryx/features/items/domain/item_status.dart';
import 'package:expiryx/features/notifications/data/local_notification_preferences_repository.dart';
import 'package:expiryx/features/notifications/domain/notification_preferences.dart';
import 'package:expiryx/features/notifications/services/delivered_alert_store.dart';
import 'package:expiryx/features/notifications/services/local_notification_service.dart';
import 'package:expiryx/features/notifications/services/notification_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingLocalNotificationService implements LocalNotificationService {
  final List<String> calls = [];
  final Map<String, Item> syncedItems = {};
  final Set<String> cancelledItems = {};

  @override
  Future<void> initialize({
    void Function(String? payload)? onSelectNotification,
  }) async {
    calls.add('initialize');
  }

  @override
  Future<bool> requestPermissions() async {
    calls.add('requestPermissions');
    return true;
  }

  @override
  Future<void> syncItemAlerts(
    Item item,
    NotificationPreferences preferences, {
    DateTime? now,
  }) async {
    calls.add('syncItemAlerts:${item.id}');
    syncedItems[item.id] = item;
  }

  @override
  Future<void> cancelItemAlerts(String itemId) async {
    calls.add('cancelItemAlerts:$itemId');
    cancelledItems.add(itemId);
    syncedItems.remove(itemId);
  }

  @override
  Future<void> rescheduleAll(
    List<Item> items,
    NotificationPreferences preferences, {
    DateTime? now,
  }) async {
    calls.add('rescheduleAll:${items.length}');
    syncedItems
      ..clear()
      ..addEntries(
        items
            .where((i) => i.status.isActiveInventory)
            .map((i) => MapEntry(i.id, i)),
      );
  }

  @override
  Future<void> cancelAll() async {
    calls.add('cancelAll');
    syncedItems.clear();
  }

  @override
  Future<void> showImmediate({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    calls.add('showImmediate:$id');
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('NotificationCoordinator & DeliveredAlertStore', () {
    test('schedules, updates, and cancels alerts on item lifecycle changes',
        () async {
      final localService = _RecordingLocalNotificationService();
      final prefsRepo = LocalNotificationPreferencesRepository(
        const NotificationPreferences(timezone: 'Asia/Kolkata'),
      );
      final coordinator = NotificationCoordinator(
        localService: localService,
        preferencesRepository: prefsRepo,
      );

      final item = Item(
        id: 'item-1',
        userId: 'user-1',
        name: 'Milk',
        category: ItemCategory.food,
        expiryDate: DateTime(2026, 12, 28),
        quantity: 1,
      );

      await coordinator.onItemCreated(item);
      expect(localService.syncedItems.containsKey('item-1'), isTrue);

      // Update expiry date -> reschedules
      final updated = item.copyWith(expiryDate: DateTime(2027, 1, 2));
      await coordinator.onItemUpdated(updated);
      expect(localService.syncedItems['item-1']?.expiryDate, DateTime(2027, 1, 2));

      // Mark as used -> cancels item alerts
      await coordinator.onItemUpdated(updated.copyWith(status: ItemStatus.used));
      expect(localService.cancelledItems.contains('item-1'), isTrue);
      expect(localService.syncedItems.containsKey('item-1'), isFalse);

      // Delete -> cancels item alerts
      await coordinator.onItemDeleted('item-2');
      expect(localService.cancelledItems.contains('item-2'), isTrue);

      // Sign out -> cancels all
      await coordinator.onSignedOut();
      expect(localService.calls.last, 'cancelAll');
    });

    test('DeliveredAlertStore deduplicates idempotency keys across sessions',
        () async {
      final store = DeliveredAlertStore();
      const key = 'item-1:before_3d:2026-12-28';

      expect(await store.hasDelivered(key), isFalse);
      await store.markDelivered(key);
      expect(await store.hasDelivered(key), isTrue);

      // New store instance reads persisted keys from SharedPreferences.
      final freshStore = DeliveredAlertStore();
      expect(await freshStore.hasDelivered(key), isTrue);
    });
  });
}
