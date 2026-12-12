import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nutriscan/models/allergy_profile_model.dart';
import 'package:nutriscan/services/allergy_service.dart';
import 'package:nutriscan/services/api_service.dart';
import 'package:nutriscan/services/device_ocr_service.dart';
import 'package:nutriscan/services/auth_service.dart';
import 'package:nutriscan/services/history_service.dart';
import 'package:nutriscan/services/notification_service.dart';
import 'package:nutriscan/services/product_service.dart';
import 'package:nutriscan/services/scanner_service.dart';
import 'package:nutriscan/state/app_state.dart';
import 'package:nutriscan/theme/app_theme.dart';

class MockAuthService extends Mock implements AuthService {}

class MockAllergyService extends Mock implements AllergyService {}

class MockHistoryService extends Mock implements HistoryService {}

class MockNotificationService extends Mock implements NotificationService {}

class MockApiService extends Mock implements ApiService {}

class MockScannerService extends Mock implements ScannerService {}

class MockProductService extends Mock implements ProductService {}

class MockDeviceOcrService extends Mock implements DeviceOcrService {}

/// Fresh mocks wired into a real AppState.
class TestHarness {
  TestHarness() {
    state = AppState(AppServices(
      auth: auth,
      allergy: allergy,
      history: history,
      notifications: notifications,
      api: api,
      scanner: scanner,
      products: products,
      deviceOcr: deviceOcr,
    ));
  }

  final auth = MockAuthService();
  final allergy = MockAllergyService();
  final history = MockHistoryService();
  final notifications = MockNotificationService();
  final api = MockApiService();
  final scanner = MockScannerService();
  final products = MockProductService();
  final deviceOcr = MockDeviceOcrService();
  late final AppState state;

  /// Shows [screen] inside the real theme and AppScope. A phone-sized surface is used
  /// so layouts match a real device.
  Future<void> pump(WidgetTester tester, Widget screen) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(theme: AppTheme.light(), home: screen),
    ));
    await tester.runAsync(GoogleFonts.pendingFonts);
    await settle(tester);
  }
}

/// Like pumpAndSettle, but safe with the looping mascot animations.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

AllergyProfile profile(String id, String name, List<String> allergens, {bool active = false}) =>
    AllergyProfile(id: id, profileName: name, allergens: allergens, isActive: active);

/// Scrolls until [finder] is visible, then taps it.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await settle(tester);
  await tester.tap(finder);
  await settle(tester);
}
