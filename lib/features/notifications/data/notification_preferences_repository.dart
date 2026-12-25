import '../domain/notification_preferences.dart';

/// Contract for persisting user reminder preferences and push device tokens.
abstract class NotificationPreferencesRepository {
  Future<NotificationPreferences> getPreferences();

  Future<NotificationPreferences> savePreferences(
    NotificationPreferences preferences,
  );

  Future<void> registerDeviceToken({
    required String token,
    required String platform,
    required String timezone,
  });

  Future<void> deactivateDeviceToken(String token);
}
