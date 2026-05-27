import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuth;
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';
import 'models/user_profile.dart';
import 'providers/auth_provider.dart';
import 'screens/history_add_product_screen.dart';
import 'screens/home_screen.dart';
import 'screens/manual_add_product_screen.dart';
import 'screens/profiles_screen.dart';
import 'screens/recipes_screen.dart';
import 'screens/scanner_screen.dart';
import 'screens/shopping_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/firestore_service.dart';
import 'services/in_app_push_service.dart';
import 'services/notification_service.dart';
import 'theme/app_theme.dart';
import 'utils/reminder_lead_schedule.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  if (kIsWeb && FirebaseAuth.instance.currentUser == null) {
    try {
      await FirebaseAuth.instance.signInAnonymously();
    } catch (e) {
      debugPrint('Anonymous auth failed: $e');
    }
  }
  await NotificationService.instance.initialize();
  runApp(const FamilyFridgeApp());
}

class FamilyFridgeApp extends StatelessWidget {
  const FamilyFridgeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'Семейный холодильник',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      home: const MainScreen(),
      onGenerateRoute: (settings) {
        if (settings.name == ScannerScreen.routeName) {
          final args = settings.arguments as ScannerArguments?;
          return MaterialPageRoute(
            builder: (_) => ScannerScreen(args: args),
          );
        }
        if (settings.name == ManualAddProductScreen.routeName) {
          final args = settings.arguments as ManualAddArguments?;
          if (args == null) {
            return null;
          }
          return MaterialPageRoute(
            builder: (_) => ManualAddProductScreen(args: args),
          );
        }
        if (settings.name == HistoryAddProductScreen.routeName) {
          final args = settings.arguments as HistoryAddArguments?;
          if (args == null) {
            return null;
          }
          return MaterialPageRoute(
            builder: (_) => HistoryAddProductScreen(args: args),
          );
        }
        if (settings.name == RecipesScreen.routeName) {
          final args = settings.arguments as RecipesArguments?;
          return MaterialPageRoute(
            builder: (_) => RecipesScreen(args: args),
          );
        }
        return null;
      },
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  static const String _prefsNotificationLeadDaysKey = 'notification_lead_days';

  final FirestoreService _firestoreService = FirestoreService();
  late final AuthProvider _authProvider = AuthProvider(
    firestoreService: _firestoreService,
  );
  int _selectedIndex = 2;
  int _notificationDays = 3;
  String? _startupError;
  String? _fridgePushScopeKey;
  bool _fridgeExpiryPushSessionConsumed = false;
  ProfileAuthTab? _pendingAuthTab;

  @override
  void initState() {
    super.initState();
    _loadNotificationLeadDays();
    _bootstrap();
    _authProvider.addListener(_onAuthStateChanged);
  }

