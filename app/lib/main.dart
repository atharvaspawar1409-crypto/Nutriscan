import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app.dart';
import 'config/app_config.dart';
import 'services/allergy_service.dart';
import 'services/api_service.dart';
import 'services/device_ocr_service.dart';
import 'services/auth_service.dart';
import 'services/history_service.dart';
import 'services/notification_service.dart';
import 'services/product_service.dart';
import 'services/scanner_service.dart';
import 'services/supabase_service.dart';
import 'state/app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts are bundled in assets/google_fonts, so the app works offline.
  GoogleFonts.config.allowRuntimeFetching = false;
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  if (!AppConfig.isSupabaseConfigured) {
    runApp(const NutriScanSetupApp());
    return;
  }

  String? startupError;
  try {
    await SupabaseService.initialize();
  } catch (_) {
    startupError = 'Could not start the connection to the NutriScan database.';
  }
  if (startupError != null) {
    runApp(NutriScanSetupApp(error: startupError));
    return;
  }

  final client = SupabaseService.client;
  final auth = AuthService(client);
  final services = AppServices(
    auth: auth,
    allergy: AllergyService(client),
    history: HistoryService(client),
    notifications: NotificationService(client),
    api: ApiService(tokenProvider: auth.validAccessToken),
    scanner: ScannerService(),
    products: ProductService(client),
    deviceOcr: DeviceOcrService(),
  );
  runApp(NutriScanApp(state: AppState(services)));
}
