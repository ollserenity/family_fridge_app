import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../constants/allergens.dart';
import '../models/family_invite.dart';
import '../models/family_member.dart';
import '../models/user_profile.dart';
import '../providers/auth_provider.dart';
import '../services/firestore_service.dart';
import '../services/fridge_alert_dispatcher.dart';
import 'welcome_screen.dart';

class ProfilesScreen extends StatefulWidget {
  const ProfilesScreen({
    super.key,
    required this.authProvider,
    required this.firestoreService,
    required this.notificationDays,
    required this.onNotificationDaysChanged,
    required this.onFamilyChanged,
    this.initialAuthTab,
    this.onAuthenticated,
    this.onAuthCancelled,
  });

  final AuthProvider authProvider;
  final FirestoreService firestoreService;
  final int notificationDays;
  final ValueChanged<int> onNotificationDaysChanged;
  final VoidCallback onFamilyChanged;
  final ProfileAuthTab? initialAuthTab;
  final VoidCallback? onAuthenticated;
  final VoidCallback? onAuthCancelled;

  @override
  State<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends State<ProfilesScreen> {
  static final RegExp _namePattern = RegExp(r'^[A-Za-zА-Яа-яЁё]+$');
  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );
  static final RegExp _passwordUppercasePattern = RegExp(r'[A-Z]');
  static final RegExp _passwordDigitPattern = RegExp(r'\d');
  static final RegExp _passwordSymbolPattern = RegExp(r'[^A-Za-z0-9]');

  final GlobalKey<FormState> _registerFormKey = GlobalKey<FormState>();
  final GlobalKey<FormState> _loginFormKey = GlobalKey<FormState>();
  final TextEditingController _registerEmailController = TextEditingController();
  final TextEditingController _registerPasswordController =
      TextEditingController();
  final TextEditingController _registerNameController = TextEditingController();
  final Set<String> _registerAllergies = <String>{};
  final TextEditingController _loginEmailController = TextEditingController();
  final TextEditingController _loginPasswordController = TextEditingController();

  int _registerStep = 0;
  String? _demoInvitePreparedForUid;
  bool _demoInviteSchedulePending = false;
  bool _registerPasswordVisible = false;
  bool _loginPasswordVisible = false;

