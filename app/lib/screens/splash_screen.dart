import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_logo.dart';
import '../widgets/mascot_widget.dart';

/// Animated brand intro, then fades into the login screen or dashboard.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.next, this.duration = const Duration(milliseconds: 2600)});

  final Widget Function() next;
  final Duration duration;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(widget.duration, _goNext);
  }

  void _goNext() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 600),
        pageBuilder: (_, _, _) => widget.next(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final size = MediaQuery.sizeOf(context);
    final mascotSize = (size.shortestSide * 0.42).clamp(120.0, 200.0);

    Widget mascot = MascotWidget(size: mascotSize, semanticLabel: 'NutriScan mascot waving hello');
    if (!reduceMotion) {
      mascot = mascot
          .animate()
          .fadeIn(duration: 500.ms, delay: 250.ms)
          .scale(begin: const Offset(0.6, 0.6), curve: Curves.easeOutBack, duration: 700.ms, delay: 250.ms)
          .then()
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .moveY(begin: 0, end: -10, duration: 1600.ms, curve: Curves.easeInOut);
    }

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.splashGradient),
        child: Stack(
          children: [
            // Soft glows
            Positioned(top: -size.width * 0.3, left: -size.width * 0.2, child: _Glow(size: size.width * 0.9)),
            Positioned(bottom: -size.width * 0.35, right: -size.width * 0.3, child: _Glow(size: size.width)),
            SafeArea(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const AppLogo(size: 64, onDark: true)
                        .animate()
                        .fadeIn(duration: 500.ms)
                        .slideY(begin: -0.3, curve: Curves.easeOut),
                    const SizedBox(height: 26),
                    mascot,
                    const SizedBox(height: 26),
                    Text('NutriScan', style: AppTextStyles.brand(size: 46, color: AppColors.white))
                        .animate()
                        .fadeIn(delay: 700.ms, duration: 600.ms)
                        .slideY(begin: 0.3, curve: Curves.easeOut),
                    const SizedBox(height: 10),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        "Know What's Inside. Choose With Confidence.",
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: AppColors.powderBlue,
                              letterSpacing: 0.3,
                            ),
                      ),
                    ).animate().fadeIn(delay: 1100.ms, duration: 600.ms),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [Color(0x55548BCB), Color(0x00548BCB)]),
        ),
      ),
    );
  }
}
