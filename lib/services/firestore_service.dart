import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/family_invite.dart';
import '../models/family_member.dart';
import '../models/product.dart';
import '../models/recipe.dart';
import '../models/shopping_item.dart';
import '../models/user_profile.dart';

class FirestoreService {
  FirestoreService({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _users =>
      _firestore.collection('users');
  CollectionReference<Map<String, dynamic>> get _families =>
      _firestore.collection('families');
  CollectionReference<Map<String, dynamic>> get _invites =>
      _firestore.collection('invites');
  static const String _legacyDemoFamilyId = 'family_demo_other';
  static const String _demoMarinaEmail = 'test_marina@mail.ru';

  Future<UserProfile> ensureUserProfile({
    required String uid,
    required String email,
    required String name,
    List<String>? allergies,
    bool forceName = false,
  }) async {
    final userRef = _users.doc(uid);
    await _firestore.runTransaction((tx) async {
      final userSnapshot = await tx.get(userRef);
      final userData = Map<String, dynamic>.from(userSnapshot.data() ?? {});
      var familyId = userData['familyId']?.toString() ?? '';
      final existingAllergies = _toStringList(userData['allergies']);
      final normalizedAllergies = allergies == null
          ? existingAllergies
          : allergies.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      final existingName = userData['name']?.toString().trim() ?? '';
      final resolvedName = forceName || existingName.isEmpty
          ? name
          : existingName;
      if (familyId.isEmpty) {
        familyId = 'family_$uid';
      }

      final familyRef = _families.doc(familyId);
      final familySnapshot = await tx.get(familyRef);
      final familyData = Map<String, dynamic>.from(familySnapshot.data() ?? {});
      if (!familySnapshot.exists) {
        familyData['members'] = <Map<String, dynamic>>[];
        familyData['fridge'] = <Map<String, dynamic>>[];
        familyData['shopping'] = <Map<String, dynamic>>[];
        familyData['history'] = <Map<String, dynamic>>[];
        familyData['recipes'] = <Map<String, dynamic>>[];
      }
      final payload = <String, dynamic>{
        'email': email.trim().toLowerCase(),
        'name': resolvedName,
        'allergies': normalizedAllergies,
        'familyId': familyId,
      };
      final existingRole = userData['role']?.toString() ?? '';
      if (existingRole.isNotEmpty) {
        payload['role'] = existingRole;
      }
      tx.set(
        userRef,
        payload,
        SetOptions(merge: true),
      );
      tx.set(familyRef, familyData, SetOptions(merge: true));
    });

    final updated = await _users.doc(uid).get();
    return UserProfile.fromMap(uid, Map<String, dynamic>.from(updated.data() ?? {}));
  }

  Future<String> ensureFamilyForUser(String userId) async {
    final profile = await ensureUserProfile(
      uid: userId,
      email: '$userId@local',
      name: 'Пользователь',
    );
    return profile.familyId;
  }

  Stream<UserProfile?> streamUserProfile(String uid) {
    return _users.doc(uid).snapshots().map((doc) {
      final data = doc.data();
      if (data == null) {
        return null;
      }
      return UserProfile.fromMap(uid, data);
    });
  }

  Future<UserProfile?> getUserProfile(String uid) async {
    final doc = await _users.doc(uid).get();
    final data = doc.data();
    if (data == null) {
      return null;
    }
    return UserProfile.fromMap(uid, data);
  }

  Future<bool> userExistsByEmail(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty) {
      return false;
    }
    final snap = await _users
        .where('email', isEqualTo: normalizedEmail)
        .limit(1)
        .get();
    return snap.docs.isNotEmpty;
  }

  Future<void> updateUserProfile({
    required String uid,
    required String name,
    required List<String> allergies,
    String? email,
  }) async {
    final userDoc = await _users.doc(uid).get();
    final data = Map<String, dynamic>.from(userDoc.data() ?? {});
    final familyId = data['familyId']?.toString();
    if (familyId == null || familyId.isEmpty) {
      throw Exception('Семья не найдена');
    }
    final payload = <String, dynamic>{
      'name': name,
      'allergies': allergies,
    };
    final normalizedEmail = email?.trim().toLowerCase();
    if (normalizedEmail != null && normalizedEmail.isNotEmpty) {
      payload['email'] = normalizedEmail;
    }
    await _users.doc(uid).set(payload, SetOptions(merge: true));
    await _mutateFamilyList(
      familyId: familyId,
      field: 'members',
      transform: (list) {
        final updated = list.map((row) {
          if (row['id']?.toString() != uid) {
            return row;
          }
          return {
            ...row,
            'name': name,
            'allergies': allergies,
          };
        }).toList();
        return updated;
      },
    );
  }

  Future<void> sendFamilyInvite({
    required String familyId,
    required String targetEmail,
    required String fromUid,
    required String fromName,
    required String fromEmail,
  }) async {
    final normalizedEmail = targetEmail.trim().toLowerCase();
    if (normalizedEmail.isEmpty) {
      throw Exception('Укажите email');
    }
    final existing = await _invites
        .where('targetEmail', isEqualTo: normalizedEmail)
        .where('familyId', isEqualTo: familyId)
        .where('status', isEqualTo: 'pending')
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty) {
      return;
    }
    await _invites.add(
      FamilyInvite(
        id: '',
        familyId: familyId,
        targetEmail: normalizedEmail,
        fromUid: fromUid,
        fromName: fromName.trim(),
        fromEmail: fromEmail.trim().toLowerCase(),
        status: 'pending',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ).toMap(),
    );
  }

