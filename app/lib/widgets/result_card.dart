import 'package:material_ui/material_ui.dart';

import '../models/allergen_model.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Small status pill: icon + text label (never colour alone).
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status, this.compact = false});

  final ScanStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Result: ${status.label}',
      excludeSemantics: true,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: compact ? 4 : 6),
        decoration: BoxDecoration(color: status.softColor, borderRadius: BorderRadius.circular(30)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(status.icon, size: compact ? 14 : 16, color: status.color),
            const SizedBox(width: 6),
            Text(
              compact ? status.shortLabel : status.label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: status.textColor,
                    fontWeight: FontWeight.w600,
                    fontSize: compact ? 12 : 13,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The large result header at the top of the results screen.
class StatusHeroCard extends StatelessWidget {
  const StatusHeroCard({super.key, required this.result, required this.profileName, this.productName});

  final AnalysisResult result;
  final String profileName;
  final String? productName;

  @override
  Widget build(BuildContext context) {
    final status = result.status;
    final text = Theme.of(context).textTheme;
    return Semantics(
      container: true,
      label: '${status.label}. ${result.summary}',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.radius + 4),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [status.softColor, AppColors.white],
          ),
          border: Border.all(color: status.color.withValues(alpha: 0.35), width: 1.4),
          boxShadow: [BoxShadow(color: status.color.withValues(alpha: 0.12), blurRadius: 24, offset: const Offset(0, 10))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(color: status.color, shape: BoxShape.circle),
                  child: Icon(status.icon, color: AppColors.white, size: 32),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(status.label, style: text.titleLarge?.copyWith(color: status.textColor)),
                      if (productName != null && productName!.isNotEmpty)
                        Text(productName!, style: text.bodyMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(result.summary, style: text.bodyLarge),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Pill(icon: Icons.person_rounded, label: profileName),
                _Pill(
                  icon: Icons.warning_amber_rounded,
                  label: '${result.detectedCount} allergen${result.detectedCount == 1 ? '' : 's'} detected',
                ),
                if (result.uncertain.isNotEmpty)
                  _Pill(icon: Icons.help_outline_rounded, label: '${result.uncertain.length} to check'),
                if (result.precautionaryStatements.isNotEmpty)
                  _Pill(icon: Icons.campaign_outlined, label: '${result.precautionaryStatements.length} precaution'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.divider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.textBlue),
          const SizedBox(width: 6),
          Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: AppColors.deepNavy)),
        ],
      ),
    );
  }
}

/// One allergen finding with its explanation and where it was found.
class MatchCard extends StatelessWidget {
  const MatchCard({super.key, required this.match, required this.confirmed});

  final AllergenMatch match;
  final bool confirmed;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final status = confirmed ? ScanStatus.red : ScanStatus.yellow;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(AppTheme.radius),
        border: Border(left: BorderSide(color: status.color, width: 5)),
        boxShadow: const [BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(status.icon, color: status.color, size: 22),
              const SizedBox(width: 8),
              Expanded(child: Text(match.allergenName, style: text.titleMedium)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: AppColors.iceBlue, borderRadius: BorderRadius.circular(12)),
                child: Text(match.matchTypeLabel, style: text.labelMedium?.copyWith(fontSize: 11.5)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _row(context, 'Ingredient', match.matchedIngredient),
          if (match.parentIngredient != null) _row(context, 'Part of', match.parentIngredient!),
          if (match.matchedTerm != match.matchedIngredient) _row(context, 'Matched word', match.matchedTerm),
          const SizedBox(height: 8),
          Text(match.reason, style: text.bodyMedium?.copyWith(color: AppColors.deepNavy)),
          if (match.excerpt.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.lightBackground, borderRadius: BorderRadius.circular(10)),
              child: Text('“${match.excerpt}”',
                  style: text.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 104, child: Text(label, style: text.bodySmall)),
          Expanded(child: Text(value, style: text.bodyMedium?.copyWith(color: AppColors.deepNavy, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }
}