  Future<void> _loadNotificationLeadDays() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getInt(_prefsNotificationLeadDaysKey);
    if (!mounted) {
      return;
    }
    if (stored != null && kAllowedReminderLeadDays.contains(stored)) {
      setState(() {
        _notificationDays = stored;
      });
    }
  }

  void _persistNotificationLeadDays(int days) {
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setInt(_prefsNotificationLeadDaysKey, days),
    );
  }

  Future<void> _bootstrap() async {
    await _authProvider.initialize();
    await _refreshFamilyContext();
  }

  Future<void> _refreshFamilyContext() async {
    final userId = _authProvider.uid;
    final email = _authProvider.email;
    if (userId == null || email == null) {
      if (!mounted) {
        return;
      }
      setState(() {
        _startupError = null;
      });
      return;
    }

    try {
      final profile = await _firestoreService
          .getUserProfile(userId)
          .timeout(const Duration(seconds: 12));
      if (!mounted) {
        return;
      }
      if (profile == null) {
        setState(() {
          _startupError = null;
        });
        return;
      }
      final nextScope = '$userId|${profile.familyId.trim()}';
      setState(() {
        if (_fridgePushScopeKey != nextScope) {
          _fridgePushScopeKey = nextScope;
          _fridgeExpiryPushSessionConsumed = false;
        }
        _startupError = null;
      });
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _startupError = e.toString();
      });
    }
  }

  void _onAuthStateChanged() {
    if (!_authProvider.isAuthenticated) {
      setState(() {
        _pendingAuthTab = null;
        _selectedIndex = 2;
      });
    }
    _refreshFamilyContext();
  }

  @override
  void dispose() {
    _authProvider.removeListener(_onAuthStateChanged);
    _authProvider.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_authProvider.initialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!_authProvider.isAuthenticated) {
      if (_pendingAuthTab == null) {
        return WelcomeScreen(
          onLogin: () => setState(() => _pendingAuthTab = ProfileAuthTab.login),
          onRegister: () =>
              setState(() => _pendingAuthTab = ProfileAuthTab.register),
        );
      }
      return ProfilesScreen(
        authProvider: _authProvider,
        firestoreService: _firestoreService,
        notificationDays: _notificationDays,
        onNotificationDaysChanged: (days) {
          setState(() {
            _notificationDays = days;
            _fridgeExpiryPushSessionConsumed = false;
          });
          _persistNotificationLeadDays(days);
        },
        onFamilyChanged: _refreshFamilyContext,
        initialAuthTab: _pendingAuthTab,
        onAuthCancelled: () => setState(() => _pendingAuthTab = null),
        onAuthenticated: () {
          setState(() {
            _pendingAuthTab = null;
            _selectedIndex = 2;
          });
          _refreshFamilyContext();
        },
      );
    }

    final uid = _authProvider.uid!;

    return StreamBuilder<UserProfile?>(
      stream: _firestoreService.streamUserProfile(uid),
      builder: (context, profileSnapshot) {
        final profile = profileSnapshot.data;
        final familyId = profile?.familyId.trim() ?? '';
        final profileReady = profile != null && familyId.isNotEmpty;

        if (profileReady) {
          final nextScope = '$uid|$familyId';
          if (_fridgePushScopeKey != nextScope) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted || _fridgePushScopeKey == nextScope) {
                return;
              }
              setState(() {
                _fridgePushScopeKey = nextScope;
                _fridgeExpiryPushSessionConsumed = false;
              });
            });
          }
        }

        final screens = <Widget>[
          !profileReady
              ? const _ProfilePendingScreen()
              : HomeScreen(
                  familyId: familyId,
                  currentUserId: uid,
                  firestoreService: _firestoreService,
                  notificationDays: _notificationDays,
                  allowFridgeExpiryPushes: !_fridgeExpiryPushSessionConsumed,
                  onFridgeExpiryPushSessionFinished: () {
                    if (_fridgeExpiryPushSessionConsumed) {
                      return;
                    }
                    setState(() {
                      _fridgeExpiryPushSessionConsumed = true;
                    });
                  },
                ),
          !profileReady
              ? const _ProfilePendingScreen()
              : ShoppingScreen(
                  familyId: familyId,
                  firestoreService: _firestoreService,
                ),
          ProfilesScreen(
            authProvider: _authProvider,
            firestoreService: _firestoreService,
            notificationDays: _notificationDays,
            onNotificationDaysChanged: (days) {
              setState(() {
                _notificationDays = days;
                _fridgeExpiryPushSessionConsumed = false;
              });
              _persistNotificationLeadDays(days);
            },
            onFamilyChanged: _refreshFamilyContext,
            onAuthenticated: () {
              setState(() {
                _selectedIndex = 2;
              });
            },
          ),
        ];

        return Scaffold(
          body: screens[_selectedIndex],
          appBar: _startupError == null
              ? null
              : AppBar(
                  title: const Text('Семейный холодильник'),
                  actions: [
                    IconButton(
                      onPressed: () {
                        setState(() {
                          _startupError = null;
                        });
                        _bootstrap();
                      },
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _selectedIndex,
            onTap: (index) {
              setState(() {
                _selectedIndex = index;
              });
            },
            items: const [
              BottomNavigationBarItem(
                icon: Icon(Icons.kitchen),
                label: 'Холодильник',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.shopping_cart),
                label: 'Покупки',
              ),
              BottomNavigationBarItem(
                icon: Icon(Icons.people),
                label: 'Профиль',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ProfilePendingScreen extends StatelessWidget {
  const _ProfilePendingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text(
                'Загрузка данных профиля...',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
