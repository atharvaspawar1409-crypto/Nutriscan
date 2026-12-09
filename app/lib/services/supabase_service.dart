import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';

/// Starts Supabase once at app launch. The session is stored securely on the
/// device and refreshed automatically, so users stay signed in between launches.
class SupabaseService {
  SupabaseService._();

  static bool _initialized = false;

  static bool get isReady => _initialized;

  static SupabaseClient get client => Supabase.instance.client;

  static Future<void> initialize() async {
    if (_initialized || !AppConfig.isSupabaseConfigured) return;
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
      authOptions: const FlutterAuthClientOptions(authFlowType: AuthFlowType.pkce),
    );
    _initialized = true;
  }
}