  @override
  void dispose() {
    _registerEmailController.dispose();
    _registerPasswordController.dispose();
    _registerNameController.dispose();
    _loginEmailController.dispose();
    _loginPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = widget.authProvider;
    if (!auth.initialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!auth.isAuthenticated) {
      return _buildAuthScreen(context);
    }
    final uid = auth.uid;
    if (uid == null) {
      return _buildAuthScreen(context);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Профиль'),
        actions: [
          IconButton(
            onPressed: auth.loading
                ? null
                : () async {
                    await auth.logout();
                    if (!mounted) {
                      return;
                    }
                    widget.onFamilyChanged();
                    setState(() {});
                  },
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: StreamBuilder<UserProfile?>(
        stream: widget.firestoreService.streamUserProfile(uid),
        builder: (context, profileSnapshot) {
          if (profileSnapshot.hasError) {
            return _buildProfileLoadError(uid);
          }
          final profile = profileSnapshot.data;
          if (profile == null) {
            return _buildCreateProfile(uid);
          }
          return StreamBuilder<List<FamilyMember>>(
            stream: widget.firestoreService.streamMembers(profile.familyId),
            builder: (context, membersSnapshot) {
              final members = membersSnapshot.data ?? const <FamilyMember>[];
              final isAdmin = _isDemoAdmin(profile);
              _scheduleDemoInvite(profile, isAdmin);
              return StreamBuilder<List<FamilyInvite>>(
                stream: widget.firestoreService
                    .streamInvitesForEmail(auth.email ?? ''),
                builder: (context, invitesSnapshot) {
                  final invites = invitesSnapshot.data ?? const <FamilyInvite>[];
                  return Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.all(12),
                          children: [
                            _buildCurrentProfileCard(profile),
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () => _showEditProfileSheet(profile),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Изменить профиль'),
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'Семья',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 6),
                            ...members.map(_buildMemberTile),
                            const SizedBox(height: 8),
                            ElevatedButton.icon(
                              onPressed: () => _showAddFamilyDialog(profile),
                              icon: const Icon(Icons.person_add),
                              label: const Text('Добавить семью'),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'Входящие заявки',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (invites.isEmpty)
                              const Card(
                                child: ListTile(
                                  title: Text('Нет активных заявок'),
                                ),
                              )
                            else
                              ...invites.map(_buildInviteTile),
                            const SizedBox(height: 14),
                            const Text(
                              'Уведомления',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [1, 3, 7].map((days) {
                                return ChoiceChip(
                                  selected: widget.notificationDays == days,
                                  label: Text('$days дн.'),
                                  onSelected: (_) {
                                    widget.onNotificationDaysChanged(days);
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                      _buildBottomFooter(isAdmin),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildAuthScreen(BuildContext context) {
    final isLogin = widget.initialAuthTab == ProfileAuthTab.login;

    return Scaffold(
      appBar: AppBar(
        title: Text(isLogin ? 'Вход' : 'Регистрация'),
        leading: widget.onAuthCancelled != null
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: widget.onAuthCancelled,
              )
            : null,
      ),
      body: isLogin ? _buildLoginForm() : _buildRegisterForm(),
    );
  }

  Widget _buildRegisterForm() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: _registerStep == 0
          ? _buildRegisterCredentialsStep()
          : _buildRegisterAllergiesStep(),
    );
  }

  Widget _buildRegisterCredentialsStep() {
    return ListView(
      key: const ValueKey('register_step_credentials'),
      padding: const EdgeInsets.all(16),
      children: [
        _buildRegisterStepHeader(
          step: 1,
          title: 'Данные аккаунта',
          subtitle: 'Введите почту, пароль и имя',
          icon: Icons.person_outline,
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              colors: [Color(0x1F42A5F5), Color(0x1F1565C0)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Card(
            elevation: 0,
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Form(
                key: _registerFormKey,
                child: Column(
                  children: [
                    TextFormField(
                      controller: _registerEmailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.alternate_email),
                      ),
                      validator: _validateRegisterEmail,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _registerPasswordController,
                      decoration: const InputDecoration(
                        labelText: 'Пароль',
                        prefixIcon: Icon(Icons.lock_outline),
                      ).copyWith(
                        suffixIcon: IconButton(
                          onPressed: () {
                            setState(() {
                              _registerPasswordVisible = !_registerPasswordVisible;
                            });
                          },
                          icon: Icon(
                            _registerPasswordVisible
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                      obscureText: !_registerPasswordVisible,
                      validator: _validateRegisterPassword,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _registerNameController,
                      decoration: const InputDecoration(
                        labelText: 'Имя',
                        prefixIcon: Icon(Icons.badge_outlined),
                      ),
                      validator: _validateRegisterName,
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed:
                            widget.authProvider.loading ? null : _goToAllergyStep,
                        icon: const Icon(Icons.arrow_forward),
                        label: const Text('Далее'),
                      ),
                    ),
                    if (widget.authProvider.error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          widget.authProvider.error!,
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRegisterAllergiesStep() {
    return ListView(
      key: const ValueKey('register_step_allergies'),
      padding: const EdgeInsets.all(16),
      children: [
        _buildRegisterStepHeader(
          step: 2,
          title: 'Аллергии профиля',
          subtitle: 'Выберите все, что нужно учитывать',
          icon: Icons.health_and_safety_outlined,
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: const LinearGradient(
              colors: [Color(0x1F42A5F5), Color(0x1F1565C0)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Card(
            elevation: 0,
            color: Colors.transparent,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Выбрано: ${_registerAllergies.length}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildAllergenSelector(
                    selected: _registerAllergies,
                    onToggle: (allergen, selected) {
                      setState(() {
                        if (selected) {
                          _registerAllergies.add(allergen);
                        } else {
                          _registerAllergies.remove(allergen);
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: widget.authProvider.loading
                              ? null
                              : () {
                                  setState(() {
                                    _registerStep = 0;
                                  });
                                },
                          icon: const Icon(Icons.arrow_back),
                          label: const Text('Назад'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed:
                              widget.authProvider.loading ? null : _register,
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Завершить'),
                        ),
                      ),
                    ],
                  ),
                  if (widget.authProvider.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        widget.authProvider.error!,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoginForm() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Form(
              key: _loginFormKey,
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Вход в профиль',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _loginEmailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      prefixIcon: Icon(Icons.alternate_email),
                    ),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty || !text.contains('@')) {
                        return 'Введите email';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _loginPasswordController,
                    decoration: const InputDecoration(
                      labelText: 'Пароль',
                      prefixIcon: Icon(Icons.lock_outline),
                    ).copyWith(
                      suffixIcon: IconButton(
                        onPressed: () {
                          setState(() {
                            _loginPasswordVisible = !_loginPasswordVisible;
                          });
                        },
                        icon: Icon(
                          _loginPasswordVisible
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                      ),
                    ),
                    obscureText: !_loginPasswordVisible,
                    validator: (value) {
                      if ((value ?? '').isEmpty) {
                        return 'Введите пароль';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: widget.authProvider.loading ? null : _login,
                      icon: const Icon(Icons.login),
                      label: const Text('Войти'),
                    ),
                  ),
                  if (widget.authProvider.error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        widget.authProvider.error!,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCreateProfile(String uid) {
    final email = widget.authProvider.email;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Профиль еще не создан'),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => _createMissingProfile(uid, email),
              child: const Text('Создать профиль'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileLoadError(String uid) {
    final email = widget.authProvider.email;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Ошибка загрузки профиля'),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => _createMissingProfile(uid, email),
              child: const Text('Повторить'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentProfileCard(UserProfile profile) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              profile.name,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              profile.email,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (profile.allergies.isEmpty)
                  const Chip(label: Text('без аллергий'))
                else
                  ...profile.allergies.map((allergy) => Chip(label: Text(allergy))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberTile(FamilyMember member) {
    final roleLabel = _memberRoleLabel(member.role);
    final email = member.email.trim();
    final details = <String>[
      ?roleLabel,
      if (email.isNotEmpty) email,
      _allergiesLabel(member.allergies),
    ];
    return Card(
      child: ListTile(
        leading: Icon(
          member.role == 'pet'
              ? Icons.pets
              : member.role == 'child'
                  ? Icons.child_care
                  : Icons.person,
        ),
        title: Text(member.name),
        subtitle: Text(details.join(' · ')),
      ),
    );
  }

  Widget _buildInviteTile(FamilyInvite invite) {
    final fromName = invite.fromName.trim().isEmpty ? 'Марина' : invite.fromName.trim();
    final fromEmail = invite.fromEmail.trim().isEmpty
        ? 'test_marina@mail.ru'
        : invite.fromEmail.trim();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.mail_outline),
        title: Text('Заявка от: $fromName'),
        subtitle: Text(fromEmail),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: () => _respondInvite(invite, true),
              icon: const Icon(Icons.check, color: Colors.green),
            ),
            IconButton(
              onPressed: () => _respondInvite(invite, false),
              icon: const Icon(Icons.close, color: Colors.redAccent),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _register() async {
    final email = _registerEmailController.text.trim();
    final password = _registerPasswordController.text.trim();
    final name = _registerNameController.text.trim();
    final emailError = _validateRegisterEmail(email);
    if (emailError != null) {
      _showMessage(emailError);
      return;
    }
    final passwordError = _validateRegisterPassword(password);
    if (passwordError != null) {
      _showMessage(passwordError);
      return;
    }
    final nameError = _validateRegisterName(name);
    if (nameError != null) {
      _showMessage(nameError);
      return;
    }
    final allergies = _registerAllergies.toList();

    if (widget.authProvider.isEmailRegistered(email)) {
      _showMessage(
        'Вы уже зарегистрировались в этой сессии. Войдите через экран «Вход» или выйдите из аккаунта.',
      );
      return;
    }
    try {
      await widget.authProvider.prepareEmailForRegistration(email);
    } catch (_) {}

    try {
      await widget.authProvider.registerEmail(email, password);
      final uid = widget.authProvider.uid;
      if (uid == null) {
        _showMessage('Не удалось получить UID');
        return;
      }
      await widget.firestoreService.ensureUserProfile(
        uid: uid,
        email: email,
        name: name,
        allergies: allergies,
        forceName: true,
      );
      if (!mounted) {
        return;
      }
      widget.onFamilyChanged();
      _registerStep = 0;
      _registerAllergies.clear();
      widget.onAuthenticated?.call();
      setState(() {});
    } catch (e) {
      _showMessage(_formatRegisterError(e));
    }
  }

  Future<void> _login() async {
    if (!(_loginFormKey.currentState?.validate() ?? false)) {
      return;
    }
    final email = _loginEmailController.text.trim();
    final password = _loginPasswordController.text.trim();
    try {
      await widget.authProvider.loginEmail(email, password);
      final uid = widget.authProvider.uid;
      if (uid == null) {
        _showMessage('Не удалось получить UID');
        return;
      }
      final fallbackName = email.split('@').first;
      await widget.firestoreService.ensureUserProfile(
        uid: uid,
        email: email,
        name: fallbackName,
      );
      if (!mounted) {
        return;
      }
      widget.onFamilyChanged();
      widget.onAuthenticated?.call();
      setState(() {});
    } catch (e) {
      _showMessage('Ошибка входа: ${_formatError(e)}');
    }
  }

  Future<bool> _saveProfile({
    required UserProfile profile,
    required String name,
    required String email,
    required List<String> allergies,
  }) async {
    if (name.isEmpty) {
      _showMessage('Введите имя');
      return false;
    }
    if (email.isEmpty || !email.contains('@')) {
      _showMessage('Введите корректный email');
      return false;
    }
    await widget.firestoreService.updateUserProfile(
      uid: profile.uid,
      name: name,
      allergies: allergies,
      email: email,
    );
    _showMessage('Профиль сохранен');
    return true;
  }

  Future<void> _createMissingProfile(String uid, String? email) async {
    final safeEmail = (email == null || email.trim().isEmpty)
        ? '$uid@local'
        : email.trim();
    final fallbackName = safeEmail.split('@').first;
    try {
      await widget.firestoreService.ensureUserProfile(
        uid: uid,
        email: safeEmail,
        name: fallbackName,
      );
      widget.onFamilyChanged();
    } catch (e) {
      _showMessage('Ошибка создания профиля: ${_formatError(e)}');
    }
  }

  String _formatError(Object error) {
    if (error is FirebaseException) {
      final code = error.code;
      final message = error.message ?? error.toString();
      return '$code: $message';
    }
    return error.toString();
  }

  String _formatRegisterError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('email-already-in-use') ||
        message.contains('уже зарегистрирован')) {
      return 'Эта почта уже есть в Firebase. Войдите через «Вход» с тем же паролем '
          'или нажмите «Выйти» в профиле, затем зарегистрируйтесь снова.';
    }
    return 'Ошибка регистрации: ${_formatError(error)}';
  }

  void _goToAllergyStep() {
    if (!(_registerFormKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _registerStep = 1;
    });
  }

  Future<void> _showAddFamilyDialog(UserProfile profile) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.send),
              title: const Text('Отправить заявку'),
              onTap: () => Navigator.of(context).pop('invite'),
            ),
            ListTile(
              leading: const Icon(Icons.child_care),
              title: const Text('Добавить ребёнка/животное'),
              onTap: () => Navigator.of(context).pop('dependent'),
            ),
          ],
        ),
      ),
    );
    if (action == 'invite') {
      await _showInviteDialog(profile);
      return;
    }
    if (action == 'dependent') {
      await _showAddMemberDialog(profile);
    }
  }

  Future<void> _showInviteDialog(UserProfile profile) async {
    final emailController = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Отправить заявку'),
        content: TextField(
          controller: emailController,
          decoration: const InputDecoration(labelText: 'Email пользователя'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Отправить'),
          ),
        ],
      ),
    );
    if (ok != true) {
      return;
    }
    final email = emailController.text.trim().toLowerCase();
    if (email.isEmpty) {
      _showMessage('Введите email');
      return;
    }
    await widget.firestoreService.sendFamilyInvite(
      familyId: profile.familyId,
      targetEmail: email,
      fromUid: profile.uid,
      fromName: profile.name,
      fromEmail: profile.email,
    );
    _showMessage('Заявка отправлена');
  }

  Future<void> _showAddMemberDialog(UserProfile profile) async {
    final nameController = TextEditingController();
    final childAllergies = <String>{};
    String role = 'child';

    final result = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Новый член семьи'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Имя'),
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      initialValue: role,
                      items: const [
                        DropdownMenuItem(value: 'child', child: Text('Ребенок')),
                        DropdownMenuItem(value: 'pet', child: Text('Животное')),
                      ],
                      onChanged: (value) {
                        if (value == null) {
                          return;
                        }
                        setDialogState(() {
                          role = value;
                        });
                      },
                    ),
                    if (role == 'child') ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Аллергии ребенка',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _buildAllergenSelector(
                        selected: childAllergies,
                        onToggle: (allergen, selected) {
                          setDialogState(() {
                            if (selected) {
                              childAllergies.add(allergen);
                            } else {
                              childAllergies.remove(allergen);
                            }
                          });
                        },
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Добавить'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result != true) {
      return;
    }
    final name = nameController.text.trim();
    if (name.isEmpty) {
      return;
    }
    final allergies = childAllergies.toList();
    await widget.firestoreService.addChildOrPet(
      familyId: profile.familyId,
      name: name,
      role: role,
      allergies: allergies,
      parentUid: profile.uid,
    );
    _showMessage('Член семьи добавлен');
  }

  Future<void> _respondInvite(FamilyInvite invite, bool accept) async {
    final uid = widget.authProvider.uid;
    if (uid == null) {
      return;
    }
    try {
      await widget.firestoreService.respondToInvite(
        inviteId: invite.id,
        accept: accept,
        uid: uid,
      );
      widget.onFamilyChanged();
      _showMessage(accept ? 'Приглашение принято' : 'Приглашение отклонено');
    } catch (e) {
      _showMessage('Ошибка обработки приглашения: ${_formatError(e)}');
    }
  }

  Future<void> _showEditProfileSheet(UserProfile profile) async {
    final nameController = TextEditingController(text: profile.name);
    final emailController = TextEditingController(text: profile.email);
    final selectedAllergies = <String>{
      ...profile.allergies.where(kAllergens.contains),
    };
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 16,
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Изменить профиль',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameController,
                      decoration: const InputDecoration(labelText: 'Имя'),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Email'),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Аллергии',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 6),
                    _buildAllergenSelector(
                      selected: selectedAllergies,
                      onToggle: (allergen, selected) {
                        setModalState(() {
                          if (selected) {
                            selectedAllergies.add(allergen);
                          } else {
                            selectedAllergies.remove(allergen);
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: () async {
                          final updated = await _saveProfile(
                            profile: profile,
                            name: nameController.text.trim(),
                            email: emailController.text.trim(),
                            allergies: selectedAllergies.toList(),
                          );
                          if (!context.mounted || !updated) {
                            return;
                          }
                          Navigator.of(context).pop(true);
                        },
                        child: const Text('Сохранить'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    nameController.dispose();
    emailController.dispose();
    if (saved == true) {
      setState(() {});
    }
  }

  Widget _buildRegisterStepHeader({
    required int step,
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: Colors.lightBlueAccent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Шаг $step из 2',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(subtitle),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: step / 2,
                minHeight: 8,
                backgroundColor: Colors.white12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAllergenSelector({
    required Set<String> selected,
    required void Function(String allergen, bool selected) onToggle,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: kAllergens.map((allergen) {
        final isSelected = selected.contains(allergen);
        return FilterChip(
          selected: isSelected,
          showCheckmark: false,
          avatar: Icon(
            isSelected ? Icons.check_circle : Icons.circle_outlined,
            size: 18,
            color: isSelected ? Colors.lightBlueAccent : Colors.white54,
          ),
          selectedColor: Colors.blue.withValues(alpha: 0.25),
          label: Text(allergen),
          onSelected: (value) {
            onToggle(allergen, value);
          },
        );
      }).toList(),
    );
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  void _openAdminDemoScreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AdminDemoScreen(
          authProvider: widget.authProvider,
        ),
      ),
    );
  }

  String _allergiesLabel(List<String> allergies) {
    if (allergies.isEmpty) {
      return 'без аллергий';
    }
    return allergies.join(', ');
  }

  String? _memberRoleLabel(String role) {
    switch (role) {
      case 'parent':
        return 'Родитель';
      case 'child':
        return 'Ребенок';
      case 'pet':
        return 'Животное';
      default:
        return null;
    }
  }

  String? _validateRegisterEmail(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return 'Введите email';
    }
    if (!_emailPattern.hasMatch(text)) {
      return 'Введите корректный email';
    }
    return null;
  }

  String? _validateRegisterPassword(String? value) {
    final text = value ?? '';
    if (text.length < 8) {
      return 'Минимум 8 символов';
    }
    if (!_passwordUppercasePattern.hasMatch(text)) {
      return 'Добавьте заглавную букву';
    }
    if (!_passwordDigitPattern.hasMatch(text)) {
      return 'Добавьте цифру';
    }
    if (!_passwordSymbolPattern.hasMatch(text)) {
      return 'Добавьте спецсимвол';
    }
    return null;
  }

  String? _validateRegisterName(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) {
      return 'Введите имя';
    }
    if (!_namePattern.hasMatch(text)) {
      return 'Имя: только русские и латинские буквы';
    }
    return null;
  }

  bool _isDemoAdmin(UserProfile profile) {
    final normalizedName = profile.name.trim().toLowerCase();
    return normalizedName == 'admin' || normalizedName == 'админ';
  }

  void _scheduleDemoInvite(UserProfile profile, bool isAdmin) {
    if (!isAdmin || _demoInvitePreparedForUid == profile.uid) {
      return;
    }
    if (_demoInviteSchedulePending) {
      return;
    }
    _demoInviteSchedulePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _demoInviteSchedulePending = false;
      if (!mounted) {
        return;
      }
      _prepareDemoInvite(profile, isAdmin);
    });
  }

  Future<void> _prepareDemoInvite(UserProfile profile, bool isAdmin) async {
    if (_demoInvitePreparedForUid == profile.uid) {
      return;
    }
    _demoInvitePreparedForUid = profile.uid;
    try {
      await widget.firestoreService.ensureDemoInviteForUser(
        targetEmail: profile.email,
        isDemoUser: isAdmin,
        adminFamilyId: profile.familyId,
        adminUid: profile.uid,
        adminName: profile.name,
        adminEmail: profile.email,
        adminAllergies: profile.allergies,
      );
    } catch (_) {}
  }

  Widget _buildBottomFooter(bool isAdmin) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'сергееваод',
                style: TextStyle(color: Colors.white60),
              ),
              if (isAdmin) ...[
                const SizedBox(width: 6),
                TextButton(
                  onPressed: _openAdminDemoScreen,
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                    foregroundColor: Colors.white54,
                    textStyle: const TextStyle(fontSize: 12, height: 1.1),
                  ),
                  child: const Text('Тест'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminDemoScreen extends StatelessWidget {
  const _AdminDemoScreen({required this.authProvider});

  final AuthProvider authProvider;

  static const List<String> _resetDemoEmails = [
    '1@mail.ru',
    'admin@mail.ru',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Тесты'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Здесь имитируется сценарий: приложение было в фоне или экран выключен, '
              'сработал контроль срока годности, и система доставляет уведомление.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.white70,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () async {
                await FridgeAlertDispatcher.dispatchDemoPush();
              },
              icon: const Icon(Icons.send),
              label: const Text('Прислать уведомление'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                await authProvider.resetDemoAccounts(_resetDemoEmails);
                if (!context.mounted) {
                  return;
                }
                final onSimulator = !authProvider.isMockMode;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      onSimulator
                          ? 'Firestore сброшен, выход выполнен. '
                              'Если регистрация пишет «email уже занят», удалите '
                              '1@mail.ru и admin@mail.ru в Firebase Console → Authentication.'
                          : 'Тестовые аккаунты сброшены. Можно снова регистрировать '
                              '1@mail.ru и admin@mail.ru.',
                    ),
                  ),
                );
                if (context.mounted) {
                  Navigator.of(context).pop();
                }
              },
              icon: const Icon(Icons.restart_alt),
              label: const Text('Сбросить тестовые аккаунты'),
            ),
            const SizedBox(height: 12),
            Text(
              'Вызывается тот же путь, что и для реальных продуктов: сначала канал '
              'системных уведомлений (если доступен), затем «пуш» внутри приложения сверху.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.white54,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
