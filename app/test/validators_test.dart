import 'package:flutter_test/flutter_test.dart';
import 'package:nutriscan/utils/validators.dart';

void main() {
  group('email', () {
    test('rejects empty and malformed addresses', () {
      expect(Validators.email(''), isNotNull);
      expect(Validators.email('   '), isNotNull);
      expect(Validators.email('name@'), isNotNull);
      expect(Validators.email('name@site'), isNotNull);
      expect(Validators.email('name site@x.com'), isNotNull);
    });
    test('accepts normal addresses, ignoring outer spaces', () {
      expect(Validators.email('a.b+tag@example.co.in'), isNull);
      expect(Validators.email('  user@example.com '), isNull);
    });
  });

  group('passwords', () {
    test('login only requires a value', () {
      expect(Validators.loginPassword(''), isNotNull);
      expect(Validators.loginPassword('x'), isNull);
    });
    test('new password needs 8+ chars, a letter and a number', () {
      expect(Validators.newPassword(''), 'Please create a password.');
      expect(Validators.newPassword('abc12'), 'Use at least 8 characters.');
      expect(Validators.newPassword('12345678'), 'Include at least one letter.');
      expect(Validators.newPassword('abcdefgh'), 'Include at least one number.');
      expect(Validators.newPassword(' abcdef12'), isNotNull);
      expect(Validators.newPassword('abcdef12'), isNull);
    });
    test('confirm must match', () {
      expect(Validators.confirmPassword('', 'abcdef12'), isNotNull);
      expect(Validators.confirmPassword('abcdef13', 'abcdef12'), 'Passwords do not match.');
      expect(Validators.confirmPassword('abcdef12', 'abcdef12'), isNull);
    });
  });

  group('names', () {
    test('full name', () {
      expect(Validators.fullName(''), isNotNull);
      expect(Validators.fullName('A'), isNotNull);
      expect(Validators.fullName('R2D2'), isNotNull);
      expect(Validators.fullName('Aarav Sharma'), isNull);
      expect(Validators.fullName("Anne-Marie O'Neil"), isNull);
      expect(Validators.fullName('आरव शर्मा'), isNull);
    });
    test('profile name must be unique, case-insensitively', () {
      expect(Validators.profileName(''), isNotNull);
      expect(Validators.profileName('Mum', existing: ['mum']), isNotNull);
      expect(Validators.profileName('Dad', existing: ['Mum']), isNull);
    });
  });

  group('allergens', () {
    test('custom allergen rules', () {
      expect(Validators.customAllergen('', []), isNotNull);
      expect(Validators.customAllergen('k', []), isNotNull);
      expect(Validators.customAllergen('kiwi!', []), isNotNull);
      expect(Validators.customAllergen('kiwi', ['Kiwi']), isNotNull);
      expect(Validators.customAllergen('  kiwi  fruit ', []), isNull);
    });
    test('normalizes spacing and capitalises', () {
      expect(Validators.normalizeAllergen('  tree   nuts '), 'Tree nuts');
      expect(Validators.normalizeAllergen('   '), '');
    });
    test('selection cannot be empty', () {
      expect(Validators.allergenSelection([]), isNotNull);
      expect(Validators.allergenSelection(['Milk']), isNull);
    });
    test('ingredient text', () {
      expect(Validators.ingredientText(''), isNotNull);
      expect(Validators.ingredientText('ab'), isNotNull);
      expect(Validators.ingredientText('Wheat flour, sugar'), isNull);
    });
  });
}
