import 'package:material_ui/material_ui.dart';

/// NutriScan brand palette. Use these everywhere instead of raw colour values.
class AppColors {
  AppColors._();

  // Brand
  static const deepNavy = Color(0xFF19365C);
  static const primaryBlue = Color(0xFF548BCB);
  static const iceBlue = Color(0xFFEDF6FF);
  static const powderBlue = Color(0xFFB9D9F5);
  static const lightBackground = Color(0xFFF5FAFF);
  static const textBlue = Color(0xFF6685A5);
  static const white = Color(0xFFFFFFFF);

  // Supporting tones
  static const navySoft = Color(0xFF2A4D7A);
  static const divider = Color(0xFFDCE9F6);
  static const shadow = Color(0x1A19365C);

  // Result colours: soft, never neon. Always paired with an icon and a text label.
  static const danger = Color(0xFFD9534F);
  static const dangerSoft = Color(0xFFFDECEC);
  static const dangerText = Color(0xFF9B2C2C);
  static const warning = Color(0xFFE3A008);
  static const warningSoft = Color(0xFFFFF6E0);
  static const warningText = Color(0xFF8A5A00);
  static const success = Color(0xFF3FA66B);
  static const successSoft = Color(0xFFE8F6EE);
  static const successText = Color(0xFF1E6B43);

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF1F4573), Color(0xFF3E73B0), primaryBlue],
  );

  static const splashGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF15304F), deepNavy, Color(0xFF2F62A0)],
  );

  static const softGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [white, iceBlue],
  );
}
