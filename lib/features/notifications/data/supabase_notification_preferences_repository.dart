import 'dart:convert';

import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/notification_preferences.dart';
import '../domain/notification_schedule_calculator.dart';
import 'notification_preferences_repository.dart';

/// Supabase-backed repository with local SharedPreferences fallback for
/// offline availability.
class SupabaseNotificationPreferencesRepository
    implements NotificationPreferencesRepository {
  SupabaseNotificationPreferencesRepository(
    this._client, {
    Future<SharedPreferences> Function()? sharedPreferencesProvider,
    Future<String> Function()? deviceTimezoneProvider,
  })  : _sharedPreferencesProvider =
            sharedPreferencesProvider ?? SharedPreferences.getInstance,
        _deviceTimezoneProvider =
            deviceTimezoneProvider ?? _readDeviceTimezone;

  static const String _prefsTable = 'notification_preferences';
  static const String _tokensTable = 'device_tokens';
  static const String _cacheKeyPrefix = 'expiryx_notification_prefs_';

  final SupabaseClient _client;
  final Future<SharedPreferences> Function() _sharedPreferencesProvider;
  final Future<String> Function() _deviceTimezoneProvider;

  static Future<String> _readDeviceTimezone() async {
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      return info.identifier;
    } catch (_) {
      return 'UTC';
    }
  }

  String _requireUserId() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty) {
      throw const AppException('You must be signed in to manage reminders.');
    }
    return userId;
  }

  Future<NotificationPreferences?> _readCached(String userId) async {
    try {
      final prefs = await _sharedPreferencesProvider();
      final raw = prefs.getString('$_cacheKeyPrefix$userId');
      if (raw == null || raw.isEmpty) return null;
      return NotificationPreferences.fromJson(
        Map<String, dynamic>.from(jsonDecode(raw) as Map),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeCached(
    String userId,
    NotificationPreferences preferences,
  ) async {
    try {
      final prefs = await _sharedPreferencesProvider();
      await prefs.setString(
        '$_cacheKeyPrefix$userId',
        jsonEncode(preferences.toUpsertJson(userId: userId)),
      );
    } catch (_) {
      // Cache failure should not block remote persistence.
    }
  }

  Future<NotificationPreferences> _defaultPreferences() async {
    final detectedTimezone = await _deviceTimezoneProvider();
    final validTimezone =
        NotificationScheduleCalculator.resolveLocation(detectedTimezone).name;
    return NotificationPreferences(timezone: validTimezone);
  }

  @override
  Future<NotificationPreferences> getPreferences() async {
    final userId = _requireUserId();
    try {
      final row = await _client
          .from(_prefsTable)
          .select()
          .eq('user_id', userId)
          .maybeSingle();

      if (row == null) {
        final defaults = await _defaultPreferences();
        await _writeCached(userId, defaults);
        return defaults;
      }

      final mapped = NotificationPreferences.fromJson(
        Map<String, dynamic>.from(row),
      );
      await _writeCached(userId, mapped);
      return mapped;
    } catch (error) {
      final cached = await _readCached(userId);
      if (cached != null) {
        return cached;
      }
      if (error is AppException) rethrow;
      return _defaultPreferences();
    }
  }

  @override
  Future<NotificationPreferences> savePreferences(
    NotificationPreferences preferences,
  ) async {
    final userId = _requireUserId();
    final validTimezone =
        NotificationScheduleCalculator.resolveLocation(preferences.timezone)
            .name;
    final normalized = preferences.copyWith(timezone: validTimezone);
    await _writeCached(userId, normalized);

    try {
      final row = await _client
          .from(_prefsTable)
          .upsert(normalized.toUpsertJson(userId: userId))
          .select()
          .single();

      final saved = NotificationPreferences.fromJson(
        Map<String, dynamic>.from(row),
      );
      await _writeCached(userId, saved);
      return saved;
    } catch (error) {
      throw AppException(mapErrorMessage(error), cause: error);
    }
  }

  @override
  Future<void> registerDeviceToken({
    required String token,
    required String platform,
    required String timezone,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty || token.trim().isEmpty) {
      return;
    }
    try {
      await _client.from(_tokensTable).upsert(
        {
          'user_id': userId,
          'token': token.trim(),
          'platform': platform,
          'timezone': timezone,
          'is_active': true,
        },
        onConflict: 'user_id,token',
      );
    } catch (_) {
      // Non-fatal: device token sync will retry on next token refresh or sign-in.
    }
  }

  @override
  Future<void> deactivateDeviceToken(String token) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null || userId.isEmpty || token.trim().isEmpty) {
      return;
    }
    try {
      await _client
          .from(_tokensTable)
          .update({'is_active': false})
          .eq('user_id', userId)
          .eq('token', token.trim());
    } catch (_) {
      // Non-fatal on sign-out/offline.
    }
  }
}
