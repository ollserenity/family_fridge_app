import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/auth_service.dart';
import '../services/firestore_service.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider({
    AuthService? authService,
    FirestoreService? firestoreService,
  })  : _authService = authService ?? AuthService(),
        _firestoreService = firestoreService;

  final AuthService _authService;
  final FirestoreService? _firestoreService;
  StreamSubscription<void>? _subscription;

  bool _initialized = false;
  bool _loading = false;
  String? _uid;
  String? _email;
  String? _error;

  bool get initialized => _initialized;
  bool get loading => _loading;
  bool get isAuthenticated => _uid != null;
  bool get isMockMode => _authService.isMockMode;
  bool isEmailRegistered(String email) => _authService.isEmailRegistered(email);
  String? get uid => _uid;
  String? get email => _email;
  String? get error => _error;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    if (_authService.isMockMode) {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getString('auth_uid');
      final email = prefs.getString('auth_email');
      if (uid != null && email != null && email.isNotEmpty) {
        _authService.restoreMockSession(uid: uid, email: email);
      }
    }
    _syncFromService();
    _subscription = _authService.authStateChanges.listen((_) {
      _syncFromService();
    });
    _initialized = true;
    notifyListeners();
  }

  Future<void> registerEmail(String email, String password) async {
    await _runAuthAction(() async {
      await _authService.registerEmail(email, password);
      _syncFromService();
      await _persistSession();
    });
  }

  Future<void> loginEmail(String email, String password) async {
    await _runAuthAction(() async {
      if (_authService.isMockMode && !_authService.isEmailRegistered(email)) {
        final firestore = _firestoreService;
        if (firestore != null && await firestore.userExistsByEmail(email)) {
          _authService.storeMockCredential(email, password);
        }
      }
      await _authService.loginEmail(email, password);
      _syncFromService();
      await _persistSession();
    });
  }

  Future<void> prepareEmailForRegistration(String email) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) {
      return;
    }
    AuthService.releaseMockCredentials(normalized);
    final firestore = _firestoreService;
    if (firestore != null) {
      try {
        await firestore.clearSessionDataByEmail(normalized);
      } catch (_) {}
    }
  }

  Future<void> resetDemoAccounts(List<String> emails) async {
    final currentEmail = _email?.trim().toLowerCase();
    final firestore = _firestoreService;
    var shouldLogout = false;

    for (final raw in emails) {
      final normalized = raw.trim().toLowerCase();
      if (normalized.isEmpty) {
        continue;
      }
      AuthService.releaseMockCredentials(normalized);
      if (firestore != null) {
        try {
          await firestore.clearSessionDataByEmail(normalized);
        } catch (_) {}
      }
      if (normalized == currentEmail) {
        shouldLogout = true;
      }
    }

    if (shouldLogout && isAuthenticated) {
      await logout();
    }
  }

  Future<void> logout() async {
    await _runAuthAction(() async {
      await _authService.logout();
      _syncFromService();
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('auth_uid');
      await prefs.remove('auth_email');
    });
  }

  Future<void> _runAuthAction(Future<void> Function() action) async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      await action();
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void _syncFromService() {
    _uid = _authService.currentUid;
    _email = _authService.currentEmail;
  }

  Future<void> _persistSession() async {
    final uid = _uid;
    final email = _email;
    if (uid == null || email == null) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_uid', uid);
    await prefs.setString('auth_email', email);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
