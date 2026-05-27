import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class AuthService {
  AuthService({FirebaseAuth? auth}) : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;
  final StreamController<void> _mockController = StreamController<void>.broadcast();

  static final Map<String, String> _mockCredentials = <String, String>{};
  String? _mockEmail;
  String? _mockUid;

  bool get isMockMode => kIsWeb;
  bool get isAuthenticated => isMockMode ? _mockUid != null : _auth.currentUser != null;
  String? get currentUid => isMockMode ? _mockUid : _auth.currentUser?.uid;
  String? get currentEmail => isMockMode ? _mockEmail : _auth.currentUser?.email;

  Stream<void> get authStateChanges {
    if (isMockMode) {
      return _mockController.stream;
    }
    return _auth.authStateChanges().map((_) {});
  }

  bool isEmailRegistered(String email) {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty) {
      return false;
    }
    if (isMockMode) {
      return _mockCredentials.containsKey(normalizedEmail);
    }
    return false;
  }

  static void releaseMockCredentials(String email) {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty) {
      return;
    }
    _mockCredentials.remove(normalizedEmail);
  }

  void storeMockCredential(String email, String password) {
    if (!isMockMode) {
      return;
    }
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty || password.isEmpty) {
      return;
    }
    _mockCredentials[normalizedEmail] = password;
  }

  Future<void> registerEmail(String email, String password) async {
    if (isMockMode) {
      final normalizedEmail = email.trim().toLowerCase();
      if (_mockCredentials.containsKey(normalizedEmail)) {
        throw FirebaseAuthException(
          code: 'email-already-in-use',
          message: 'Аккаунт с этой почтой уже зарегистрирован. Войдите через вкладку «Вход».',
        );
      }
      _mockCredentials[normalizedEmail] = password;
      _mockUid = _uidFromEmail(normalizedEmail);
      _mockEmail = normalizedEmail;
      _mockController.add(null);
      return;
    }
    await _auth.createUserWithEmailAndPassword(email: email, password: password);
  }

  Future<void> loginEmail(String email, String password) async {
    if (isMockMode) {
      final normalizedEmail = email.trim().toLowerCase();
      final savedPassword = _mockCredentials[normalizedEmail];
      if (savedPassword != null && savedPassword != password) {
        throw FirebaseAuthException(
          code: 'invalid-credential',
          message: 'Неверный email или пароль',
        );
      }
      if (savedPassword == null) {
        throw FirebaseAuthException(
          code: 'user-not-found',
          message:
              'Аккаунт не найден. Зарегистрируйтесь или проверьте email.',
        );
      }
      _mockUid = _uidFromEmail(normalizedEmail);
      _mockEmail = normalizedEmail;
      _mockController.add(null);
      return;
    }
    await _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> logout() async {
    if (isMockMode) {
      _mockUid = null;
      _mockEmail = null;
      _mockController.add(null);
      return;
    }
    await _auth.signOut();
  }

  void restoreMockSession({required String uid, required String email}) {
    if (!isMockMode) {
      return;
    }
    _mockUid = uid;
    _mockEmail = email.trim().toLowerCase();
    _mockController.add(null);
  }

  static String uidForEmail(String email) {
    final normalized = email.trim().toLowerCase();
    return 'web_${normalized.hashCode.abs()}';
  }

  String _uidFromEmail(String email) => uidForEmail(email);
}
