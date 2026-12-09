import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../models/user_model.dart';
import '../utils/constants.dart';
import 'app_exception.dart';

enum SignUpOutcome { signedIn, confirmEmail }

/// Everything related to accounts: sign up, log in, password reset, log out, delete account.
/// Passwords go straight to Supabase Auth; they are never stored by the app or in our tables.
class AuthService {
  AuthService(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  Session? get currentSession => _auth.currentSession;
  User? get currentUser => _auth.currentUser;
  bool get isSignedIn => currentSession != null;

  Stream<AuthState> get authStateChanges => _auth.onAuthStateChange;

  Future<void> signIn({required String email, required String password}) async {
    try {
      await _auth
          .signInWithPassword(email: email.trim(), password: password)
          .timeout(AppDurations.networkTimeout);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not log in. Please try again.');
    }
  }

  Future<SignUpOutcome> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    try {
      final res = await _auth
          .signUp(
            email: email.trim(),
            password: password,
            data: {'full_name': fullName.trim()},
            emailRedirectTo: AppConfig.authRedirectUrl,
          )
          .timeout(AppDurations.networkTimeout);
      // With "Confirm email" enabled (recommended), Supabase returns no session until confirmed.
      // An existing confirmed email also returns no session and an empty identities list.
      if (res.user != null && (res.user!.identities?.isEmpty ?? false)) {
        throw const AppException('An account with this email already exists. Try logging in.',
            code: 'user_already_exists');
      }
      return res.session != null ? SignUpOutcome.signedIn : SignUpOutcome.confirmEmail;
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not create your account. Please try again.');
    }
  }

  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth
          .resetPasswordForEmail(email.trim(), redirectTo: AppConfig.authRedirectUrl)
          .timeout(AppDurations.networkTimeout);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not send the reset email. Please try again.');
    }
  }

  /// Called after the user opens the reset link (Supabase signs them in for recovery).
  Future<void> updatePassword(String newPassword) async {
    try {
      await _auth.updateUser(UserAttributes(password: newPassword)).timeout(AppDurations.networkTimeout);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not update your password. Please try again.');
    }
  }

  Future<UserModel?> loadUser() async {
    final user = currentUser;
    if (user == null) return null;
    String? fullName = user.userMetadata?['full_name'] as String?;
    try {
      final row = await _client
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .maybeSingle()
          .timeout(AppDurations.networkTimeout);
      final dbName = row?['full_name'] as String?;
      if (dbName != null && dbName.trim().isNotEmpty) fullName = dbName;
    } catch (_) {
      // Fall back to the name saved at sign-up; the profile row is optional for display.
    }
    return UserModel(id: user.id, email: user.email ?? '', fullName: fullName);
  }

  Future<void> updateFullName(String fullName) async {
    final user = currentUser;
    if (user == null) throw AppException.sessionExpired;
    try {
      await _client
          .from('profiles')
          .upsert({'id': user.id, 'full_name': fullName.trim()})
          .timeout(AppDurations.networkTimeout);
      await _auth.updateUser(UserAttributes(data: {'full_name': fullName.trim()}));
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not save your name. Please try again.');
    }
  }

  /// Makes sure the session is still valid before an important request.
  Future<String> validAccessToken() async {
    var session = currentSession;
    if (session == null) throw AppException.sessionExpired;
    if (session.isExpired) {
      try {
        session = (await _auth.refreshSession()).session;
      } catch (_) {
        await signOut();
        throw AppException.sessionExpired;
      }
    }
    if (session == null) throw AppException.sessionExpired;
    return session.accessToken;
  }

  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (_) {
      // Even if the server can't be reached, the local session is cleared.
    }
  }

  /// Permanently deletes the account and ALL of its data (profiles, scans, notifications)
  /// via the `delete_my_account` database function. Cannot be undone.
  Future<void> deleteAccount() async {
    try {
      await _client.rpc('delete_my_account').timeout(AppDurations.networkTimeout);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not delete your account. Please try again.');
    }
    await signOut();
  }
}