  Future<void> _rejectPendingInvitesToLegacyDemoFamily(String targetEmail) async {
    final normalized = targetEmail.trim().toLowerCase();
    if (normalized.isEmpty) {
      return;
    }
    final snap = await _invites
        .where('targetEmail', isEqualTo: normalized)
        .where('familyId', isEqualTo: _legacyDemoFamilyId)
        .where('status', isEqualTo: 'pending')
        .get();
    for (final doc in snap.docs) {
      await doc.reference.set({'status': 'rejected'}, SetOptions(merge: true));
    }
  }

  bool _isDemoMarinaMemberMap(Map<String, dynamic> member) {
    final email = member['email']?.toString().toLowerCase() ?? '';
    final name = member['name']?.toString().trim().toLowerCase() ?? '';
    return email == _demoMarinaEmail || name == 'марина';
  }

  Future<bool> _isMarinaInFamily(String familyId) async {
    if (familyId.trim().isEmpty) {
      return false;
    }
    final doc = await _families.doc(familyId).get();
    final raw = doc.data()?['members'] as List<dynamic>? ?? [];
    for (final entry in raw) {
      if (entry is! Map) {
        continue;
      }
      if (_isDemoMarinaMemberMap(Map<String, dynamic>.from(entry))) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _demoMarinaJoined({
    required String adminFamilyId,
    required String targetEmail,
  }) async {
    return await _isMarinaInFamily(adminFamilyId) ||
        await _hasAcceptedDemoMarinaInvite(
          targetEmail: targetEmail,
          adminFamilyId: adminFamilyId,
        );
  }

  Future<void> _upsertAdminInFamily({
    required String familyId,
    required FamilyMember adminMember,
  }) async {
    await _mutateFamilyList(
      familyId: familyId,
      field: 'members',
      transform: (list) => _upsertMember(list, adminMember.toMap()),
    );
  }

  Future<bool> _hasPendingDemoMarinaInvite({
    required String targetEmail,
    required String adminFamilyId,
  }) async {
    final normalized = targetEmail.trim().toLowerCase();
    if (normalized.isEmpty || adminFamilyId.trim().isEmpty) {
      return false;
    }
    final snap = await _invites
        .where('targetEmail', isEqualTo: normalized)
        .where('familyId', isEqualTo: adminFamilyId)
        .where('status', isEqualTo: 'pending')
        .limit(5)
        .get();
    for (final doc in snap.docs) {
      final fromEmail = doc.data()['fromEmail']?.toString().toLowerCase() ?? '';
      if (fromEmail == _demoMarinaEmail) {
        return true;
      }
    }
    return false;
  }

  Future<bool> _hasAcceptedDemoMarinaInvite({
    required String targetEmail,
    required String adminFamilyId,
  }) async {
    final normalized = targetEmail.trim().toLowerCase();
    if (normalized.isEmpty || adminFamilyId.trim().isEmpty) {
      return false;
    }
    final snap = await _invites
        .where('targetEmail', isEqualTo: normalized)
        .where('familyId', isEqualTo: adminFamilyId)
        .where('status', isEqualTo: 'accepted')
        .limit(5)
        .get();
    for (final doc in snap.docs) {
      final fromEmail = doc.data()['fromEmail']?.toString().toLowerCase() ?? '';
      if (fromEmail == _demoMarinaEmail) {
        return true;
      }
    }
    return false;
  }

  Future<void> _deleteDuplicatePendingDemoMarinaInvites({
    required String targetEmail,
    required String adminFamilyId,
  }) async {
    final normalized = targetEmail.trim().toLowerCase();
    if (normalized.isEmpty || adminFamilyId.trim().isEmpty) {
      return;
    }
    final snap = await _invites
        .where('targetEmail', isEqualTo: normalized)
        .where('familyId', isEqualTo: adminFamilyId)
        .where('status', isEqualTo: 'pending')
        .get();
    var keptOne = false;
    for (final doc in snap.docs) {
      final fromEmail = doc.data()['fromEmail']?.toString().toLowerCase() ?? '';
      if (fromEmail != _demoMarinaEmail) {
        continue;
      }
      if (keptOne) {
        await doc.reference.delete();
      } else {
        keptOne = true;
      }
    }
  }

  Future<void> clearSessionDataByEmail(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty) {
      return;
    }
    final snap = await _users
        .where('email', isEqualTo: normalizedEmail)
        .get();
    if (snap.docs.isNotEmpty) {
      for (final doc in snap.docs) {
        await clearUserSessionData(uid: doc.id, email: normalizedEmail);
      }
      return;
    }
    await clearUserSessionData(
      uid: _mockUidFromEmail(normalizedEmail),
      email: normalizedEmail,
    );
  }

  String _mockUidFromEmail(String email) {
    final normalized = email.trim().toLowerCase();
    return 'web_${normalized.hashCode.abs()}';
  }

  Future<void> clearUserSessionData({
    required String uid,
    required String email,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (uid.trim().isEmpty) {
      return;
    }

    final inviteQueries = await Future.wait([
      _invites.where('targetEmail', isEqualTo: normalizedEmail).get(),
      _invites.where('fromUid', isEqualTo: uid).get(),
    ]);
    final inviteDocs = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{
      for (final snap in inviteQueries)
        for (final doc in snap.docs) doc.id: doc,
    };
    for (final doc in inviteDocs.values) {
      await doc.reference.delete();
    }

    final userDoc = await _users.doc(uid).get();
    final userData = userDoc.data();
    final familyIds = <String>{
      'family_$uid',
      if (userData != null) userData['familyId']?.toString() ?? '',
    }..removeWhere((id) => id.trim().isEmpty);

    await _users.doc(uid).delete();
    for (final familyId in familyIds) {
      await _families.doc(familyId).delete();
    }
  }

  Future<void> ensureDemoInviteForUser({
    required String targetEmail,
    required bool isDemoUser,
    required String adminFamilyId,
    required String adminUid,
    required String adminName,
    required String adminEmail,
    required List<String> adminAllergies,
  }) async {
    if (!isDemoUser) {
      return;
    }
    final normalizedEmail = targetEmail.trim().toLowerCase();
    if (normalizedEmail.isEmpty ||
        adminFamilyId.trim().isEmpty ||
        adminUid.trim().isEmpty) {
      return;
    }

    await _rejectPendingInvitesToLegacyDemoFamily(normalizedEmail);

    final adminMember = FamilyMember(
      id: adminUid,
      name: adminName,
      allergies: adminAllergies,
      role: 'parent',
      email: adminEmail.trim().toLowerCase(),
    );

    if (await _demoMarinaJoined(
      adminFamilyId: adminFamilyId,
      targetEmail: normalizedEmail,
    )) {
      await _upsertAdminInFamily(
        familyId: adminFamilyId,
        adminMember: adminMember,
      );
      return;
    }

    final hasPendingMarina = await _hasPendingDemoMarinaInvite(
      targetEmail: normalizedEmail,
      adminFamilyId: adminFamilyId,
    );
    if (hasPendingMarina) {
      await _deleteDuplicatePendingDemoMarinaInvites(
        targetEmail: normalizedEmail,
        adminFamilyId: adminFamilyId,
      );
      if (await _demoMarinaJoined(
        adminFamilyId: adminFamilyId,
        targetEmail: normalizedEmail,
      )) {
        await _upsertAdminInFamily(
          familyId: adminFamilyId,
          adminMember: adminMember,
        );
        return;
      }
      await _upsertAdminInFamily(
        familyId: adminFamilyId,
        adminMember: adminMember,
      );
      return;
    }

    await _upsertAdminInFamily(
      familyId: adminFamilyId,
      adminMember: adminMember,
    );

    await _invites.add(
      FamilyInvite(
        id: '',
        familyId: adminFamilyId,
        targetEmail: normalizedEmail,
        fromUid: '',
        fromName: 'Марина',
        fromEmail: _demoMarinaEmail,
        status: 'pending',
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ).toMap(),
    );
  }

  Stream<List<FamilyInvite>> streamInvitesForEmail(String email) {
    final normalizedEmail = email.trim().toLowerCase();
    return _invites
        .where('targetEmail', isEqualTo: normalizedEmail)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((snapshot) {
      final invites = snapshot.docs
          .map((doc) => FamilyInvite.fromMap(doc.id, doc.data()))
          .toList();
      invites.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return invites;
    });
  }

  Future<void> respondToInvite({
    required String inviteId,
    required bool accept,
    required String uid,
  }) async {
    final inviteRef = _invites.doc(inviteId);
    final inviteSnapshot = await inviteRef.get();
    final inviteData = Map<String, dynamic>.from(inviteSnapshot.data() ?? {});
    if (inviteData.isEmpty || inviteData['status']?.toString() != 'pending') {
      return;
    }

    final familyId = inviteData['familyId']?.toString() ?? '';
    final fromUid = inviteData['fromUid']?.toString() ?? '';
    final fromName = inviteData['fromName']?.toString() ?? '';
    final fromEmail = inviteData['fromEmail']?.toString() ?? '';
    await inviteRef.set(
      {'status': accept ? 'accepted' : 'rejected'},
      SetOptions(merge: true),
    );
    if (!accept || familyId.isEmpty) {
      return;
    }

    final userRef = _users.doc(uid);
    final userSnapshot = await userRef.get();
    final userData = Map<String, dynamic>.from(userSnapshot.data() ?? {});
    await userRef.set({
      'familyId': familyId,
      'role': 'parent',
    }, SetOptions(merge: true));

    final acceptedParent = FamilyMember(
      id: uid,
      name: userData['name']?.toString() ?? userData['email']?.toString() ?? 'Родитель',
      allergies: _toStringList(userData['allergies']),
      role: 'parent',
      email: userData['email']?.toString() ?? '',
    );
    try {
      await _mutateFamilyList(
        familyId: familyId,
        field: 'members',
        transform: (list) {
          var updated = _upsertMember(list, acceptedParent.toMap());
          final inviterUid = fromUid.trim();
          final inviterEmail = fromEmail.trim().toLowerCase();
          final inviterName = fromName.trim();
          if (inviterName.isEmpty && inviterEmail.isEmpty) {
            return updated;
          }
          if (inviterUid.isNotEmpty && inviterUid == uid) {
            return updated;
          }
          final inviterId = inviterUid.isNotEmpty
              ? inviterUid
              : 'invite_${inviterEmail.hashCode.abs()}';
          final alreadyMember = updated.any(
            (m) =>
                m['id']?.toString() == inviterId ||
                (inviterEmail.isNotEmpty &&
                    m['email']?.toString().toLowerCase() == inviterEmail),
          );
          if (alreadyMember) {
            return updated;
          }
          final inviterParent = FamilyMember(
            id: inviterId,
            name: inviterName.isEmpty
                ? (inviterEmail.isEmpty ? 'Родитель' : inviterEmail)
                : inviterName,
            allergies: const <String>[],
            role: 'parent',
            email: inviterEmail,
          );
          return _upsertMember(updated, inviterParent.toMap());
        },
      );
    } catch (_) {}
  }

  Future<void> addChildOrPet({
    required String familyId,
    required String name,
    required String role,
    required List<String> allergies,
    required String parentUid,
  }) async {
    final member = FamilyMember(
      id: _newId(),
      name: name,
      allergies: role == 'child' ? allergies : const [],
      role: role,
    );
    await addMember(familyId, member);
    if (role == 'child') {
      final parentDoc = await _users.doc(parentUid).get();
      final parentData = Map<String, dynamic>.from(parentDoc.data() ?? {});
      final parentMember = FamilyMember(
        id: parentUid,
        name: parentData['name']?.toString() ??
            parentData['email']?.toString() ??
            'Родитель',
        allergies: _toStringList(parentData['allergies']),
        role: 'parent',
        email: parentData['email']?.toString() ?? '',
      );
      await _users.doc(parentUid).set({
        'role': 'parent',
      }, SetOptions(merge: true));
      await _mutateFamilyList(
        familyId: familyId,
        field: 'members',
        transform: (list) => _upsertMember(list, parentMember.toMap()),
      );
    }
  }

  Stream<List<Product>> streamFridgeProducts(String familyId) {
    return _families.doc(familyId).snapshots().map((doc) {
      final data = doc.data() ?? {};
      final raw = data['fridge'] as List<dynamic>? ?? [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(Product.fromMap)
          .toList()
        ..sort((a, b) => a.expiryDate.compareTo(b.expiryDate));
    });
  }

  Stream<List<ShoppingItem>> streamShoppingItems(String familyId) {
    return _families.doc(familyId).snapshots().map((doc) {
      final data = doc.data() ?? {};
      final raw = data['shopping'] as List<dynamic>? ?? [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(ShoppingItem.fromMap)
          .toList();
    });
  }

  Stream<List<FamilyMember>> streamMembers(String familyId) {
    return _families.doc(familyId).snapshots().map((doc) {
      final data = doc.data() ?? {};
      final raw = data['members'] as List<dynamic>? ?? [];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(FamilyMember.fromMap)
          .toList();
    });
  }

  Stream<List<String>> streamInvites(String familyId) {
    return _families.doc(familyId).snapshots().map((doc) {
      final raw = doc.data()?['invites'];
      if (raw is Map<String, dynamic>) {
        return raw.keys.toList();
      }
      if (raw is List<dynamic>) {
        return raw.map((e) => e.toString()).toList();
      }
      return const <String>[];
    });
  }

  Stream<List<Recipe>> streamRecipes(String familyId) {
    return _families.doc(familyId).snapshots().map((doc) {
      final data = doc.data() ?? {};
      final raw = data['recipes'] as List<dynamic>? ?? [];
      final recipes = raw
          .whereType<Map<String, dynamic>>()
          .map(Recipe.fromMap)
          .where((recipe) => recipe.id.isNotEmpty && recipe.title.isNotEmpty)
          .toList();
      recipes.sort((a, b) => b.popularity.compareTo(a.popularity));
      return recipes;
    });
  }

  Stream<List<Map<String, dynamic>>> streamHistory(String familyId) {
    return _families.doc(familyId).snapshots().map((doc) {
      final raw = doc.data()?['history'] as List<dynamic>? ?? [];
      return raw
          .whereType<Map<String, dynamic>>()
          .toList()
        ..sort((a, b) {
          final aTs = (a['purchasedAt'] as num?)?.toInt() ?? 0;
          final bTs = (b['purchasedAt'] as num?)?.toInt() ?? 0;
          return bTs.compareTo(aTs);
        });
    });
  }

  Future<void> addProduct(String familyId, Product product) async {
    final normalized = product.copyWith(
      id: product.id.isEmpty ? _newId() : product.id,
    );
    await _mutateFamilyDoc(familyId, (data) {
      final fridge = _toMapList(data['fridge']);
      final history = _toMapList(data['history']);
      fridge.add(normalized.toMap());
      history.insert(0, {
        'id': _newId(),
        'name': normalized.name,
        'category': normalized.category,
        'purchasedAt': DateTime.now().millisecondsSinceEpoch,
      });
      data['fridge'] = fridge;
      data['history'] = history;
    });
  }

  Future<void> addMember(String familyId, FamilyMember member) async {
    final normalized = FamilyMember(
      id: member.id.isEmpty ? _newId() : member.id,
      name: member.name,
      allergies: member.allergies,
      role: member.role,
    );
    await _mutateFamilyList(
      familyId: familyId,
      field: 'members',
      transform: (list) => [...list, normalized.toMap()],
    );
  }

  Future<void> addShoppingItem(String familyId, ShoppingItem item) async {
    final normalized = item.copyWith(id: item.id.isEmpty ? _newId() : item.id);
    await _mutateFamilyList(
      familyId: familyId,
      field: 'shopping',
      transform: (list) => [...list, normalized.toMap()],
    );
  }

  Future<void> deleteShoppingItem(String familyId, String itemId) async {
    await _mutateFamilyList(
      familyId: familyId,
      field: 'shopping',
      transform: (list) =>
          list.where((e) => e['id']?.toString() != itemId).toList(),
    );
  }

  Future<void> toggleShoppingItem(
    String familyId,
    ShoppingItem item,
    bool checked,
  ) async {
    await _mutateFamilyList(
      familyId: familyId,
      field: 'shopping',
      transform: (list) {
        final updated = list
            .map((e) {
              if (e['id']?.toString() != item.id) {
                return e;
              }
              return item.copyWith(checked: checked).toMap();
            })
            .toList();
        return updated;
      },
    );
    if (checked) {
      await appendHistory(familyId, item.name);
    }
  }

  Future<void> reorderShopping(
    String familyId,
    int oldIndex,
    int newIndex,
  ) async {
    await _mutateFamilyList(
      familyId: familyId,
      field: 'shopping',
      transform: (list) {
        final updated = [...list];
        if (oldIndex < 0 ||
            oldIndex >= updated.length ||
            newIndex < 0 ||
            newIndex > updated.length) {
          return updated;
        }
        if (newIndex > oldIndex) {
          newIndex -= 1;
        }
        final item = updated.removeAt(oldIndex);
        updated.insert(newIndex, item);
        return updated;
      },
    );
  }

  Future<void> moveProductToShopping(
    String familyId,
    Product product, {
    bool removeFromFridge = true,
  }) async {
    await _mutateFamilyDoc(familyId, (data) {
      final fridge = _toMapList(data['fridge']);
      final shopping = _toMapList(data['shopping']);
      final normalizedName = product.name.trim().toLowerCase();
      final alreadyInShopping = shopping.any(
        (row) => row['name']?.toString().trim().toLowerCase() == normalizedName,
      );
      if (!alreadyInShopping) {
        shopping.add(
          ShoppingItem(
            id: _newId(),
            name: product.name,
            checked: false,
          ).toMap(),
        );
      }

      var newFridge = fridge;
      if (removeFromFridge) {
        final productId = product.id.trim();
        if (productId.isNotEmpty) {
          newFridge = fridge
              .where((item) => item['id']?.toString().trim() != productId)
              .toList();
        } else {
          var removed = false;
          newFridge = fridge.where((item) {
            if (removed) {
              return true;
            }
            final sameName =
                item['name']?.toString().trim().toLowerCase() == normalizedName;
            if (!sameName) {
              return true;
            }
            removed = true;
            return false;
          }).toList();
        }
      }
      data['fridge'] = newFridge;
      data['shopping'] = shopping;
    });
  }

  Future<void> deleteProduct(String familyId, String productId) async {
    await _mutateFamilyList(
      familyId: familyId,
      field: 'fridge',
      transform: (list) =>
          list.where((e) => e['id']?.toString() != productId).toList(),
    );
  }

  Future<void> updateProduct(String familyId, Product product) async {
    await _mutateFamilyList(
      familyId: familyId,
      field: 'fridge',
      transform: (list) {
        final updated = list
            .map((row) {
              if (row['id']?.toString() != product.id) {
                return row;
              }
              return product.toMap();
            })
            .toList();
        return updated;
      },
    );
  }

  Future<void> moveExpiredToShopping(String familyId) async {
    await _mutateFamilyDoc(familyId, (data) {
      final now = DateTime.now();
      final fridge = _toMapList(data['fridge']);
      final shopping = _toMapList(data['shopping']);
      final kept = <Map<String, dynamic>>[];
      for (final row in fridge) {
        final product = Product.fromMap(row);
        if (product.expiryDate.isBefore(now)) {
          shopping.add(
            ShoppingItem(
              id: _newId(),
              name: product.name,
              checked: false,
            ).toMap(),
          );
        } else {
          kept.add(row);
        }
      }
      data['fridge'] = kept;
      data['shopping'] = shopping;
    });
  }

  Future<void> addFromHistory(String familyId) async {
    await _mutateFamilyDoc(familyId, (data) {
      final history = _toMapList(data['history']);
      final shopping = _toMapList(data['shopping']);
      final existing = shopping.map((e) => e['name']?.toString()).toSet();
      final names = <String>[];
      for (final entry in history) {
        final name = entry['name']?.toString();
        if (name == null || name.isEmpty || existing.contains(name)) {
          continue;
        }
        names.add(name);
        existing.add(name);
        if (names.length == 5) {
          break;
        }
      }
      for (final name in names) {
        shopping.add(
          ShoppingItem(
            id: _newId(),
            name: name,
            checked: false,
          ).toMap(),
        );
      }
      data['shopping'] = shopping;
    });
  }

  Future<void> appendHistory(String familyId, String name, {String? category}) async {
    await _mutateFamilyList(
      familyId: familyId,
      field: 'history',
      transform: (list) => [
        {
          'id': _newId(),
          'name': name,
          if (category != null && category.trim().isNotEmpty)
            'category': category.trim(),
          'purchasedAt': DateTime.now().millisecondsSinceEpoch,
        },
        ...list,
      ],
    );
  }

  Future<void> addRecipe(String familyId, Recipe recipe) async {
    final normalized = recipe.copyWith(
      id: recipe.id.isEmpty ? _newId() : recipe.id,
      votedBy: recipe.votedBy.toSet().toList(),
      popularity: recipe.votedBy.toSet().length,
    );
    await _mutateFamilyList(
      familyId: familyId,
      field: 'recipes',
      transform: (list) => [...list, normalized.toMap()],
    );
  }

  Future<void> voteRecipe({
    required String familyId,
    required String recipeId,
    required String userId,
    required bool upvote,
  }) async {
    await _mutateFamilyList(
      familyId: familyId,
      field: 'recipes',
      transform: (list) {
        final updated = list
            .map((row) {
              if (row['id']?.toString() != recipeId) {
                return row;
              }
              final recipe = Recipe.fromMap(row);
              final voters = recipe.votedBy.toSet();
              if (upvote) {
                voters.add(userId);
              } else {
                voters.remove(userId);
              }
              return recipe
                  .copyWith(
                    votedBy: voters.toList(),
                    popularity: voters.length,
                  )
                  .toMap();
            })
            .toList();
        return updated;
      },
    );
  }

  Future<void> _mutateFamilyList({
    required String familyId,
    required String field,
    required List<Map<String, dynamic>> Function(List<Map<String, dynamic>>) transform,
  }) async {
    await _mutateFamilyDoc(familyId, (data) {
      final current = _toMapList(data[field]);
      data[field] = transform(current);
    });
  }

  Future<void> _mutateFamilyDoc(
    String familyId,
    void Function(Map<String, dynamic> data) mutate,
  ) async {
    final ref = _families.doc(familyId);
    await _firestore.runTransaction((tx) async {
      final snapshot = await tx.get(ref);
      final data = Map<String, dynamic>.from(snapshot.data() ?? {});
      mutate(data);
      tx.set(ref, data, SetOptions(merge: true));
    });
  }

  List<Map<String, dynamic>> _toMapList(Object? source) {
    final list = source as List<dynamic>? ?? [];
    return list.map((entry) {
      if (entry is Map<String, dynamic>) {
        return Map<String, dynamic>.from(entry);
      }
      if (entry is Map) {
        return Map<String, dynamic>.from(entry);
      }
      return <String, dynamic>{};
    }).where((entry) => entry.isNotEmpty).toList();
  }

  List<Map<String, dynamic>> _upsertMember(
    List<Map<String, dynamic>> members,
    Map<String, dynamic> target,
  ) {
    final id = target['id']?.toString();
    final updated = members.where((member) => member['id']?.toString() != id).toList();
    updated.add(target);
    return updated;
  }

  List<String> _toStringList(Object? source) {
    final list = source as List<dynamic>? ?? [];
    return list.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
  }

  String _newId() {
    return DateTime.now().microsecondsSinceEpoch.toString();
  }
}
