import 'package:flutter_test/flutter_test.dart';
import 'package:nutriscan/models/allergen_model.dart';

void main() {
  // Shape of a real /api/scan/analyze response from the backend.
  final apiResponse = <String, dynamic>{
    'status': 'red',
    'status_label': 'Potential allergen detected',
    'summary': 'Peanuts found in the ingredients.',
    'disclaimer': 'Always read the label yourself.',
    'detected_allergens': ['Peanuts'],
    'detected': [
      {
        'allergen_key': 'peanuts',
        'allergen_name': 'Peanuts',
        'matched_ingredient': 'roasted groundnuts',
        'matched_term': 'groundnut',
        'match_type': 'synonym',
        'certainty': 'high',
        'reason': '"groundnut" is another name for peanut.',
        'excerpt': 'sugar, roasted groundnuts, salt',
        'parent_ingredient': null,
      }
    ],
    'uncertain': [],
    'precautionary_statements': [
      {'text': 'may contain milk', 'selected_allergens': [], 'other_allergens': ['Milk'], 'unclear': false}
    ],
    'ingredients': ['sugar', 'roasted groundnuts', 'salt'],
    'ingredient_text': 'sugar, roasted groundnuts, salt',
    'completeness_issues': [],
    'warnings': [],
    'header_found': true,
  };

  test('parses an analysis response', () {
    final r = AnalysisResult.fromMap(apiResponse);
    expect(r.status, ScanStatus.red);
    expect(r.detectedCount, 1);
    expect(r.detected.single.matchTypeLabel, 'Alternative name');
    expect(r.precautionaryStatements.single.isRelevant, isFalse);
    expect(r.ingredients, hasLength(3));
  });

  test('round-trips through toMap for scan history', () {
    final r = AnalysisResult.fromMap(apiResponse);
    final again = AnalysisResult.fromMap(r.toMap());
    expect(again.toMap(), r.toMap());
  });

  test('unknown or missing status falls back to manual check, never green', () {
    expect(ScanStatus.parse(null), ScanStatus.yellow);
    expect(ScanStatus.parse('bogus'), ScanStatus.yellow);
    final r = AnalysisResult.fromMap({});
    expect(r.status, ScanStatus.yellow);
    expect(r.detected, isEmpty);
  });

  test('no status label claims the food is safe', () {
    for (final s in ScanStatus.values) {
      expect(s.label.toLowerCase(), isNot(contains('safe')));
    }
  });
}
