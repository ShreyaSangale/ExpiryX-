import '../domain/notification_preferences.dart';
import 'notification_preferences_repository.dart';

/// In-memory/local fallback repository used when Supabase is unavailable
/// (e.g., offline or headless widget tests).
class LocalNotificationPreferencesRepository
    implements NotificationPreferencesRepository {
  LocalNotificationPreferencesRepository([NotificationPreferences? initial])
      : _current = initial ?? const NotificationPreferences();

  NotificationPreferences _current;
  final Map<String, bool> tokens = {};

  @override
  Future<NotificationPreferences> getPreferences() async => _current;

  @override
  Future<NotificationPreferences> savePreferences(
    NotificationPreferences preferences,
  ) async {
    _current = preferences;
    return _current;
  }

  @override
  Future<void> registerDeviceToken({
    required String token,
    required String platform,
    required String timezone,
  }) async {
    tokens[token] = true;
  }

  @override
  Future<void> deactivateDeviceToken(String token) async {
    tokens[token] = false;
  }
}
