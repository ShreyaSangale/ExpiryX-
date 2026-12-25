import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/supabase/supabase_provider.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../notifications/presentation/providers/notification_providers.dart';
import '../../data/item_repository.dart';
import '../../data/supabase_item_repository.dart';
import '../../domain/item.dart';
import '../../domain/item_status.dart';

/// Provides the active [ItemRepository]. Override in tests with a fake/mock.
final itemRepositoryProvider = Provider<ItemRepository>((ref) {
  final client = ref.watch(supabaseClientProvider);
  return SupabaseItemRepository(client);
});

/// Manages the authenticated user's list of expiry-tracked items and keeps it
/// synchronized with Supabase real-time listeners and local reminder schedules.
class ItemsController extends AsyncNotifier<List<Item>> {
  StreamSubscription<void>? _realtimeSubscription;

  @override
  Future<List<Item>> build() async {
    await _realtimeSubscription?.cancel();
    _realtimeSubscription = null;

    final user = ref.watch(currentUserProvider);
    if (user == null) {
      return const [];
    }

    final repository = ref.watch(itemRepositoryProvider);
    var isDisposed = false;
    ref.onDispose(() {
      isDisposed = true;
      unawaited(_realtimeSubscription?.cancel());
      _realtimeSubscription = null;
    });

    _realtimeSubscription = repository.watchItemChanges().listen(
      (_) {
        if (!isDisposed) {
          unawaited(syncFromRemote());
        }
      },
      onError: (_) {
        // Keep existing state intact if a transient realtime error occurs.
      },
    );

    final items = await repository.getItems();
    if (!isDisposed) {
      unawaited(_syncAllNotifications(items));
    }
    return items;
  }

  Future<void> _syncAllNotifications(List<Item> items) async {
    try {
      await ref.read(notificationCoordinatorProvider).syncInventory(items);
    } catch (_) {
      // Scheduling failures must never block inventory loading.
    }
  }

  List<Item> _sortByExpiryDate(List<Item> items) {
    final copy = List<Item>.from(items);
    copy.sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
    return copy;
  }

  /// Reloads all items from the repository with loading indicator.
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final items = await ref.read(itemRepositoryProvider).getItems();
      unawaited(_syncAllNotifications(items));
      return items;
    });
  }

  /// Silently fetches latest items after a real-time change event.
  Future<void> syncFromRemote() async {
    if (ref.read(currentUserProvider) == null) return;
    try {
      final latest = await ref.read(itemRepositoryProvider).getItems();
      state = AsyncData(latest);
      unawaited(_syncAllNotifications(latest));
    } catch (error, stackTrace) {
      if (!state.hasValue) {
        state = AsyncError(error, stackTrace);
      }
    }
  }

  /// Creates a new item in Supabase, updates state, and schedules reminders.
  Future<Item> createItem(ItemInput input) async {
    final created = await ref.read(itemRepositoryProvider).createItem(input);
    final current = state.value ?? const <Item>[];
    state = AsyncData(_sortByExpiryDate([...current, created]));
    try {
      await ref.read(notificationCoordinatorProvider).onItemCreated(created);
    } catch (_) {}
    return created;
  }

  /// Updates an existing item in Supabase and reschedules/cancels reminders.
  Future<Item> updateItem({
    required String id,
    required ItemInput input,
  }) async {
    final updated = await ref
        .read(itemRepositoryProvider)
        .updateItem(id: id, input: input);
    final current = state.value ?? const <Item>[];
    final next = [
      for (final item in current)
        if (item.id == id) updated else item,
    ];
    state = AsyncData(_sortByExpiryDate(next));
    try {
      await ref.read(notificationCoordinatorProvider).onItemUpdated(updated);
    } catch (_) {}
    return updated;
  }

  /// Marks an item as [ItemStatus.used], [ItemStatus.discarded], or
  /// [ItemStatus.expired] after validating the status transition, updates state,
  /// and cancels pending local reminders for non-active items.
  Future<Item> updateItemStatus({
    required Item item,
    required ItemStatus status,
  }) async {
    ItemStatusTransitionValidator.validate(
      from: item.status,
      to: status,
    );
    final updated = await ref
        .read(itemRepositoryProvider)
        .updateItemStatus(id: item.id, status: status);
    final current = state.value ?? const <Item>[];
    final next = [
      for (final existing in current)
        if (existing.id == item.id) updated else existing,
    ];
    state = AsyncData(_sortByExpiryDate(next));
    try {
      await ref.read(notificationCoordinatorProvider).onItemUpdated(updated);
    } catch (_) {}
    return updated;
  }

  /// Deletes an item in Supabase, updates state, and cancels its reminders.
  Future<void> deleteItem(String id) async {
    await ref.read(itemRepositoryProvider).deleteItem(id);
    final current = state.value ?? const <Item>[];
    state = AsyncData(current.where((item) => item.id != id).toList());
    try {
      await ref.read(notificationCoordinatorProvider).onItemDeleted(id);
    } catch (_) {}
  }
}

final itemsControllerProvider =
    AsyncNotifierProvider<ItemsController, List<Item>>(ItemsController.new);

/// Resolves a single [Item] by [id] from cached state or the repository.
final itemByIdProvider =
    FutureProvider.autoDispose.family<Item?, String>((ref, id) async {
  final itemsState = ref.watch(itemsControllerProvider);
  final loadedItems = itemsState.value;
  if (loadedItems != null) {
    for (final item in loadedItems) {
      if (item.id == id) {
        return item;
      }
    }
  }
  return ref.watch(itemRepositoryProvider).getItemById(id);
});
