import 'dart:async';

import 'package:expiryx/core/errors/app_exception.dart';
import 'package:expiryx/core/supabase/supabase_provider.dart';
import 'package:expiryx/features/auth/data/auth_repository.dart';
import 'package:expiryx/features/auth/domain/app_user.dart';
import 'package:expiryx/features/auth/presentation/providers/auth_providers.dart';
import 'package:expiryx/features/items/data/item_repository.dart';
import 'package:expiryx/features/items/domain/item.dart';
import 'package:expiryx/features/items/domain/item_category.dart';
import 'package:expiryx/features/items/domain/item_status.dart';
import 'package:expiryx/features/items/presentation/providers/dashboard_providers.dart';
import 'package:expiryx/features/items/presentation/providers/item_providers.dart';
import 'package:expiryx/features/notifications/domain/notification_preferences.dart';
import 'package:expiryx/features/notifications/presentation/providers/notification_providers.dart';
import 'package:expiryx/features/notifications/services/local_notification_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthRepository implements AuthRepository {
  _FakeAuthRepository(this._user);

  final AppUser? _user;

  @override
  AppUser? get currentUser => _user;

  @override
  Stream<AppUser?> authStateChanges() => Stream.value(_user);

  @override
  Future<AppUser> signInWithEmail({
    required String email,
    required String password,
  }) async {
    return _user ?? AppUser(id: 'u1', email: email);
  }

  @override
  Future<SignUpOutcome> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    return SignUpOutcome(
      user: AppUser(id: 'u1', email: email),
      requiresEmailConfirmation: false,
    );
  }

  @override
  Future<void> signOut() async {}
}

class _InMemoryItemRepository implements ItemRepository {
  final List<Item> _store = [];
  final StreamController<void> _changesController =
      StreamController<void>.broadcast();
  int _nextId = 1;

  void addRemoteAndNotify(Item item) {
    _store.add(item);
    _changesController.add(null);
  }

  void updateRemoteStatusAndNotify(String id, ItemStatus status) {
    final index = _store.indexWhere((item) => item.id == id);
    if (index != -1) {
      _store[index] = _store[index].copyWith(status: status);
      _changesController.add(null);
    }
  }

  @override
  Stream<void> watchItemChanges() => _changesController.stream;

  @override
  Future<Item> createItem(ItemInput input) async {
    final item = Item(
      id: 'item-${_nextId++}',
      userId: 'user-1',
      name: input.normalizedName,
      category: input.category,
      expiryDate: input.expiryDate,
      quantity: input.quantity,
      status: input.status,
      notes: input.normalizedNotes,
    );
    _store.add(item);
    return item;
  }

  @override
  Future<void> deleteItem(String id) async {
    _store.removeWhere((item) => item.id == id);
  }

  @override
  Future<Item?> getItemById(String id) async {
    for (final item in _store) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<List<Item>> getItems() async {
    final copy = List<Item>.from(_store);
    copy.sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
    return copy;
  }

  @override
  Future<Item> updateItem({
    required String id,
    required ItemInput input,
  }) async {
    final index = _store.indexWhere((item) => item.id == id);
    if (index == -1) {
      throw StateError('Item not found');
    }
    final updated = _store[index].copyWith(
      name: input.normalizedName,
      category: input.category,
      expiryDate: input.expiryDate,
      quantity: input.quantity,
      status: input.status,
      notes: input.normalizedNotes,
      clearNotes: input.normalizedNotes == null,
    );
    _store[index] = updated;
    return updated;
  }

  @override
  Future<Item> updateItemStatus({
    required String id,
    required ItemStatus status,
  }) async {
    final index = _store.indexWhere((item) => item.id == id);
    if (index == -1) {
      throw StateError('Item not found');
    }
    ItemStatusTransitionValidator.validate(
      from: _store[index].status,
      to: status,
    );
    final updated = _store[index].copyWith(status: status);
    _store[index] = updated;
    return updated;
  }

  void dispose() {
    _changesController.close();
  }
}

class _RecordingLocalNotificationService implements LocalNotificationService {
  final List<String> cancelledIds = [];
  List<Item> lastRescheduledActiveItems = [];

  @override
  Future<void> initialize({
    void Function(String? payload)? onSelectNotification,
  }) async {}

  @override
  Future<bool> requestPermissions() async => true;

  @override
  Future<void> syncItemAlerts(
    Item item,
    NotificationPreferences preferences, {
    DateTime? now,
  }) async {}

  @override
  Future<void> cancelItemAlerts(String itemId) async {
    cancelledIds.add(itemId);
  }

  @override
  Future<void> rescheduleAll(
    List<Item> items,
    NotificationPreferences preferences, {
    DateTime? now,
  }) async {
    lastRescheduledActiveItems =
        items.where((i) => i.status.isActiveInventory).toList();
  }

  @override
  Future<void> cancelAll() async {}

