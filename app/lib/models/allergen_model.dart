import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// The overall result of an analysis. Never conveyed by colour alone: every status has
/// an icon and a text label too.
enum ScanStatus {
  red('Potential allergen detected', 'Allergen found', Icons.report_rounded, AppColors.danger,
      AppColors.dangerSoft, AppColors.dangerText),
  yellow('Manual verification required', 'Check needed', Icons.help_rounded, AppColors.warning,
      AppColors.warningSoft, AppColors.warningText),
  green('No selected allergen detected', 'None detected', Icons.verified_rounded, AppColors.success,
      AppColors.successSoft, AppColors.successText);

  const ScanStatus(this.label, this.shortLabel, this.icon, this.color, this.softColor, this.textColor);

  final String label;
  final String shortLabel;
  final IconData icon;
  final Color color;
  final Color softColor;
  final Color textColor;

  static ScanStatus parse(String? value) =>
      ScanStatus.values.firstWhere((s) => s.name == value, orElse: () => ScanStatus.yellow);
}

/// One finding from the backend allergen engine.
class AllergenMatch {
  const AllergenMatch({
    required this.allergenKey,
    required this.allergenName,
    required this.matchedIngredient,
    required this.matchedTerm,
    required this.matchType,
    required this.certainty,
    required this.reason,
    required this.excerpt,
    this.parentIngredient,
  });

  final String allergenKey;
  final String allergenName;
  final String matchedIngredient;
  final String matchedTerm;
  final String matchType;
  final String certainty;
  final String reason;
  final String excerpt;
  final String? parentIngredient;

  String get matchTypeLabel => switch (matchType) {
        'exact' => 'Exact ingredient',
        'declaration' => 'Allergen statement',
        'phrase' => 'Ingredient name',
        'synonym' => 'Alternative name',
        'context' => 'Inside another ingredient',
        'ambiguous' => 'Unclear source',
        'fuzzy' => 'Possible misreading',
        _ => matchType,
      };

  factory AllergenMatch.fromMap(Map<String, dynamic> m) => AllergenMatch(
        allergenKey: m['allergen_key'] as String,
        allergenName: m['allergen_name'] as String,
        matchedIngredient: m['matched_ingredient'] as String,
        matchedTerm: m['matched_term'] as String,
        matchType: m['match_type'] as String,
        certainty: m['certainty'] as String,
        reason: m['reason'] as String,
        excerpt: (m['excerpt'] as String?) ?? '',
        parentIngredient: m['parent_ingredient'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'allergen_key': allergenKey,
        'allergen_name': allergenName,
        'matched_ingredient': matchedIngredient,
        'matched_term': matchedTerm,
        'match_type': matchType,
        'certainty': certainty,
        'reason': reason,
        'excerpt': excerpt,
        'parent_ingredient': parentIngredient,
      };
}

class PrecautionaryStatement {
  const PrecautionaryStatement({
    required this.text,
    required this.selectedAllergens,
    required this.otherAllergens,
    required this.unclear,
  });

  final String text;
  final List<String> selectedAllergens;
  final List<String> otherAllergens;
  final bool unclear;

  bool get isRelevant => selectedAllergens.isNotEmpty || unclear;

  factory PrecautionaryStatement.fromMap(Map<String, dynamic> m) => PrecautionaryStatement(
        text: m['text'] as String,
        selectedAllergens: _strings(m['selected_allergens']),
        otherAllergens: _strings(m['other_allergens']),
        unclear: (m['unclear'] as bool?) ?? false,
      );

  Map<String, dynamic> toMap() => {
        'text': text,
        'selected_allergens': selectedAllergens,
        'other_allergens': otherAllergens,
        'unclear': unclear,
      };
}

/// Full analysis returned by POST /api/scan/analyze (also stored in scan history).
class AnalysisResult {
  const AnalysisResult({
    required this.status,
    required this.statusLabel,
    required this.summary,
    required this.disclaimer,
    required this.detectedAllergens,
    required this.detected,
    required this.uncertain,
    required this.precautionaryStatements,
    required this.ingredients,
    required this.ingredientText,
    required this.completenessIssues,
    required this.warnings,
    required this.headerFound,
  });

  final ScanStatus status;
  final String statusLabel;
  final String summary;
  final String disclaimer;
  final List<String> detectedAllergens;
  final List<AllergenMatch> detected;
  final List<AllergenMatch> uncertain;
  final List<PrecautionaryStatement> precautionaryStatements;
  final List<String> ingredients;
  final String ingredientText;
  final List<String> completenessIssues;
  final List<String> warnings;
  final bool headerFound;

  int get detectedCount => detectedAllergens.length;

  factory AnalysisResult.fromMap(Map<String, dynamic> m) => AnalysisResult(
        status: ScanStatus.parse(m['status'] as String?),
        statusLabel: (m['status_label'] as String?) ?? ScanStatus.parse(m['status'] as String?).label,
        summary: (m['summary'] as String?) ?? '',
        disclaimer: (m['disclaimer'] as String?) ?? '',
        detectedAllergens: _strings(m['detected_allergens']),
        detected: _maps(m['detected']).map(AllergenMatch.fromMap).toList(),
        uncertain: _maps(m['uncertain']).map(AllergenMatch.fromMap).toList(),
        precautionaryStatements:
            _maps(m['precautionary_statements']).map(PrecautionaryStatement.fromMap).toList(),
        ingredients: _strings(m['ingredients']),
        ingredientText: (m['ingredient_text'] as String?) ?? '',
        completenessIssues: _strings(m['completeness_issues']),
        warnings: _strings(m['warnings']),
        headerFound: (m['header_found'] as bool?) ?? false,
      );

  /// Compact form saved in scan_history.analysis (jsonb).
  Map<String, dynamic> toMap() => {
        'status': status.name,
        'status_label': statusLabel,
        'summary': summary,
        'disclaimer': disclaimer,
        'detected_allergens': detectedAllergens,
        'detected': detected.map((e) => e.toMap()).toList(),
        'uncertain': uncertain.map((e) => e.toMap()).toList(),
        'precautionary_statements': precautionaryStatements.map((e) => e.toMap()).toList(),
        'ingredients': ingredients,
        'ingredient_text': ingredientText,
        'completeness_issues': completenessIssues,
        'warnings': warnings,
        'header_found': headerFound,
      };
}

List<String> _strings(Object? v) => ((v as List?) ?? const []).map((e) => e.toString()).toList();

List<Map<String, dynamic>> _maps(Object? v) =>
    ((v as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
