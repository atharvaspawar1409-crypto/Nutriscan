/// An allergy profile ("My Profile", "Mum", ...) stored in Supabase `allergy_profiles`.
class AllergyProfile {
  const AllergyProfile({
    required this.id,
    required this.profileName,
    required this.allergens,
    this.notes,
    this.isActive = false,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String profileName;

  /// Allergen names exactly as the user chose or typed them, e.g. ["Milk", "Peanuts", "Kiwi"].
  final List<String> allergens;
  final String? notes;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory AllergyProfile.fromMap(Map<String, dynamic> map) => AllergyProfile(
        id: map['id'] as String,
        profileName: map['profile_name'] as String,
        allergens: ((map['allergens'] as List?) ?? const []).map((e) => e.toString()).toList(),
        notes: map['notes'] as String?,
        isActive: (map['is_active'] as bool?) ?? false,
        createdAt: _date(map['created_at']),
        updatedAt: _date(map['updated_at']),
      );

  AllergyProfile copyWith({
    String? profileName,
    List<String>? allergens,
    String? notes,
    bool? isActive,
  }) =>
      AllergyProfile(
        id: id,
        profileName: profileName ?? this.profileName,
        allergens: allergens ?? this.allergens,
        notes: notes ?? this.notes,
        isActive: isActive ?? this.isActive,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  static DateTime? _date(Object? value) =>
      value == null ? null : DateTime.tryParse(value.toString())?.toLocal();
}
