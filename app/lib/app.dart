import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/app_config.dart';
import 'screens/dashboard_screen.dart';
import 'screens/login_screen.dart';
import 'screens/reset_password_screen.dart';
import 'screens/splash_screen.dart';
import 'state/app_state.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'widgets/app_logo.dart';
import 'widgets/state_views.dart';

final navigatorKey = GlobalKey<NavigatorState>();

class NutriScanApp extends StatelessWidget {
  const NutriScanApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: MaterialApp(
        title: 'NutriScan',
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        theme: AppTheme.light(),
        builder: (context, child) {
          // Respect the user's font size, but cap it so layouts stay usable.
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(textScaler: media.textScaler.clamp(maxScaleFactor: 1.4)),
            child: child!,
          );
        },
        home: SplashScreen(next: () => const AuthGate()),
      ),
    );
  }
}

/// Shows the login screen or the dashboard depending on the session, and reacts to
/// sign-in, sign-out, expired sessions and password-recovery links.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  StreamSubscription<AuthState>? _sub;
  late bool _signedIn;

  @override
  void initState() {
    super.initState();
    final state = AppScope.read(context);
    _signedIn = state.services.auth.isSignedIn;
    if (_signedIn) state.refreshAll();
    _sub = state.services.auth.authStateChanges.listen(_onAuthChange, onError: (_) {});
  }

  void _onAuthChange(AuthState event) {
    if (!mounted) return;
    final state = AppScope.read(context);
    switch (event.event) {
      case AuthChangeEvent.passwordRecovery:
        navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => const ResetPasswordScreen()));
      case AuthChangeEvent.signedIn:
        if (!_signedIn) {
          setState(() => _signedIn = true);
          state.refreshAll();
        }
      case AuthChangeEvent.signedOut:
        state.clear();
        setState(() => _signedIn = false);
        navigatorKey.currentState?.popUntil((r) => r.isFirst);
      default:
        final hasSession = event.session != null;
        if (hasSession != _signedIn) setState(() => _signedIn = hasSession);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: _signedIn ? const DashboardScreen() : const LoginScreen(),
    );
  }
}

/// Shown when the app was built without its Supabase settings, instead of crashing.
class NutriScanSetupApp extends StatelessWidget {
  const NutriScanSetupApp({super.key, this.error});

  final String? error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Align(alignment: Alignment.centerLeft, child: AppLogoLockup()),
              const SizedBox(height: 32),
              Text('Setup needed', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 12),
              InfoBanner(
                tone: BannerTone.warning,
                message: error ??
                    'This build of NutriScan is missing its configuration: '
                        '${AppConfig.missingKeys.join(', ')}.',
              ),
              const SizedBox(height: 16),
              Text(
                'Copy app/config/dev.example.json to app/config/dev.json, fill in your Supabase project URL, '
                'publishable key and backend address, then run:\n\n'
                'flutter run --dart-define-from-file=config/dev.json',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.deepNavy),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
