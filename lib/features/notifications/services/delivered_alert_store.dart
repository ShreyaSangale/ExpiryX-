import 'package:shared_preferences/shared_preferences.dart';

/// Persists delivered alert idempotency keys locally so duplicate alerts
/// (across local schedules and delayed/foreground FCM pushes) are suppressed.
class DeliveredAlertStore {
  DeliveredAlertStore({
    Future<SharedPreferences> Function()? sharedPreferencesProvider,
  }) : _sharedPreferencesProvider =
            sharedPreferencesProvider ?? SharedPreferences.getInstance;

  static const String _storageKey = 'expiryx_delivered_alert_keys';
  static const int _maxStoredKeys = 500;

  final Future<SharedPreferences> Function() _sharedPreferencesProvider;
  final Set<String> _memoryKeys = <String>{};
  bool _loaded = false;

  Future<Set<String>> getDeliveredKeys() async {
    if (_loaded) {
      return Set<String>.unmodifiable(_memoryKeys);
    }
    try {
      final prefs = await _sharedPreferencesProvider();
      final list = prefs.getStringList(_storageKey) ?? const <String>[];
      _memoryKeys
        ..clear()
        ..addAll(list);
      _loaded = true;
    } catch (_) {
      _loaded = true;
    }
    return Set<String>.unmodifiable(_memoryKeys);
  }

  Future<bool> hasDelivered(String idempotencyKey) async {
    final keys = await getDeliveredKeys();
    return keys.contains(idempotencyKey);
  }

  Future<void> markDelivered(String idempotencyKey) async {
    if (idempotencyKey.trim().isEmpty) return;
    await getDeliveredKeys();
    if (!_memoryKeys.add(idempotencyKey)) {
      return;
    }
    while (_memoryKeys.length > _maxStoredKeys) {
      _memoryKeys.remove(_memoryKeys.first);
    }
    try {
      final prefs = await _sharedPreferencesProvider();
      await prefs.setStringList(_storageKey, _memoryKeys.toList());
    } catch (_) {
      // Non-fatal in headless/test environments.
    }
  }

  Future<void> clearAll() async {
    _memoryKeys.clear();
    _loaded = true;
    try {
      final prefs = await _sharedPreferencesProvider();
      await prefs.remove(_storageKey);
    } catch (_) {
      // Non-fatal.
    }
  }
}
