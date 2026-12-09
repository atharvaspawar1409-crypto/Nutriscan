import 'package:material_ui/material_ui.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

/// Typography: Poppins for interface text, Cormorant Garamond for brand headings.
class AppTextStyles {
  AppTextStyles._();

  static TextStyle brand({double size = 34, Color color = AppColors.deepNavy}) =>
      GoogleFonts.cormorantGaramond(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color,
        height: 1.1,
        letterSpacing: 0.2,
      );

  static TextTheme textTheme() {
    final base = GoogleFonts.poppinsTextTheme();
    return base.copyWith(
      displaySmall: base.displaySmall?.copyWith(
          fontSize: 30, fontWeight: FontWeight.w600, color: AppColors.deepNavy),
      headlineMedium: base.headlineMedium?.copyWith(
          fontSize: 24, fontWeight: FontWeight.w600, color: AppColors.deepNavy),
      headlineSmall: base.headlineSmall?.copyWith(
          fontSize: 20, fontWeight: FontWeight.w600, color: AppColors.deepNavy),
      titleLarge: base.titleLarge?.copyWith(
          fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.deepNavy),
      titleMedium: base.titleMedium?.copyWith(
          fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.deepNavy),
      titleSmall: base.titleSmall?.copyWith(
          fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.deepNavy),
      bodyLarge: base.bodyLarge?.copyWith(
          fontSize: 16, color: AppColors.deepNavy, height: 1.45),
      bodyMedium: base.bodyMedium?.copyWith(
          fontSize: 14, color: AppColors.textBlue, height: 1.45),
      bodySmall: base.bodySmall?.copyWith(
          fontSize: 12.5, color: AppColors.textBlue, height: 1.4),
      labelLarge: base.labelLarge?.copyWith(
          fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 0.2),
      labelMedium: base.labelMedium?.copyWith(
          fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.textBlue),
    );
  }
}
