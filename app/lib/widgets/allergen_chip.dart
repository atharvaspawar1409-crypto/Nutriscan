import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'pressable.dart';

/// Selectable allergen chip. Selected = filled navy with a tick; unselected = subtle outline.
class AllergenChip extends StatelessWidget {
  const AllergenChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.onRemove,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  /// Shows a small remove (x) button, used for custom allergens.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.white : AppColors.deepNavy;
    return Semantics(
      label: label,
      selected: selected,
      button: true,
      hint: selected ? 'Double tap to remove' : 'Double tap to select',
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        scale: 0.94,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          constraints: const BoxConstraints(minHeight: 44),
          padding: EdgeInsets.only(left: 14, right: onRemove != null ? 6 : 14, top: 8, bottom: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.deepNavy : AppColors.white,
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: selected ? AppColors.deepNavy : AppColors.powderBlue, width: 1.3),
            boxShadow: selected
                ? const [BoxShadow(color: AppColors.shadow, blurRadius: 10, offset: Offset(0, 4))]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  selected ? Icons.check_circle_rounded : (icon ?? Icons.add_circle_outline_rounded),
                  key: ValueKey(selected),
                  size: 18,
                  color: selected ? AppColors.powderBlue : AppColors.primaryBlue,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(color: fg, fontSize: 14),
                ),
              ),
              if (onRemove != null)
                IconButton(
                  tooltip: 'Remove $label',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.close_rounded, size: 18, color: fg.withValues(alpha: 0.8)),
                  onPressed: onRemove,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
