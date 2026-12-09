import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/allergen_model.dart';
import '../models/allergy_profile_model.dart';
import '../models/scan_model.dart';
import '../utils/constants.dart';
import 'app_exception.dart';

class HistoryFilter {
  const HistoryFilter({this.query = '', this.status, this.from, this.to});

  final String query;
  final ScanStatus? status;
  final DateTime? from;
  final DateTime? to;

  bool get isEmpty => query.trim().isEmpty && status == null && from == null && to == null;
}

/// Saved scans. Only the extracted TEXT and the analysis are stored, never the photo.
class HistoryService {
  HistoryService(this._client);

  final SupabaseClient _client;

  static const _table = 'scan_history';
  static const _columns = 'id, product_name, extracted_text, detected_allergens, scan_result, '
      'analysis, ocr_confidence, profile_name, allergy_profile_id, created_at';

  Future<ScanRecord> saveScan({
    required String productName,
    required String extractedText,
    required AnalysisResult analysis,
    required AllergyProfile profile,
    double? ocrConfidence,
  }) async {
    try {
      final row = await _client
          .from(_table)
          .insert({
            'product_name': productName.trim().isEmpty ? null : productName.trim(),
            'extracted_text': extractedText,
            'detected_allergens': analysis.detectedAllergens,
            'scan_result': analysis.status.name,
            'analysis': analysis.toMap(),
            'ocr_confidence': ocrConfidence,
            'allergy_profile_id': profile.id,
            'profile_name': profile.profileName,
          })
          .select(_columns)
          .single()
          .timeout(AppDurations.networkTimeout);
      return ScanRecord.fromMap(row);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not save this scan. Please try again.');
    }
  }

  Future<List<ScanRecord>> fetchScans({HistoryFilter filter = const HistoryFilter(), int limit = 100}) async {
    try {
      var query = _client.from(_table).select(_columns);
      final q = filter.query.trim();
      if (q.isNotEmpty) {
        // Escape characters that have meaning in PostgREST filters.
        final safe = q.replaceAll(RegExp(r'[,()%*\\]'), ' ');
        query = query.or('product_name.ilike.%$safe%,extracted_text.ilike.%$safe%');
      }
      if (filter.status != null) query = query.eq('scan_result', filter.status!.name);
      if (filter.from != null) query = query.gte('created_at', filter.from!.toUtc().toIso8601String());
      if (filter.to != null) query = query.lt('created_at', filter.to!.toUtc().toIso8601String());
      final rows = await query.order('created_at', ascending: false).limit(limit).timeout(AppDurations.networkTimeout);
      return rows.map(ScanRecord.fromMap).toList();
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not load your scan history.');
    }
  }

  Future<int> countScans() async {
    try {
      final res = await _client.from(_table).select('id').count(CountOption.exact).timeout(AppDurations.networkTimeout);
      return res.count;
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not load your scan count.');
    }
  }

  Future<ScanRecord?> latestScan() async {
    final scans = await fetchScans(limit: 1);
    return scans.isEmpty ? null : scans.first;
  }

  Future<void> deleteScan(String id) async {
    try {
      await _client.from(_table).delete().eq('id', id).timeout(AppDurations.networkTimeout);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not delete this scan. Please try again.');
    }
  }

  /// Deletes every scan of the signed-in user (RLS limits it to their own rows).
  Future<void> clearHistory(String userId) async {
    try {
      await _client.from(_table).delete().eq('user_id', userId).timeout(AppDurations.networkTimeout);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not clear your history. Please try again.');
    }
  }
}
