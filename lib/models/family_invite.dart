class FamilyInvite {
  const FamilyInvite({
    required this.id,
    required this.familyId,
    required this.targetEmail,
    required this.fromUid,
    required this.fromName,
    required this.fromEmail,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String familyId;
  final String targetEmail;
  final String fromUid;
  final String fromName;
  final String fromEmail;
  final String status;
  final int createdAt;

  Map<String, dynamic> toMap() {
    return {
      'familyId': familyId,
      'targetEmail': targetEmail,
      'fromUid': fromUid,
      'fromName': fromName,
      'fromEmail': fromEmail,
      'status': status,
      'createdAt': createdAt,
    };
  }

  factory FamilyInvite.fromMap(String id, Map<String, dynamic> map) {
    return FamilyInvite(
      id: id,
      familyId: map['familyId']?.toString() ?? '',
      targetEmail: map['targetEmail']?.toString() ?? '',
      fromUid: map['fromUid']?.toString() ?? '',
      fromName: map['fromName']?.toString() ?? '',
      fromEmail: map['fromEmail']?.toString() ?? '',
      status: map['status']?.toString() ?? 'pending',
      createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}
