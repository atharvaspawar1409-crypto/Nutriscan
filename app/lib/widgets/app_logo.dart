import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// NutriScan logo mark: a leaf inside scanner corner brackets.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 44, this.onDark = false});

  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'NutriScan logo',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _LogoPainter(onDark)),
      ),
    );
  }
}

/// Logo mark plus the "NutriScan" wordmark.
class AppLogoLockup extends StatelessWidget {
  const AppLogoLockup({super.key, this.size = 36, this.onDark = false});

  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppLogo(size: size, onDark: onDark),
        SizedBox(width: size * 0.28),
        Text(
          'NutriScan',
          style: AppTextStyles.brand(
            size: size * 0.72,
            color: onDark ? AppColors.white : AppColors.deepNavy,
          ),
        ),
      ],
    );
  }
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.onDark);

  final bool onDark;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 48;
    canvas.scale(s);

    final bg = RRect.fromRectAndRadius(const Rect.fromLTWH(0, 0, 48, 48), const Radius.circular(14));
    canvas.drawRRect(
      bg,
      Paint()
        ..shader = (onDark
                ? const LinearGradient(colors: [Color(0x33FFFFFF), Color(0x14FFFFFF)])
                : AppColors.heroGradient)
            .createShader(const Rect.fromLTWH(0, 0, 48, 48)),
    );

    final bracket = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = AppColors.white;
    const m = 9.0, l = 7.0, e = 39.0;
    for (final c in [
      [const Offset(m, m + l), const Offset(m, m), const Offset(m + l, m)],
      [const Offset(e - l, m), const Offset(e, m), const Offset(e, m + l)],
      [const Offset(m, e - l), const Offset(m, e), const Offset(m + l, e)],
      [const Offset(e - l, e), const Offset(e, e), const Offset(e, e - l)],
    ]) {
      canvas.drawPath(
        Path()
          ..moveTo(c[0].dx, c[0].dy)
          ..lineTo(c[1].dx, c[1].dy)
          ..lineTo(c[2].dx, c[2].dy),
        bracket,
      );
    }

    final leaf = Path()
      ..moveTo(17, 31)
      ..cubicTo(16, 21, 23, 15, 32, 16)
      ..cubicTo(33, 25, 27, 32, 17, 31)
      ..close();
    canvas.drawPath(leaf, Paint()..color = AppColors.powderBlue);
    canvas.drawLine(
      const Offset(18, 30),
      const Offset(28, 20),
      Paint()
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = AppColors.deepNavy,
    );
  }

  @override
  bool shouldRepaint(covariant _LogoPainter oldDelegate) => oldDelegate.onDark != onDark;
}
