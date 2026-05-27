class FamilyMember {
  const FamilyMember({
    required this.id,
    required this.name,
    required this.allergies,
    required this.role,
    this.email = '',
  });

  final String id;
  final String name;
  final List<String> allergies;
  final String role;
  final String email;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'allergies': allergies,
      'role': role,
      'email': email,
    };
  }

  factory FamilyMember.fromMap(Map<String, dynamic> map) {
    return FamilyMember(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? '',
      allergies: (map['allergies'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      role: map['role']?.toString() ?? '',
      email: map['email']?.toString() ?? '',
    );
  }
}