  @override
  Future<void> showImmediate({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {}
}

void main() {
  group('ItemsController CRUD, Quick Actions, Status Sync & Realtime', () {
    late ProviderContainer container;
    late _InMemoryItemRepository repository;
    late _RecordingLocalNotificationService localNotifService;

    setUp(() {
      repository = _InMemoryItemRepository();
      localNotifService = _RecordingLocalNotificationService();
      container = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => DateTime(2026, 12, 15)),
          supabaseInitializedProvider.overrideWithValue(true),
          authRepositoryProvider.overrideWithValue(
            _FakeAuthRepository(
              const AppUser(id: 'user-1', email: 'test@expiryx.app'),
            ),
          ),
          itemRepositoryProvider.overrideWithValue(repository),
          localNotificationServiceProvider
              .overrideWithValue(localNotifService),
        ],
      );
    });

    tearDown(() {
      container.dispose();
      repository.dispose();
    });

    test('retrieves initial items, creates, edits, and deletes an item',
        () async {
      final initial = await container.read(itemsControllerProvider.future);
      expect(initial, isEmpty);

      final notifier = container.read(itemsControllerProvider.notifier);

      // Create expiring soon item (2 days left)
      final created = await notifier.createItem(
        ItemInput(
          name: 'Greek Yogurt',
          category: ItemCategory.food,
          expiryDate: DateTime(2026, 12, 17),
          quantity: 2,
          notes: 'Top shelf',
        ),
      );
      expect(created.name, 'Greek Yogurt');
      expect(
        container.read(dashboardBucketsProvider).value!.expiringSoon,
        hasLength(1),
      );

      // Retrieve by ID
      final fetched =
          await container.read(itemByIdProvider(created.id).future);
      expect(fetched, isNotNull);
      expect(fetched!.name, 'Greek Yogurt');

      // Update expiry date beyond 7 days -> moves from Expiring Soon to Active
      final updated = await notifier.updateItem(
        id: created.id,
        input: ItemInput(
          name: 'Greek Yogurt Plain',
          category: ItemCategory.food,
          expiryDate: DateTime(2026, 12, 30),
          quantity: 4,
          notes: 'Fridge door',
        ),
      );
      expect(updated.name, 'Greek Yogurt Plain');
      expect(updated.quantity, 4);
      final afterEditBuckets = container.read(dashboardBucketsProvider).value!;
      expect(afterEditBuckets.expiringSoon, isEmpty);
      expect(afterEditBuckets.active, hasLength(1));

      // Delete -> dashboard buckets update immediately
      await notifier.deleteItem(created.id);
      expect(container.read(itemsControllerProvider).value, isEmpty);
      expect(container.read(dashboardBucketsProvider).value!.isEmpty, isTrue);
      expect(await repository.getItemById(created.id), isNull);
    });

    test('marks items Used/Discarded, cancels reminders & blocks invalid transitions',
        () async {
      await container.read(itemsControllerProvider.future);
      final notifier = container.read(itemsControllerProvider.notifier);

      final milk = await notifier.createItem(
        ItemInput(
          name: 'Whole Milk',
          category: ItemCategory.food,
          expiryDate: DateTime(2026, 12, 17),
          quantity: 1,
        ),
      );
      final juice = await notifier.createItem(
        ItemInput(
          name: 'Orange Juice',
          category: ItemCategory.food,
          expiryDate: DateTime(2026, 12, 18),
          quantity: 1,
        ),
      );

      expect(
        container.read(dashboardBucketsProvider).value!.expiringSoon,
        hasLength(2),
      );

      // Mark Used -> removed from active dashboard & notifications cancelled
      final usedMilk = await notifier.updateItemStatus(
        item: milk,
        status: ItemStatus.used,
      );
      expect(usedMilk.status, ItemStatus.used);
      expect(localNotifService.cancelledIds, contains(milk.id));
      expect(
        container.read(dashboardBucketsProvider).value!.expiringSoon,
        hasLength(1),
      );

      // Invalid transition from Used -> Discarded throws AppException
      await expectLater(
        notifier.updateItemStatus(
          item: usedMilk,
          status: ItemStatus.discarded,
        ),
        throwsA(isA<AppException>()),
      );

      // Mark Discarded -> removed from active dashboard & notifications cancelled
      final discardedJuice = await notifier.updateItemStatus(
        item: juice,
        status: ItemStatus.discarded,
      );
      expect(discardedJuice.status, ItemStatus.discarded);
      expect(localNotifService.cancelledIds, contains(juice.id));
      expect(container.read(dashboardBucketsProvider).value!.isEmpty, isTrue);
    });

    test('syncs cross-device status changes via Supabase realtime', () async {
      await container.read(itemsControllerProvider.future);
      expect(container.read(itemsControllerProvider).value, isEmpty);

      repository.addRemoteAndNotify(
        Item(
          id: 'remote-1',
          userId: 'user-1',
          name: 'Remote Aspirin',
          category: ItemCategory.medicine,
          expiryDate: DateTime(2026, 12, 16),
          quantity: 1,
        ),
      );

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        container.read(dashboardBucketsProvider).value!.expiringSoon,
        hasLength(1),
      );

      // Another device marks the item as discarded -> realtime updates dashboard & schedules.
      repository.updateRemoteStatusAndNotify('remote-1', ItemStatus.discarded);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(container.read(dashboardBucketsProvider).value!.isEmpty, isTrue);
      expect(localNotifService.lastRescheduledActiveItems, isEmpty);
    });
  });
}
