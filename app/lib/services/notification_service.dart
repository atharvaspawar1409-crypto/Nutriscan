import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/user_model.dart';
import '../utils/constants.dart';
import 'app_exception.dart';

/// In-app notifications. Rows are only created by database triggers when something real
/// happens (account created, profile changed, scan saved), never as demo content.
class NotificationService {
  NotificationService(this._client);

  final SupabaseClient _client;

  static const _table = 'notifications';

  Future<List<AppNotification>> fetch({int limit = 50}) async {
    try {
      final rows = await _client
          .from(_table)
          .select('id, type, title, body, read_at, created_at')
          .order('created_at', ascending: false)
          .limit(limit)
          .timeout(AppDurations.networkTimeout);
      return rows.map(AppNotification.fromMap).toList();
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not load notifications.');
    }
  }

  Future<int> unreadCount() async {
    try {
      final res = await _client
          .from(_table)
          .select('id')
          .isFilter('read_at', null)
          .count(CountOption.exact)
          .timeout(AppDurations.networkTimeout);
      return res.count;
    } catch (_) {
      return 0; // the badge is non-essential
    }
  }

  Future<void> markAllRead() async {
    try {
      await _client
          .from(_table)
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .isFilter('read_at', null)
          .timeout(AppDurations.networkTimeout);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not update notifications.');
    }
  }

  Future<void> delete(String id) async {
    try {
      await _client.from(_table).delete().eq('id', id).timeout(AppDurations.networkTimeout);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not delete the notification.');
    }
  }
}
