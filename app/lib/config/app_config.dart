/// Build-time configuration.
///
/// Values come from `--dart-define-from-file=config/dev.json` (see
/// config/dev.example.json). Only PUBLIC values belong here: the Supabase project
/// URL, the Supabase publishable (anon) key and the backend address. The
/// Supabase service-role key must NEVER be placed in the app.
class AppConfig {
  AppConfig._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabasePublishableKey =
      String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const String apiBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Deep link Supabase sends users back to after email confirmation / password reset.
  /// Must also be added in Supabase > Authentication > URL Configuration > Redirect URLs.
  static const String authRedirectUrl = 'com.nutriscan.nutriscan://login-callback';

  static bool get isSupabaseConfigured =>
      supabaseUrl.startsWith('https://') && supabasePublishableKey.isNotEmpty;

  static bool get isApiConfigured => apiBaseUrl.startsWith('http');

  static List<String> get missingKeys => [
        if (!supabaseUrl.startsWith('https://')) 'SUPABASE_URL',
        if (supabasePublishableKey.isEmpty) 'SUPABASE_PUBLISHABLE_KEY',
        if (!isApiConfigured) 'API_BASE_URL',
      ];
}
