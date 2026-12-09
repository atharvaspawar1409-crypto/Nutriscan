import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'pressable.dart';

enum ButtonVariant { primary, secondary, ghost, danger }

/// Brand button with a loading state. While [loading] is true the button is disabled,
/// so a request can't be sent twice.
class CustomButton extends StatelessWidget {
  const CustomButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.variant = ButtonVariant.primary,
    this.expand = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final ButtonVariant variant;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final (Gradient? gradient, Color bg, Color fg, BorderSide? border) = switch (variant) {
      ButtonVariant.primary => (
          const LinearGradient(colors: [AppColors.deepNavy, AppColors.navySoft]),
          AppColors.deepNavy,
          AppColors.white,
          null
        ),
      ButtonVariant.secondary => (null, AppColors.white, AppColors.deepNavy,
          const BorderSide(color: AppColors.powderBlue, width: 1.4)),
      ButtonVariant.ghost => (null, Colors.transparent, AppColors.primaryBlue, null),
      ButtonVariant.danger => (null, AppColors.dangerSoft, AppColors.dangerText,
          const BorderSide(color: Color(0xFFF3C2C2))),
    };

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
          )
        else if (icon != null)
          Icon(icon, size: 20, color: fg),
        if (loading || icon != null) const SizedBox(width: 10),
        Flexible(
          child: Text(
            loading ? 'Please wait…' : label,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg),
          ),
        ),
      ],
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: loading ? '$label, loading' : label,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled || loading ? 1 : 0.5,
        child: Pressable(
          onTap: enabled ? onPressed : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            constraints: const BoxConstraints(minHeight: 54, minWidth: 54),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              gradient: gradient,
              color: gradient == null ? bg : null,
              borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
              border: border == null ? null : Border.fromBorderSide(border),
              boxShadow: variant == ButtonVariant.primary && enabled
                  ? const [BoxShadow(color: AppColors.shadow, blurRadius: 16, offset: Offset(0, 8))]
                  : null,
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}
