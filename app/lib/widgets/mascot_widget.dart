import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// "Nutri", the NutriScan mascot: a friendly leaf-drop character holding a scanning lens.
///
/// Drawn in code (no image file), so it stays sharp at any size and always keeps its
/// proportions: it is laid out in a square box and never stretched.
enum MascotMood { happy, curious, thinking }

class MascotWidget extends StatelessWidget {
  const MascotWidget({
    super.key,
    this.size = 140,
    this.mood = MascotMood.happy,
    this.semanticLabel = 'NutriScan mascot',
  });

  final double size;
  final MascotMood mood;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _MascotPainter(mood)),
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  _MascotPainter(this.mood);

  final MascotMood mood;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100; // design grid is 100 x 100
    canvas.save();
    canvas.scale(s);

    // Soft ground shadow
    canvas.drawOval(
      const Rect.fromLTWH(26, 88, 48, 7),
      Paint()..color = AppColors.deepNavy.withValues(alpha: 0.12),
    );

    // Body: a rounded leaf-drop shape
    final body = Path()
      ..moveTo(50, 8)
      ..cubicTo(68, 22, 84, 40, 84, 58)
      ..cubicTo(84, 77, 69, 89, 50, 89)
      ..cubicTo(31, 89, 16, 77, 16, 58)
      ..cubicTo(16, 40, 32, 22, 50, 8)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFD6EAFB), AppColors.powderBlue, AppColors.primaryBlue],
        ).createShader(const Rect.fromLTWH(16, 8, 68, 81)),
    );
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = AppColors.deepNavy.withValues(alpha: 0.85),
    );

    // Leaf vein highlight
    final vein = Path()
      ..moveTo(50, 14)
      ..quadraticBezierTo(46, 26, 47, 34);
    canvas.drawPath(
      vein,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.4
        ..color = AppColors.white.withValues(alpha: 0.8),
    );

    // Cheeks
    final cheek = Paint()..color = const Color(0xFFF4A9A8).withValues(alpha: 0.55);
    canvas.drawCircle(const Offset(31, 63), 4.2, cheek);
    canvas.drawCircle(const Offset(69, 63), 4.2, cheek);

    // Eyes
    final eyeWhite = Paint()..color = AppColors.white;
    final pupil = Paint()..color = AppColors.deepNavy;
    final eyeY = mood == MascotMood.thinking ? 52.0 : 54.0;
    for (final x in [38.0, 62.0]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(x, eyeY), width: 11, height: 13), eyeWhite);
      final lookX = mood == MascotMood.curious ? 1.6 : 0.0;
      final lookY = mood == MascotMood.thinking ? -2.0 : 1.0;
      canvas.drawCircle(Offset(x + lookX, eyeY + lookY), 3.6, pupil);
      canvas.drawCircle(Offset(x + lookX + 1.3, eyeY + lookY - 1.4), 1.2, eyeWhite);
    }

    // Mouth
    final mouth = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.2
      ..color = AppColors.deepNavy;
    switch (mood) {
      case MascotMood.happy:
        canvas.drawArc(const Rect.fromLTWH(43, 61, 14, 10), 0.15, math.pi - 0.3, false, mouth);
      case MascotMood.curious:
        canvas.drawCircle(const Offset(50, 68), 2.4, mouth);
      case MascotMood.thinking:
        canvas.drawLine(const Offset(45, 68), const Offset(55, 67), mouth);
    }

    // Scanning lens held at the side
    final lensCenter = const Offset(82, 74);
    canvas.drawLine(
      const Offset(76, 68),
      const Offset(70, 61),
      Paint()
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = AppColors.deepNavy,
    );
    canvas.drawCircle(lensCenter, 9.5, Paint()..color = AppColors.white.withValues(alpha: 0.75));
    canvas.drawCircle(
      lensCenter,
      9.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = AppColors.deepNavy,
    );
    canvas.drawArc(
      Rect.fromCircle(center: lensCenter, radius: 5.5),
      math.pi * 1.1,
      math.pi * 0.5,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..color = AppColors.primaryBlue,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MascotPainter oldDelegate) => oldDelegate.mood != mood;
}
