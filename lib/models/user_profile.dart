class UserProfile {
  const UserProfile({
    required this.uid,
    required this.email,
    required this.name,
    required this.allergies,
    required this.familyId,
    required this.role,
  });

  final String uid;
  final String email;
  final String name;
  final List<String> allergies;
  final String familyId;
  final String role;

  UserProfile copyWith({
    String? uid,
    String? email,
    String? name,
    List<String>? allergies,
    String? familyId,
    String? role,
  }) {
    return UserProfile(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      name: name ?? this.name,
      allergies: allergies ?? this.allergies,
      familyId: familyId ?? this.familyId,
      role: role ?? this.role,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'email': email,
      'name': name,
      'allergies': allergies,
      'familyId': familyId,
      'role': role,
    };
  }

  factory UserProfile.fromMap(String uid, Map<String, dynamic> map) {
    return UserProfile(
      uid: uid,
      email: map['email']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      allergies: (map['allergies'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      familyId: map['familyId']?.toString() ?? '',
      role: map['role']?.toString() ?? '',
    );
  }
}
