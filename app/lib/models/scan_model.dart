import 'allergen_model.dart';

/// Result of POST /api/scan/ocr.
class OcrResult {
  const OcrResult({
    required this.rawText,
    required this.ingredientText,
    required this.confidence,
    required this.headerFound,
    required this.likelyIncomplete,
    required this.warnings,
    required this.notice,
  });

  final String rawText;
  final String ingredientText;
  final double confidence;
  final bool headerFound;
  final bool likelyIncomplete;
  final List<QualityIssue> warnings;
  final String notice;

  /// Text shown in the editable review box: the ingredient section plus any
  /// "Contains"/"May contain" statements, which the analysis needs to see.
  String get reviewText => rawText.trim();

  factory OcrResult.fromMap(Map<String, dynamic> m) => OcrResult(
        rawText: (m['raw_text'] as String?) ?? '',
        ingredientText: (m['ingredient_text'] as String?) ?? '',
        confidence: ((m['confidence'] as num?) ?? 0).toDouble(),
        headerFound: (m['ingredients_header_found'] as bool?) ?? false,
        likelyIncomplete: (m['likely_incomplete'] as bool?) ?? false,
        warnings: ((m['warnings'] as List?) ?? const [])
            .map((e) => QualityIssue.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList(),
        notice: (m['notice'] as String?) ??
            'Text recognition can make mistakes. Please review and correct the text before analysis.',
      );
}

class QualityIssue {
  const QualityIssue({required this.code, required this.message, required this.tip, required this.blocking});

  final String code;
  final String message;
  final String tip;
  final bool blocking;

  factory QualityIssue.fromMap(Map<String, dynamic> m) => QualityIssue(
        code: (m['code'] as String?) ?? 'issue',
        message: (m['message'] as String?) ?? '',
        tip: (m['tip'] as String?) ?? '',
        blocking: m['severity'] == 'blocking',
      );
}

/// A saved scan in Supabase `scan_history`.
class ScanRecord {
  const ScanRecord({
    required this.id,
    required this.productName,
    required this.extractedText,
    required this.detectedAllergens,
    required this.status,
    required this.createdAt,
    this.profileName,
    this.profileId,
    this.analysis,
    this.ocrConfidence,
  });

  final String id;
  final String productName;
  final String extractedText;
  final List<String> detectedAllergens;
  final ScanStatus status;
  final DateTime createdAt;
  final String? profileName;
  final String? profileId;
  final AnalysisResult? analysis;
  final double? ocrConfidence;

  factory ScanRecord.fromMap(Map<String, dynamic> m) {
    final analysisMap = m['analysis'];
    return ScanRecord(
      id: m['id'] as String,
      productName: (m['product_name'] as String?)?.trim().isNotEmpty == true
          ? m['product_name'] as String
          : 'Unnamed scan',
      extractedText: (m['extracted_text'] as String?) ?? '',
      detectedAllergens: ((m['detected_allergens'] as List?) ?? const []).map((e) => e.toString()).toList(),
      status: ScanStatus.parse(m['scan_result'] as String?),
      createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      profileName: m['profile_name'] as String?,
      profileId: m['allergy_profile_id'] as String?,
      analysis: analysisMap is Map ? AnalysisResult.fromMap(Map<String, dynamic>.from(analysisMap)) : null,
      ocrConfidence: (m['ocr_confidence'] as num?)?.toDouble(),
    );
  }
}
