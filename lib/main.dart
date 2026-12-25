import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/app_config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final config = AppConfig.fromEnvironment();
  debugPrint('Supabase URL loaded: ${config.supabaseUrl.isNotEmpty}');
debugPrint('Supabase key loaded: ${config.supabaseAnonKey.isNotEmpty}');
  if (config.isSupabaseConfigured) {
    await Supabase.initialize(
      url: config.supabaseUrl,
      publishableKey: config.supabaseAnonKey,
    );
  }

  runApp(
    const ProviderScope(
      child: ExpiryXApp(),
    ),
  );
}
