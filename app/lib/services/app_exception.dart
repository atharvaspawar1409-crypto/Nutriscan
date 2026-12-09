import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// An error with a message that is safe and helpful to show to the user.
class AppException implements Exception {
  const AppException(this.message, {this.code, this.retryable = false});

  final String message;
  final String? code;
  final bool retryable;

  @override
  String toString() => message;

  static const noInternet = AppException(
    'No internet connection. Check your connection and try again.',
    code: 'offline',
    retryable: true,
  );

  static const timeout = AppException(
    'This is taking too long. Please check your connection and try again.',
    code: 'timeout',
    retryable: true,
  );

  static const sessionExpired = AppException(
    'Your session has expired. Please log in again.',
    code: 'session_expired',
  );

  /// Converts any error into a friendly AppException. Technical details are never shown.
  static AppException from(Object error, {String fallback = 'Something went wrong. Please try again.'}) {
    if (error is AppException) return error;
    if (error is SocketException || error is HandshakeException) return noInternet;
    if (error is TimeoutException) return timeout;
    if (error is AuthException) return _fromAuth(error);
    if (error is PostgrestException) return _fromPostgrest(error, fallback);
    if (error is StorageException) return AppException(fallback);
    final text = error.toString();
    if (text.contains('SocketException') || text.contains('Failed host lookup') ||
        text.contains('ClientException')) {
      return noInternet;
    }
    return AppException(fallback);
  }

  static AppException _fromAuth(AuthException e) {
    final code = e.code ?? '';
    final msg = e.message.toLowerCase();
    if (code == 'invalid_credentials' || msg.contains('invalid login credentials')) {
      return const AppException('Incorrect email or password.', code: 'invalid_credentials');
    }
    if (code == 'email_not_confirmed' || msg.contains('email not confirmed')) {
      return const AppException(
        'Please confirm your email first. Check your inbox for the confirmation link.',
        code: 'email_not_confirmed',
      );
    }
    if (code == 'user_already_exists' || code == 'email_exists' || msg.contains('already registered')) {
      return const AppException('An account with this email already exists. Try logging in.',
          code: 'user_already_exists');
    }
    if (code == 'weak_password' || msg.contains('password should')) {
      return const AppException('That password is too weak. Use at least 8 characters with letters and numbers.',
          code: 'weak_password');
    }
    if (code == 'same_password') {
      return const AppException('Your new password must be different from the old one.', code: 'same_password');
    }
    if (code.contains('rate_limit') || e.statusCode == '429') {
      return const AppException('Too many attempts. Please wait a minute and try again.', code: 'rate_limited');
    }
    if (code == 'session_not_found' || code == 'refresh_token_not_found' || e is AuthSessionMissingException) {
      return sessionExpired;
    }
    if (e is AuthRetryableFetchException) return noInternet;
    return const AppException('Sign-in failed. Please try again.');
  }

  static AppException _fromPostgrest(PostgrestException e, String fallback) {
    if (e.code == 'PGRST301' || e.code == '401' || (e.message.toLowerCase().contains('jwt'))) {
      return sessionExpired;
    }
    if (e.code == '23505') {
      return const AppException('This already exists. Please use a different name.', code: 'duplicate');
    }
    if (e.code == '23514' || e.code == '22001') {
      return const AppException('Some of the information is not valid. Please check it and try again.',
          code: 'invalid');
    }
    return AppException(fallback);
  }
}
