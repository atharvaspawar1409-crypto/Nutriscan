import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/allergy_profile_model.dart';
import '../utils/constants.dart';
import 'app_exception.dart';

/// CRUD for allergy profiles. Row Level Security in the database guarantees each user
/// can only ever read or change their own profiles, even if the app had a bug.
class AllergyService {
  AllergyService(this._client);

  final SupabaseClient _client;

  static const _table = 'allergy_profiles';
  static const _columns = 'id, profile_name, allergens, notes, is_active, created_at, updated_at';

  Future<List<AllergyProfile>> fetchProfiles() async {
    try {
      final rows = await _client
          .from(_table)
          .select(_columns)
          .order('created_at', ascending: true)
          .timeout(AppDurations.networkTimeout);
      return rows.map(AllergyProfile.fromMap).toList();
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not load your allergy profiles.');
    }
  }

  Future<AllergyProfile> createProfile({
    required String name,
    required List<String> allergens,
    String? notes,
    bool makeActive = false,
  }) async {
    try {
      final row = await _client
          .from(_table)
          .insert({
            'profile_name': name.trim(),
            'allergens': allergens,
            'notes': _clean(notes),
          })
          .select(_columns)
          .single()
          .timeout(AppDurations.networkTimeout);
      final profile = AllergyProfile.fromMap(row);
      if (makeActive) {
        await setActive(profile.id);
        return profile.copyWith(isActive: true);
      }
      return profile;
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not save the profile. Please try again.');
    }
  }

  Future<AllergyProfile> updateProfile(AllergyProfile profile) async {
    try {
      final row = await _client
          .from(_table)
          .update({
            'profile_name': profile.profileName.trim(),
            'allergens': profile.allergens,
            'notes': _clean(profile.notes),
          })
          .eq('id', profile.id)
          .select(_columns)
          .single()
          .timeout(AppDurations.networkTimeout);
      return AllergyProfile.fromMap(row);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not update the profile. Please try again.');
    }
  }

  Future<void> deleteProfile(String id) async {
    try {
      await _client.from(_table).delete().eq('id', id).timeout(AppDurations.networkTimeout);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not delete the profile. Please try again.');
    }
  }

  /// Marks one profile as the one used for scanning (done atomically in the database).
  Future<void> setActive(String id) async {
    try {
      await _client.rpc('set_active_allergy_profile', params: {'profile_id': id})
          .timeout(AppDurations.networkTimeout);
    } catch (e) {
      throw AppException.from(e, fallback: 'Could not select this profile. Please try again.');
    }
  }

  static String? _clean(String? s) {
    final v = s?.trim();
    return (v == null || v.isEmpty) ? null : v;
  }
}
