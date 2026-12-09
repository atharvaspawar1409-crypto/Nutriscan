import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../theme/app_colors.dart';
import 'mascot_widget.dart';

/// Small branded loader for lists and sections.
class LoadingWidget extends StatelessWidget {
  const LoadingWidget({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        liveRegion: true,
        label: message ?? 'Loading',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox.square(
              dimension: 34,
              child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.primaryBlue),
            ),
            if (message != null) ...[
              const SizedBox(height: 14),
              Text(message!, style: Theme.of(context).textTheme.bodyMedium, textAlign: TextAlign.center),
            ],
          ],
        ),
      ),
    );
  }
}

/// Full-screen "scanning" animation: the mascot with a moving scan line and step text.
class ScanProcessingView extends StatelessWidget {
  const ScanProcessingView({super.key, required this.title, required this.steps, required this.activeStep});

  final String title;
  final List<String> steps;
  final int activeStep;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      liveRegion: true,
      label: '$title. ${steps[activeStep.clamp(0, steps.length - 1)]}',
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 190,
                height: 190,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(colors: [AppColors.iceBlue, AppColors.lightBackground]),
                      ),
                    ),
                    const MascotWidget(size: 130, mood: MascotMood.thinking),
                    if (!reduceMotion)
                      Positioned(
                        left: 20,
                        right: 20,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            gradient: const LinearGradient(colors: [
                              Color(0x00548BCB),
                              AppColors.primaryBlue,
                              Color(0x00548BCB),
                            ]),
                          ),
                        )
                            .animate(onPlay: (c) => c.repeat(reverse: true))
                            .moveY(begin: -70, end: 70, duration: 1400.ms, curve: Curves.easeInOut),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              Text(title, style: text.headlineSmall, textAlign: TextAlign.center),
              const SizedBox(height: 18),
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        i < activeStep
                            ? Icons.check_circle_rounded
                            : i == activeStep
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_unchecked_rounded,
                        size: 18,
                        color: i <= activeStep ? AppColors.primaryBlue : AppColors.powderBlue,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        steps[i],
                        style: text.bodyMedium?.copyWith(
                          color: i <= activeStep ? AppColors.deepNavy : AppColors.textBlue,
                          fontWeight: i == activeStep ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
