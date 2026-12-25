import '../../items/domain/item.dart';
import '../data/notification_preferences_repository.dart';
import '../domain/notification_preferences.dart';
import 'local_notification_service.dart';

/// Coordinates reminder scheduling across item CRUD lifecycle, status updates,
/// preference edits, and timezone changes.
class NotificationCoordinator {
  NotificationCoordinator({
    required this.localService,
    required this.preferencesRepository,
  });

  final LocalNotificationService localService;
  final NotificationPreferencesRepository preferencesRepository;

  Future<void> syncInventory(
    List<Item> items, {
    NotificationPreferences? preferences,
    DateTime? now,
  }) async {
    final prefs = preferences ?? await preferencesRepository.getPreferences();
    await localService.rescheduleAll(items, prefs, now: now);
  }

  Future<void> onItemCreated(
    Item item, {
    NotificationPreferences? preferences,
    DateTime? now,
  }) async {
    final prefs = preferences ?? await preferencesRepository.getPreferences();
    await localService.syncItemAlerts(item, prefs, now: now);
  }

  Future<void> onItemUpdated(
    Item item, {
    NotificationPreferences? preferences,
    DateTime? now,
  }) async {
    if (!item.status.isActiveInventory) {
      await localService.cancelItemAlerts(item.id);
      return;
    }
    final prefs = preferences ?? await preferencesRepository.getPreferences();
    await localService.syncItemAlerts(item, prefs, now: now);
  }

  Future<void> onItemDeleted(String itemId) async {
    await localService.cancelItemAlerts(itemId);
  }

  Future<void> onSignedOut() async {
    await localService.cancelAll();
  }
}
