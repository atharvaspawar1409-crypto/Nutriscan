import 'constants.dart';

/// Form validators. Each returns an error message, or null when the value is valid.
class Validators {
  Validators._();

  static final _email = RegExp(r"^[\w.!#$%&'*+/=?^`{|}~-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}$");

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Please enter your email address.';
    if (!_email.hasMatch(v)) return 'Please enter a valid email address.';
    return null;
  }

  /// Login: only checks the field is filled (the server decides if it's correct).
  static String? loginPassword(String? value) {
    if ((value ?? '').isEmpty) return 'Please enter your password.';
    return null;
  }

  /// Registration / new password rules.
  static String? newPassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Please create a password.';
    if (v.length < 8) return 'Use at least 8 characters.';
    if (!RegExp(r'[A-Za-z]').hasMatch(v)) return 'Include at least one letter.';
    if (!RegExp(r'\d').hasMatch(v)) return 'Include at least one number.';
    if (v.trim() != v) return 'Password cannot start or end with a space.';
    return null;
  }

  static String? confirmPassword(String? value, String password) {
    if ((value ?? '').isEmpty) return 'Please confirm your password.';
    if (value != password) return 'Passwords do not match.';
    return null;
  }

  static String? fullName(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Please enter your name.';
    if (v.length < 2) return 'Name is too short.';
    if (v.length > 60) return 'Name must be 60 characters or fewer.';
    if (!RegExp(r"^[\p{L}\p{M}][\p{L}\p{M} .'-]*$", unicode: true).hasMatch(v)) {
      return 'Please use letters only.';
    }
    return null;
  }

  static String? profileName(String? value, {Iterable<String> existing = const []}) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Please give this profile a name.';
    if (v.length > AppLimits.profileNameMax) {
      return 'Profile name must be ${AppLimits.profileNameMax} characters or fewer.';
    }
    if (existing.any((e) => e.trim().toLowerCase() == v.toLowerCase())) {
      return 'You already have a profile with this name.';
    }
    return null;
  }

  /// Validates a custom allergen the user types in.
  static String? customAllergen(String? value, List<String> current) {
    final v = normalizeAllergen(value ?? '');
    if (v.isEmpty) return 'Type an allergen name.';
    if (v.length < 2) return 'Allergen name is too short.';
    if (v.length > AppLimits.customAllergenMax) {
      return 'Allergen name must be ${AppLimits.customAllergenMax} characters or fewer.';
    }
    if (!RegExp(r"^[\p{L}\p{M}0-9][\p{L}\p{M}0-9 '&()/-]*$", unicode: true).hasMatch(v)) {
      return 'Please use letters and numbers only.';
    }
    if (current.any((e) => e.toLowerCase() == v.toLowerCase())) {
      return '"$v" is already in this profile.';
    }
    if (current.length >= AppLimits.allergensPerProfileMax) {
      return 'A profile can have up to ${AppLimits.allergensPerProfileMax} allergens.';
    }
    return null;
  }

  static String? allergenSelection(List<String> allergens) {
    if (allergens.isEmpty) return 'Select at least one allergen.';
    return null;
  }

  static String? ingredientText(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'There is no ingredient text to analyse.';
    if (v.length < 3) return 'The ingredient text is too short.';
    if (v.length > AppLimits.ingredientTextMax) return 'The ingredient text is too long.';
    return null;
  }

  /// "  tree   nuts " -> "Tree nuts"
  static String normalizeAllergen(String value) {
    final v = value.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (v.isEmpty) return v;
    return v[0].toUpperCase() + v.substring(1);
  }
}
