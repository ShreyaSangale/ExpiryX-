import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Provides runtime [AppConfig] values. Can be overridden in tests.
final appConfigProvider = Provider<AppConfig>((ref) {
  return AppConfig.fromEnvironment();
});

/// Indicates whether [Supabase] has been initialized for the current run.
final supabaseInitializedProvider = Provider<bool>((ref) {
  final config = ref.watch(appConfigProvider);
  if (!config.isSupabaseConfigured) {
    return false;
  }
  try {
    Supabase.instance.client;
    return true;
  } catch (_) {
    return false;
  }
});

/// Provides the initialized [SupabaseClient].
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  final isInitialized = ref.watch(supabaseInitializedProvider);
  if (!isInitialized) {
    throw StateError(
      'Supabase is not configured. Provide SUPABASE_URL and SUPABASE_ANON_KEY '
      'via --dart-define or --dart-define-from-file.',
    );
  }
  return Supabase.instance.client;
});
