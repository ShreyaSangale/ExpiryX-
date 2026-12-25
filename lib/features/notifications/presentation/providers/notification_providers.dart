import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/supabase/supabase_provider.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../items/presentation/providers/item_providers.dart';
import '../../data/local_notification_preferences_repository.dart';
import '../../data/notification_preferences_repository.dart';
import '../../data/supabase_notification_preferences_repository.dart';
import '../../domain/notification_preferences.dart';
import '../../services/delivered_alert_store.dart';
import '../../services/local_notification_service.dart';
import '../../services/notification_coordinator.dart';
import '../../services/push_notification_service.dart';
import 'package:flutter/foundation.dart';

final deliveredAlertStoreProvider = Provider<DeliveredAlertStore>((ref) {
  return DeliveredAlertStore();
});

final localNotificationServiceProvider =
    Provider<LocalNotificationService>((ref) {
  return FlutterLocalNotificationService(
    deliveredAlertStore: ref.watch(deliveredAlertStoreProvider),
  );
});

final notificationPreferencesRepositoryProvider =
    Provider<NotificationPreferencesRepository>((ref) {
  final isConfigured = ref.watch(supabaseInitializedProvider);
  if (isConfigured) {
    try {
      final client = Supabase.instance.client;
      return SupabaseNotificationPreferencesRepository(client);
    } catch (_) {
      // Fall back to local repository in tests that mock Supabase flags.
    }
  }
  return LocalNotificationPreferencesRepository();
});

final pushNotificationServiceProvider = Provider<PushNotificationService>((ref) {
  final service = PushNotificationService(
    preferencesRepository: ref.watch(notificationPreferencesRepositoryProvider),
    localNotificationService: ref.watch(localNotificationServiceProvider),
    deliveredAlertStore: ref.watch(deliveredAlertStoreProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

final notificationCoordinatorProvider =
    Provider<NotificationCoordinator>((ref) {
  return NotificationCoordinator(
    localService: ref.watch(localNotificationServiceProvider),
    preferencesRepository: ref.watch(notificationPreferencesRepositoryProvider),
  );
});

/// Loads and updates the signed-in user's reminder preferences and keeps local
/// scheduled notifications synchronized.
class NotificationPreferencesController
    extends AsyncNotifier<NotificationPreferences> {
  @override
  Future<NotificationPreferences> build() async {
    final user = ref.watch(currentUserProvider);
    if (user == null) {
      return const NotificationPreferences();
    }
    return ref
    .watch(notificationPreferencesRepositoryProvider)
    .getPreferences()
    .timeout(const Duration(seconds: 15));
  }

Future<NotificationPreferences> savePreferences(
  NotificationPreferences preferences,
) async {
  try {
    // Save preferences with a 15-second timeout.
    final saved = await ref
        .read(notificationPreferencesRepositoryProvider)
        .savePreferences(preferences)
        .timeout(const Duration(seconds: 15));

    // Update the saved preferences.
    state = AsyncData(saved);

   // Synchronize local notifications separately.
try {
  final items = await ref
      .read(itemsControllerProvider.future)
      .timeout(const Duration(seconds: 20));

  await ref
      .read(notificationCoordinatorProvider)
      .syncInventory(
        items,
        preferences: saved,
      )
      .timeout(const Duration(seconds: 20));
} catch (error, stackTrace) {
 debugPrint('Notification scheduling failed: $error');
debugPrintStack(stackTrace: stackTrace);
}

    // Firebase synchronization is skipped for now.
    return saved;
  } catch (error, stackTrace) {
    // Keep the existing settings data instead of
    // leaving the entire screen in loading state.
    Error.throwWithStackTrace(error, stackTrace);
  }
}
  Future<bool> requestPermissions() {
    return ref.read(localNotificationServiceProvider).requestPermissions();
  }
}

final notificationPreferencesControllerProvider = AsyncNotifierProvider<
    NotificationPreferencesController, NotificationPreferences>(
  NotificationPreferencesController.new,
);
