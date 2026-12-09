import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nutriscan/screens/forgot_password_screen.dart';
import 'package:nutriscan/screens/login_screen.dart';
import 'package:nutriscan/screens/signup_screen.dart';
import 'package:nutriscan/services/app_exception.dart';
import 'package:nutriscan/services/auth_service.dart';

import 'helpers.dart';

void main() {
  late TestHarness h;
  setUp(() => h = TestHarness());

  group('Login', () {
    testWidgets('shows validation errors and does not call the server', (tester) async {
      await h.pump(tester, const LoginScreen());
      await tapVisible(tester, find.byKey(const Key('login_submit')));

      expect(find.text('Please enter your email address.'), findsOneWidget);
      expect(find.text('Please enter your password.'), findsOneWidget);
      verifyNever(() => h.auth.signIn(email: any(named: 'email'), password: any(named: 'password')));
    });

    testWidgets('rejects an invalid email', (tester) async {
      await h.pump(tester, const LoginScreen());
      await tester.enterText(find.descendant(of: find.byKey(const Key('login_email')), matching: find.byType(TextFormField)), 'not-an-email');
      await tester.enterText(find.descendant(of: find.byKey(const Key('login_password')), matching: find.byType(TextFormField)), 'secret');
      await tapVisible(tester, find.byKey(const Key('login_submit')));
      expect(find.text('Please enter a valid email address.'), findsOneWidget);
    });

    testWidgets('sends credentials and shows the server error message', (tester) async {
      when(() => h.auth.signIn(email: any(named: 'email'), password: any(named: 'password')))
          .thenThrow(const AppException('Incorrect email or password.'));
      await h.pump(tester, const LoginScreen());
      await tester.enterText(find.descendant(of: find.byKey(const Key('login_email')), matching: find.byType(TextFormField)), 'user@example.com');
      await tester.enterText(find.descendant(of: find.byKey(const Key('login_password')), matching: find.byType(TextFormField)), 'wrongpass1');
      await tapVisible(tester, find.byKey(const Key('login_submit')));

      verify(() => h.auth.signIn(email: 'user@example.com', password: 'wrongpass1')).called(1);
      expect(find.byKey(const Key('login_error')), findsOneWidget);
      expect(find.text('Incorrect email or password.'), findsOneWidget);
    });

    testWidgets('navigates to sign up and forgot password', (tester) async {
      await h.pump(tester, const LoginScreen());
      await tapVisible(tester, find.byKey(const Key('go_signup')));
      expect(find.byType(SignupScreen), findsOneWidget);

      await tester.pageBack();
      await settle(tester);
      await tapVisible(tester, find.text('Forgot password?'));
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    });
  });

  group('Sign up', () {
    Finder field(String key) =>
        find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextFormField));

    testWidgets('validates every field', (tester) async {
      await h.pump(tester, const SignupScreen());
      await tester.enterText(field('signup_name'), 'A');
      await tester.enterText(field('signup_email'), 'bad');
      await tester.enterText(field('signup_password'), 'short1');
      await tester.enterText(field('signup_confirm'), 'other');
      await tapVisible(tester, find.byKey(const Key('signup_submit')));

      expect(find.text('Name is too short.'), findsOneWidget);
      expect(find.text('Please enter a valid email address.'), findsOneWidget);
      expect(find.text('Use at least 8 characters.'), findsOneWidget);
      expect(find.text('Passwords do not match.'), findsOneWidget);
      verifyNever(() => h.auth.signUp(
          fullName: any(named: 'fullName'), email: any(named: 'email'), password: any(named: 'password')));
    });

    testWidgets('valid form calls sign up', (tester) async {
      when(() => h.auth.signUp(
              fullName: any(named: 'fullName'), email: any(named: 'email'), password: any(named: 'password')))
          .thenAnswer((_) async => SignUpOutcome.confirmEmail);
      await h.pump(tester, const SignupScreen());
      await tester.enterText(field('signup_name'), 'Aarav Sharma');
      await tester.enterText(field('signup_email'), 'aarav@example.com');
      await tester.enterText(field('signup_password'), 'goodpass1');
      await tester.enterText(field('signup_confirm'), 'goodpass1');
      await tapVisible(tester, find.byKey(const Key('signup_submit')));

      verify(() => h.auth.signUp(
          fullName: any(named: 'fullName'), email: any(named: 'email'), password: 'goodpass1')).called(1);
    });

    testWidgets('shows the duplicate-account error', (tester) async {
      when(() => h.auth.signUp(
              fullName: any(named: 'fullName'), email: any(named: 'email'), password: any(named: 'password')))
          .thenThrow(const AppException('An account with this email already exists. Try logging in.'));
      await h.pump(tester, const SignupScreen());
      await tester.enterText(field('signup_name'), 'Aarav Sharma');
      await tester.enterText(field('signup_email'), 'aarav@example.com');
      await tester.enterText(field('signup_password'), 'goodpass1');
      await tester.enterText(field('signup_confirm'), 'goodpass1');
      await tapVisible(tester, find.byKey(const Key('signup_submit')));

      expect(find.byKey(const Key('signup_error')), findsOneWidget);
    });
  });
}
