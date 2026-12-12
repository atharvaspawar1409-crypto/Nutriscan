import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/allergy_profile_model.dart';
import '../models/scan_model.dart';
import '../models/user_model.dart';
import '../services/allergy_service.dart';
import '../services/api_service.dart';
import '../services/device_ocr_service.dart';
import '../services/auth_service.dart';
import '../services/history_service.dart';
import '../services/notification_service.dart';
import '../services/product_service.dart';
import '../services/scanner_service.dart';

/// All services the screens use. Created once in main.dart; tests can pass fakes.
class AppServices {
  AppServices({
    required this.auth,
    required this.allergy,
    required this.history,
    required this.notifications,
    required this.api,
    required this.scanner,
    required this.products,
    required this.deviceOcr,
  });

  final AuthService auth;
  final AllergyService allergy;
  final HistoryService history;
  final NotificationService notifications;
  final ApiService api;
  final ScannerService scanner;
  final ProductService products;
  final DeviceOcrService deviceOcr;
}

/// Shared, real data shown across screens (no demo values). Screens listen to it and
/// call the refresh methods after making changes.
class AppState extends ChangeNotifier {
  AppState(this.services);

  final AppServices services;

  UserModel? user;
  List<AllergyProfile> profiles = const [];
  int scanCount = 0;
  ScanRecord? latestScan;
  int unreadNotifications = 0;
  bool loading = false;
  String? loadError;

  AllergyProfile? get activeProfile {
    if (profiles.isEmpty) return null;
    return profiles.firstWhere((p) => p.isActive, orElse: () => profiles.first);
  }

  Future<void> refreshAll() async {
    // A free cloud server sleeps when unused and takes up to a minute to wake. Ping it now,
    // without waiting, so it is awake by the time the user takes a photo.
    unawaited(services.api.checkHealth());
    loading = true;
    loadError = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        services.auth.loadUser(),
        services.allergy.fetchProfiles(),
        services.history.countScans(),
        services.history.latestScan(),
        services.notifications.unreadCount(),
      ]);
      user = results[0] as UserModel?;
      profiles = results[1] as List<AllergyProfile>;
      scanCount = results[2] as int;
      latestScan = results[3] as ScanRecord?;
      unreadNotifications = results[4] as int;
    } catch (e) {
      loadError = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refreshProfiles() async {
    profiles = await services.allergy.fetchProfiles();
    notifyListeners();
  }

  Future<void> refreshScans() async {
    final results = await Future.wait([services.history.countScans(), services.history.latestScan()]);
    scanCount = results[0] as int;
    latestScan = results[1] as ScanRecord?;
    notifyListeners();
  }

  Future<void> refreshNotifications() async {
    unreadNotifications = await services.notifications.unreadCount();
    notifyListeners();
  }

  Future<void> setActiveProfile(AllergyProfile profile) async {
    await services.allergy.setActive(profile.id);
    profiles = [for (final p in profiles) p.copyWith(isActive: p.id == profile.id)];
    notifyListeners();
  }

  void setUser(UserModel? value) {
    user = value;
    notifyListeners();
  }

  void clear() {
    user = null;
    profiles = const [];
    scanCount = 0;
    latestScan = null;
    unreadNotifications = 0;
    loadError = null;
    notifyListeners();
  }
}

/// Makes AppState available to every screen: `AppScope.of(context)`.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found');
    return scope!.notifier!;
  }

  /// Read without listening (for use in callbacks).
  static AppState read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope not found');
    return scope!.notifier!;
  }
}
