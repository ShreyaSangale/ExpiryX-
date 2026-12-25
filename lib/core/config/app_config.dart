/// Runtime environment configuration supplied via `--dart-define`
/// or `--dart-define-from-file`.
///
/// Never hardcode credentials or include Supabase service-role keys here.
class AppConfig {
  const AppConfig({
    required this.supabaseUrl,
    required this.supabaseAnonKey,
  });

  /// Creates [AppConfig] from compile-time `--dart-define` environment variables.
  factory AppConfig.fromEnvironment() {
    const publishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
    return const AppConfig(
      supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
      supabaseAnonKey: publishableKey != '' ? publishableKey : anonKey,
    );
  }

  static const String appName = 'ExpiryX';

  final String supabaseUrl;
  final String supabaseAnonKey;

  /// Returns `true` when both the URL and anon/publishable key are present
  /// and the URL uses HTTP/HTTPS.
  bool get isSupabaseConfigured {
    final trimmedUrl = supabaseUrl.trim();
    final trimmedKey = supabaseAnonKey.trim();
    if (trimmedUrl.isEmpty || trimmedKey.isEmpty) {
      return false;
    }
    final uri = Uri.tryParse(trimmedUrl);
    return uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }
}
