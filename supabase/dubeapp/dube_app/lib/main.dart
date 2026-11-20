import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/dube_app.dart';
import 'services/account_deletion_service.dart';
import 'services/auth_service.dart';
import 'services/notification_service.dart';
import 'services/offline_db_factory.dart';
import 'services/offline_transaction_store.dart';
import 'services/push_notification_service.dart';
import 'services/sync_service.dart';
import 'services/transaction_service.dart';
import 'screens/credit_dashboard.dart';
import 'screens/my_credits.dart';
import 'screens/notifications_screen.dart';
import 'screens/shop_search_screen.dart';

const String supabaseUrl = String.fromEnvironment(
  'SUPABASE_URL',
  defaultValue: 'https://kablxxusmcqavttlcrqr.supabase.co',
);
const String supabaseAnonKey = String.fromEnvironment(
  'SUPABASE_PUBLISHABLE_KEY',
  defaultValue: 'sb_publishable_bYvymXofUkXfVU9WOtvMgg_VPHfE2mU',
);

Future<void> main() async {
  final startup = Stopwatch()..start();
  debugPrint('[DUBE_STARTUP] main start');
  WidgetsFlutterBinding.ensureInitialized();
  debugPrint('[DUBE_STARTUP] binding ready: ${startup.elapsedMilliseconds}ms');

  final supabaseSw = Stopwatch()..start();
  try {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabaseAnonKey,
    );
  } catch (_) {
    // Allow app to start offline; auth/session flows handle missing network.
  }
  debugPrint('[DUBE_STARTUP] Supabase init: ${supabaseSw.elapsedMilliseconds}ms');

  final dbSw = Stopwatch()..start();
  await configureOfflineDatabase();
  final offlineStore = await OfflineTransactionStore().ensureOpened();
  debugPrint('[DUBE_STARTUP] SQLite opened: ${dbSw.elapsedMilliseconds}ms');

  final supabaseClient = Supabase.instance.client;
  final notificationService = NotificationService(supabaseClient);
  final syncService = SyncService(
    supabaseClient,
    offlineStore,
    notificationService: notificationService,
  );
  // Start sync in background to avoid blocking app startup.
  unawaited(syncService.start());

  runApp(DubeApp(
    offlineStore: offlineStore,
    syncService: syncService,
    notificationService: notificationService,
    pushService: PushNotificationService(),
  ));
  debugPrint('[DUBE_STARTUP] runApp called: ${startup.elapsedMilliseconds}ms');
}

typedef Translate = String Function(String key);

class DubeCreditCollectorApp extends StatefulWidget {
  const DubeCreditCollectorApp({
    super.key,
    required this.offlineStore,
    required this.syncService,
    required this.notificationService,
    required this.pushService,
  });

  final OfflineTransactionStore offlineStore;
  final SyncService syncService;
  final NotificationService notificationService;
  final PushNotificationService pushService;

  @override
  State<DubeCreditCollectorApp> createState() => _DubeCreditCollectorAppState();
}

class _DubeCreditCollectorAppState extends State<DubeCreditCollectorApp> {
  late final AuthService _authService;
  late final TransactionService _transactionService;
  late final NotificationService _notificationService;
  late final PushNotificationService _pushService;
  late final AccountDeletionService _accountDeletionService;
  Locale _locale = const Locale('en');
  ThemeMode _themeMode = ThemeMode.light;

  @override
  void initState() {
    super.initState();
    _authService = AuthService(Supabase.instance.client);
    _notificationService = widget.notificationService;
    _pushService = widget.pushService;
    _accountDeletionService = AccountDeletionService(
      Supabase.instance.client,
      offlineStore: widget.offlineStore,
    );
    _transactionService = TransactionService(
      Supabase.instance.client,
      offlineStore: widget.offlineStore,
      syncService: widget.syncService,
    );
    _listenToAuthChanges();
    _restoreSession();
  }

  bool get _isAmharic => _locale.languageCode == 'am';
  bool get _isDarkMode => _themeMode == ThemeMode.dark;

  void _toggleLanguage() {
    setState(() {
      _locale =
          _isAmharic ? const Locale('en') : const Locale('am');
    });
  }

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _isDarkMode ? ThemeMode.light : ThemeMode.dark;
    });
  }
  AppUser? _activeUser;
  bool _isLoadingSession = true;
  StreamSubscription<AuthState>? _authSubscription;

  String translate(String key) {
    return AppStrings.get(_locale.languageCode, key);
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  void _listenToAuthChanges() {
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange
        .listen((AuthState state) async {
      final event = state.event;
      final session = state.session;
      if (event == AuthChangeEvent.signedOut) {
        _pushService.detachUser();
        if (mounted) {
          setState(() {
            _activeUser = null;
            _isLoadingSession = false;
          });
        }
        return;
      }

      if (event == AuthChangeEvent.initialSession ||
          event == AuthChangeEvent.signedIn) {
        AppUser? user;
        try {
          user = await _authService.profileForUser(session?.user);
        } catch (_) {
          user = null;
        }
        if (mounted) _applyUser(user);
      }
    });
  }

  Future<void> _restoreSession() async {
    AppUser? user;
    try {
      user = await _authService.restoreSession();
    } catch (_) {
      user = null;
    }
    if (mounted) _applyUser(user);
  }

  void _applyUser(AppUser? user) {
    setState(() {
      _isLoadingSession = false;
      _activeUser = user;
    });
    if (user == null) {
      _pushService.detachUser();
    } else {
      _pushService.attachUser(user.id);
    }
  }

  void _handleAuthenticated(AppUser user) {
    _applyUser(user);
  }

  Future<void> _handleLogout() async {
    _pushService.detachUser();
    await _authService.signOut();
    if (mounted) {
      setState(() => _activeUser = null);
    }
  }

  Future<AppUser> _handleUpdateProfile(String fullName) async {
    final updated = await _authService.updateProfile(fullName: fullName);
    if (mounted) {
      setState(() => _activeUser = updated);
    }
    return updated;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: translate('appName'),
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1E7EDD)),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1E7EDD),
          brightness: Brightness.dark,
        ),
      ),
      themeMode: _themeMode,
      locale: _locale,
      home: _isLoadingSession
          ? const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            )
          : _activeUser == null
              ? AuthScreen(
                  translate: translate,
                  authService: _authService,
                  onAuthenticated: _handleAuthenticated,
                  onToggleLanguage: _toggleLanguage,
                  isAmharic: _isAmharic,
                  onToggleTheme: _toggleTheme,
                  isDarkMode: _isDarkMode,
                )
              : DashboardScreen(
                  user: _activeUser!,
                  onLogout: _handleLogout,
                  onProfileUpdated: _handleUpdateProfile,
                  translate: translate,
                  onToggleLanguage: _toggleLanguage,
                  isAmharic: _isAmharic,
                  transactionService: _transactionService,
                  notificationService: _notificationService,
                  syncService: widget.syncService,
                  accountDeletionService: _accountDeletionService,
                  onToggleTheme: _toggleTheme,
                  isDarkMode: _isDarkMode,
                ),
    );
  }
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.translate,
    required this.authService,
    required this.onAuthenticated,
    required this.onToggleLanguage,
    required this.isAmharic,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  final Translate translate;
  final AuthService authService;
  final ValueChanged<AppUser> onAuthenticated;
  final VoidCallback onToggleLanguage;
  final bool isAmharic;
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoginMode = true;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  AppRole _selectedRole = AppRole.customer;
  String? _animatedError;

  late final AnimationController _entranceController;
  late final AnimationController _shakeController;
  late final AnimationController _floatingController;
  late final AnimationController _buttonPressController;

  late final Animation<double> _cardSlideAnimation;
  late final Animation<double> _cardFadeAnimation;
  late final Animation<double> _cardScaleAnimation;
  late final Animation<double> _shakeAnimation;
  late final Animation<double> _buttonScaleAnimation;

  final FocusNode _nameFocus = FocusNode();
  final FocusNode _phoneFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();

  bool _nameFocused = false;
  bool _phoneFocused = false;
  bool _passwordFocused = false;

  @override
  void initState() {
    super.initState();

    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _floatingController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();

    _buttonPressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 150),
      lowerBound: 0.0,
      upperBound: 1.0,
    );

    _cardSlideAnimation = Tween<double>(begin: 40.0, end: 0.0).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.easeOutCubic),
    );

    _cardFadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.easeOut),
    );

    _cardScaleAnimation = Tween<double>(begin: 0.95, end: 1.0).animate(
      CurvedAnimation(parent: _entranceController, curve: Curves.easeOutCubic),
    );

    _shakeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.elasticOut),
    );

    _buttonScaleAnimation = Tween<double>(begin: 1.0, end: 0.95).animate(
      CurvedAnimation(parent: _buttonPressController, curve: Curves.easeInOut),
    );

    _nameFocus.addListener(
        () => setState(() => _nameFocused = _nameFocus.hasFocus));
    _phoneFocus.addListener(
        () => setState(() => _phoneFocused = _phoneFocus.hasFocus));
    _passwordFocus.addListener(
        () => setState(() => _passwordFocused = _passwordFocus.hasFocus));

    _entranceController.forward();
  }

  String _localize(String key, String fallback) {
    final value = widget.translate(key);
    return value == key ? fallback : value;
  }

  String? _validatePhone(String? value) {
    final input = (value ?? '').trim();
    if (input.isEmpty) {
      return _localize('invalidPhone', 'Enter your phone number');
    }
    if (input.contains('@')) {
      return _localize('invalidPhone',
          'Phone numbers only — enter your number, e.g. 09… or +251…');
    }
    if (!AuthService.isValidPhone(input)) {
      return _localize('invalidPhone', 'Enter a valid Ethiopian phone number');
    }
    return null;
  }

  void _showAnimatedError(String message) {
    setState(() => _animatedError = message);
    _shakeController.forward(from: 0.0);
    HapticFeedback.mediumImpact();
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _animatedError = null);
    });
  }

  void _toggleMode() {
    setState(() => _isLoginMode = !_isLoginMode);
    HapticFeedback.lightImpact();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      HapticFeedback.heavyImpact();
      return;
    }

    _buttonPressController
        .forward()
        .then((_) => _buttonPressController.reverse());
    setState(() => _isSubmitting = true);
    HapticFeedback.mediumImpact();

    final identifier = _phoneController.text.trim();
    final password = _passwordController.text.trim();

    try {
      final AppUser user;
      if (_isLoginMode) {
        user = await widget.authService.signIn(
          phone: identifier,
          password: password,
        );
      } else {
        user = await widget.authService.signUp(
          phone: identifier,
          password: password,
          fullName: _nameController.text.trim(),
          role: _selectedRole,
        );
      }

      if (!mounted) return;
      HapticFeedback.heavyImpact();
      widget.onAuthenticated(user);
    } on AuthException catch (error) {
      if (!mounted) return;
      _showAnimatedError(friendlyAuthMessage(error));
    } catch (error) {
      if (!mounted) return;
      _showAnimatedError(
        _localize('errorGeneric', 'Something went wrong. Please try again.'),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  void dispose() {
    _entranceController.dispose();
    _shakeController.dispose();
    _floatingController.dispose();
    _buttonPressController.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _passwordFocus.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 700;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Stack(
        children: [
          AnimatedBuilder(
            animation: _floatingController,
            builder: (context, child) {
              return Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color.lerp(const Color(0xFF0A3A6B),
                          const Color(0xFF0F4C81), _floatingController.value)!,
                      Color.lerp(const Color(0xFF1565C0),
                          const Color(0xFF1E7EDD), _floatingController.value)!,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: CustomPaint(
                  painter: _FloatingBubblesPainter(
                    animation: _floatingController,
                  ),
                ),
              );
            },
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: AnimatedBuilder(
                  animation: Listenable.merge(
                      [_entranceController, _shakeController]),
                  builder: (context, child) {
                    final shakeOffset = math.sin(
                            _shakeAnimation.value * math.pi * 4) *
                        6 *
                        (1.0 - _shakeAnimation.value);
                    return Transform.translate(
                      offset: Offset(
                          shakeOffset, _cardSlideAnimation.value),
                      child: Opacity(
                        opacity: _cardFadeAnimation.value,
                        child: Transform.scale(
                          scale: _cardScaleAnimation.value,
                          child: Card(
                            elevation: 8,
                            shadowColor: Colors.black26,
                            shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(24)),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                  horizontal: isWide ? 32 : 20,
                                  vertical: 28),
                              child: Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    _buildBranding(scheme),
                                    const SizedBox(height: 8),
                                    AnimatedSwitcher(
                                      duration: const Duration(
                                          milliseconds: 300),
                                      child: Text(
                                        _isLoginMode
                                            ? _localize(
                                                'signIn', 'Sign in')
                                            : _localize(
                                                'createAccount',
                                                'Create account'),
                                        key: ValueKey(
                                            _isLoginMode),
                                        style: const TextStyle(
                                            fontSize: 28,
                                            fontWeight:
                                                FontWeight.bold),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    AnimatedSwitcher(
                                      duration: const Duration(
                                          milliseconds: 300),
                                      child: Text(
                                        _isLoginMode
                                            ? _localize(
                                                'loginSubtitle',
                                                'Access your account and continue managing credits.')
                                            : _localize(
                                                'registerSubtitle',
                                                'Create a secure account to keep your profile organized.'),
                                        key: ValueKey(
                                            _isLoginMode),
                                        style: TextStyle(
                                            color: Colors
                                                .grey.shade700,
                                            fontSize: 15),
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    AnimatedSize(
                                      duration: const Duration(
                                          milliseconds: 350),
                                      curve: Curves.easeInOut,
                                      child: AnimatedOpacity(
                                        opacity: _isLoginMode
                                            ? 0.0
                                            : 1.0,
                                        duration:
                                            const Duration(
                                                milliseconds:
                                                    300),
                                        child: _isLoginMode
                                            ? const SizedBox
                                                .shrink()
                                            : Column(
                                                children: [
                                                  _buildAnimatedField(
                                                    controller:
                                                        _nameController,
                                                    focusNode:
                                                        _nameFocus,
                                                    isFocused:
                                                        _nameFocused,
                                                    label: _localize(
                                                        'fullName',
                                                        'Full name'),
                                                    icon: Icons
                                                        .person_outline,
                                                    textInputAction:
                                                        TextInputAction
                                                            .next,
                                                    autofillHints: const [
                                                      AutofillHints
                                                          .name
                                                    ],
                                                    validator:
                                                        (value) {
                                                      if (value ==
                                                              null ||
                                                          value
                                                              .trim()
                                                              .isEmpty) {
                                                        return _localize(
                                                            'fullNameRequired',
                                                            'Enter your full name');
                                                      }
                                                      return null;
                                                    },
                                                  ),
                                                  const SizedBox(
                                                      height: 16),
                                                ],
                                              ),
                                      ),
                                    ),
                                    _buildAnimatedField(
                                      controller: _phoneController,
                                      focusNode: _phoneFocus,
                                      isFocused: _phoneFocused,
                                      label: _localize(
                                          'phoneNumber',
                                          'Phone number'),
                                      icon: Icons.phone_outlined,
                                      keyboardType:
                                          TextInputType.phone,
                                      textInputAction:
                                          TextInputAction.next,
                                      autofillHints: const [
                                        AutofillHints.telephoneNumber
                                      ],
                                      validator: _validatePhone,
                                    ),
                                    const SizedBox(height: 16),
                                    _buildAnimatedField(
                                      controller:
                                          _passwordController,
                                      focusNode:
                                          _passwordFocus,
                                      isFocused:
                                          _passwordFocused,
                                      label: _localize(
                                          'password',
                                          'Password'),
                                      icon: Icons
                                          .lock_outline,
                                      obscureText:
                                          _obscurePassword,
                                      textInputAction:
                                          TextInputAction
                                              .done,
                                      autofillHints: [
                                        _isLoginMode
                                            ? AutofillHints
                                                .password
                                            : AutofillHints
                                                .newPassword,
                                      ],
                                      suffixIcon:
                                          IconButton(
                                        icon: Icon(
                                          _obscurePassword
                                              ? Icons
                                                  .visibility_off_outlined
                                              : Icons
                                                  .visibility_outlined,
                                          size: 20,
                                        ),
                                        onPressed: () =>
                                            setState(() =>
                                                _obscurePassword =
                                                    !_obscurePassword),
                                      ),
                                      onFieldSubmitted:
                                          (_) {
                                        if (!_isSubmitting) {
                                          _submit();
                                        }
                                      },
                                      validator: (value) {
                                        if (value ==
                                                null ||
                                            value
                                                .trim()
                                                .isEmpty) {
                                          return _localize(
                                              'passwordRequired',
                                              'Enter your password');
                                        }
                                        if (!_isLoginMode &&
                                            value
                                                    .trim()
                                                    .length <
                                                6) {
                                          return _localize(
                                              'passwordLength',
                                              'Password must be at least 6 characters');
                                        }
                                        return null;
                                      },
                                    ),
                                    AnimatedSize(
                                      duration:
                                          const Duration(
                                              milliseconds:
                                                  350),
                                      curve:
                                          Curves.easeInOut,
                                      child:
                                          AnimatedOpacity(
                                        opacity:
                                            _isLoginMode
                                                ? 0.0
                                                : 1.0,
                                        duration:
                                            const Duration(
                                                milliseconds:
                                                    300),
                                        child: _isLoginMode
                                            ? const SizedBox
                                                .shrink()
                                            : Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment
                                                        .start,
                                                children: [
                                                  const SizedBox(
                                                      height:
                                                          20),
                                                  Text(
                                                    _localize(
                                                        'rolePrompt',
                                                        'Register as a Customer or a Shopper'),
                                                    style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600),
                                                  ),
                                                  const SizedBox(
                                                      height:
                                                          12),
                                                  _buildRoleSelector(),
                                                ],
                                              ),
                                      ),
                                    ),
                                    const SizedBox(
                                        height: 16),
                                    _buildAnimatedError(),
                                    const SizedBox(
                                        height: 12),
                                    _buildSubmitButton(
                                        scheme),
                                    const SizedBox(
                                        height: 12),
                                    Center(
                                      child: TextButton(
                                        onPressed:
                                            _isSubmitting
                                                ? null
                                                : _toggleMode,
                                        child:
                                            AnimatedSwitcher(
                                          duration:
                                              const Duration(
                                                  milliseconds:
                                                      300),
                                          child: Text(
                                            _isLoginMode
                                                ? _localize(
                                                    'createAccount',
                                                    'Create account')
                                                : _localize(
                                                    'backToLogin',
                                                    'Back to sign in'),
                                            key: ValueKey(
                                                _isLoginMode),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          Positioned(
            top: 16,
            right: 16,
            child: SafeArea(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ThemeToggleButton(
                    isDarkMode: widget.isDarkMode,
                    onPressed: widget.onToggleTheme,
                  ),
                  const SizedBox(width: 8),
                  LanguageToggleButton(
                    isAmharic: widget.isAmharic,
                    onPressed: widget.onToggleLanguage,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBranding(ColorScheme scheme) {
    return Center(
      child: Container(
        width: 72,
        height: 72,
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [scheme.primary, scheme.primaryContainer],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: scheme.primary.withValues(alpha: 0.3),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: const Icon(
          Icons.account_balance_wallet_outlined,
          color: Colors.white,
          size: 36,
        ),
      ),
    );
  }

  Widget _buildAnimatedField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required bool isFocused,
    required String label,
    required IconData icon,
    TextInputType? keyboardType,
    TextInputAction? textInputAction,
    List<String>? autofillHints,
    bool obscureText = false,
    Widget? suffixIcon,
    String? Function(String?)? validator,
    void Function(String)? onFieldSubmitted,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      transform: isFocused
          ? (Matrix4.diagonal3Values(1.02, 1.02, 1.0))
          : Matrix4.identity(),
      transformAlignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: isFocused
            ? [
                BoxShadow(
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.15),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ]
            : [],
      ),
      child: TextFormField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: keyboardType,
        textInputAction: textInputAction,
        autofillHints: autofillHints,
        obscureText: obscureText,
        onFieldSubmitted: onFieldSubmitted,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
          suffixIcon: suffixIcon,
          filled: true,
          fillColor: isFocused
              ? Theme.of(context)
                  .colorScheme
                  .primary
                  .withValues(alpha: 0.04)
              : Theme.of(context)
                  .colorScheme
                  .surfaceContainerHighest
                  .withValues(alpha: 0.3),
        ),
        validator: validator,
      ),
    );
  }

  Widget _buildRoleSelector() {
    return Row(
      children: [
        Expanded(
          child: _buildRoleButton(
            label: _localize('roleCustomer', 'Customer'),
            icon: Icons.person_outline,
            isSelected: _selectedRole == AppRole.customer,
            onTap: () {
              setState(
                  () => _selectedRole = AppRole.customer);
              HapticFeedback.selectionClick();
            },
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildRoleButton(
            label: _localize('roleShopper', 'Shopper'),
            icon: Icons.store_outlined,
            isSelected: _selectedRole == AppRole.shopper,
            onTap: () {
              setState(
                  () => _selectedRole = AppRole.shopper);
              HapticFeedback.selectionClick();
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRoleButton({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: isSelected
              ? scheme.primary
              : scheme.surfaceContainerHighest
                  .withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? scheme.primary
                : scheme.outlineVariant,
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: scheme.primary
                        .withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ]
              : [],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              color: isSelected
                  ? scheme.onPrimary
                  : scheme.onSurfaceVariant,
              size: 20,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                color: isSelected
                    ? scheme.onPrimary
                    : scheme.onSurfaceVariant,
                fontWeight: isSelected
                    ? FontWeight.w600
                    : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnimatedError() {
    return AnimatedSize(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      child: AnimatedOpacity(
        opacity: _animatedError != null ? 1.0 : 0.0,
        duration: const Duration(milliseconds: 200),
        child: _animatedError == null
            ? const SizedBox.shrink()
            : Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 12),
                margin: const EdgeInsets.only(bottom: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .errorContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Theme.of(context)
                        .colorScheme
                        .error
                        .withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      color: Theme.of(context)
                          .colorScheme
                          .error,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _animatedError!,
                        style: TextStyle(
                          color: Theme.of(context)
                              .colorScheme
                              .onErrorContainer,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildSubmitButton(ColorScheme scheme) {
    return AnimatedBuilder(
      animation: _buttonScaleAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _buttonScaleAnimation.value,
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed:
                  _isSubmitting ? null : _submit,
              icon: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white),
                    )
                  : AnimatedSwitcher(
                      duration: const Duration(
                          milliseconds: 200),
                      child: Icon(
                        _isLoginMode
                            ? Icons.login
                            : Icons.person_add_alt_1,
                        key: ValueKey(_isLoginMode),
                      ),
                    ),
              label: AnimatedSwitcher(
                duration:
                    const Duration(milliseconds: 200),
                child: Text(
                  _isLoginMode
                      ? _localize('signIn', 'Sign in')
                      : _localize('createAccount',
                          'Create account'),
                  key: ValueKey(_isLoginMode),
                ),
              ),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                    vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(14)),
                elevation:
                    _isSubmitting ? 0 : 2,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _FloatingBubblesPainter extends CustomPainter {
  _FloatingBubblesPainter({required this.animation});

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    final random = math.Random(42);

    for (int i = 0; i < 8; i++) {
      final baseX = random.nextDouble() * size.width;
      final baseY = random.nextDouble() * size.height;
      final radius = 20.0 + random.nextDouble() * 40.0;
      final speed = 0.3 + random.nextDouble() * 0.7;

      final offsetX =
          math.sin(animation.value * 2 * math.pi * speed + i) * 30;
      final offsetY =
          math.cos(animation.value * 2 * math.pi * speed + i * 0.5) *
              20;

      paint.color = Colors.white.withValues(
        alpha: 0.03 + (i % 3) * 0.01,
      );

      canvas.drawCircle(
        Offset(baseX + offsetX, baseY + offsetY),
        radius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_FloatingBubblesPainter oldDelegate) => true;
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.user,
    required this.onLogout,
    required this.onProfileUpdated,
    required this.translate,
    required this.onToggleLanguage,
    required this.isAmharic,
    required this.transactionService,
    required this.notificationService,
    required this.syncService,
    required this.accountDeletionService,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  final AppUser user;
  final Future<void> Function() onLogout;
  final Future<AppUser> Function(String fullName) onProfileUpdated;
  final Translate translate;
  final VoidCallback onToggleLanguage;
  final bool isAmharic;
  final TransactionService transactionService;
  final NotificationService notificationService;
  final SyncService syncService;
  final AccountDeletionService accountDeletionService;
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = widget.user.isShopper
        ? [
            CreditDashboard(
              user: widget.user,
              translate: widget.translate,
              transactionService: widget.transactionService,
              notificationService: widget.notificationService,
              syncService: widget.syncService,
            ),
            ProfileView(
              user: widget.user,
              onLogout: widget.onLogout,
              onProfileUpdated: widget.onProfileUpdated,
              accountDeletionService: widget.accountDeletionService,
              translate: widget.translate,
            ),
          ]
        : [
            MyCreditsScreen(
              user: widget.user,
              translate: widget.translate,
              transactionService: widget.transactionService,
            ),
            ProfileView(
              user: widget.user,
              onLogout: widget.onLogout,
              onProfileUpdated: widget.onProfileUpdated,
              accountDeletionService: widget.accountDeletionService,
              translate: widget.translate,
            ),
          ];

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        actions: [
          if (!widget.user.isShopper)
            IconButton(
              icon: const Icon(Icons.notifications_outlined),
              tooltip: widget.translate('notifications'),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => NotificationsScreen(
                      user: widget.user,
                      translate: widget.translate,
                      notificationService: widget.notificationService,
                    ),
                  ),
                );
              },
            ),
          if (widget.user.isShopper)
            IconButton(
              icon: const Icon(Icons.search),
              tooltip: widget.translate('searchCustomers'),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ShopSearchScreen(
                      transactionService: widget.transactionService,
                      userId: widget.user.id,
                      translate: widget.translate,
                      notificationService: widget.notificationService,
                      syncService: widget.syncService,
                    ),
                  ),
                );
              },
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ThemeToggleButton(
                    isDarkMode: widget.isDarkMode,
                    onPressed: widget.onToggleTheme,
                  ),
                  const SizedBox(width: 8),
                  LanguageToggleButton(
                    isAmharic: widget.isAmharic,
                    onPressed: widget.onToggleLanguage,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(child: pages[_selectedIndex]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) => setState(() => _selectedIndex = index),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard),
            label: widget.translate('dashboard'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person),
            label: widget.translate('profile'),
          ),
        ],
      ),
    );
  }
}

class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({
    super.key,
    required this.isDarkMode,
    required this.onPressed,
  });

  final bool isDarkMode;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Icon(
            isDarkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class LanguageToggleButton extends StatelessWidget {
  const LanguageToggleButton({
    super.key,
    required this.isAmharic,
    required this.onPressed,
  });

  final bool isAmharic;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.translate,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                isAmharic ? 'EN' : 'AM',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditNameDialog extends StatefulWidget {
  const _EditNameDialog({
    required this.initialName,
    required this.title,
    required this.label,
    required this.cancelLabel,
    required this.saveLabel,
  });

  final String initialName;
  final String title;
  final String label;
  final String cancelLabel;
  final String saveLabel;

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: InputDecoration(labelText: widget.label),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(widget.saveLabel),
        ),
      ],
    );
  }
}

class ProfileView extends StatefulWidget {
  const ProfileView({
    super.key,
    required this.user,
    required this.onLogout,
    required this.onProfileUpdated,
    required this.accountDeletionService,
    required this.translate,
  });

  final AppUser user;
  final Future<void> Function() onLogout;
  final Future<AppUser> Function(String fullName) onProfileUpdated;
  final AccountDeletionService accountDeletionService;
  final Translate translate;

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  bool _isUpdating = false;
  bool _isDeleting = false;

  String _localize(String key, String fallback) {
    final value = widget.translate(key);
    return value == key ? fallback : value;
  }

  String get _initials {
    final name = widget.user.fullName.trim();
    if (name.isEmpty) return '?';
    final parts = name.split(RegExp(r'\s+'));
    if (parts.length > 1) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    return name[0].toUpperCase();
  }

  Future<void> _editName() async {
    final result = await showDialog<String>(
      context: context,
      builder: (context) => _EditNameDialog(
        initialName: widget.user.fullName,
        title: _localize('editName', 'Edit name'),
        label: _localize('fullName', 'Full name'),
        cancelLabel: _localize('cancel', 'Cancel'),
        saveLabel: _localize('save', 'Save'),
      ),
    );

    final name = result?.trim();
    if (name == null ||
        name.isEmpty ||
        name == widget.user.fullName.trim()) {
      return;
    }

    setState(() => _isUpdating = true);
    try {
      await widget.onProfileUpdated(name);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(_localize('profileUpdated', 'Profile updated')),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _localize(
                'profileUpdateFailed',
                'Could not update your profile. Try again.',
              ),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _isUpdating = false);
    }
  }

  Future<void> _showDeleteAccountFlow() async {
    if (_isDeleting) return;

    final warned = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(_localize('accountDeletion', 'Account Deletion')),
        content: Text(
          _localize(
            'deleteAccountWarning',
            'This permanently deletes your account and cannot be undone. '
            'Your financial records will be preserved for shop owner '
            'accounting.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(_localize('deleteAccountCancel', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              _localize(
                'deleteAccountConfirm',
                'I understand, delete my account',
              ),
            ),
          ),
        ],
      ),
    );
    if (warned != true || !mounted) return;

    final password = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _DeletePasswordDialog(
        title: _localize('deleteAccountPasswordTitle', 'Confirm your password'),
        prompt: _localize(
          'deleteAccountPasswordPrompt',
          'Enter your password to permanently delete your account. '
          'This cannot be undone.',
        ),
        label: _localize('deleteAccountPasswordLabel', 'Password'),
        cancelLabel: _localize('deleteAccountCancel', 'Cancel'),
        confirmLabel: _localize(
          'deleteAccountConfirm',
          'I understand, delete my account',
        ),
      ),
    );
    if (password == null || !mounted) return;

    setState(() => _isDeleting = true);
    try {
      await widget.accountDeletionService
          .deleteCurrentUserAccount(password: password);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(_localize('accountDeleted', 'Account deleted')),
          ),
        );
      await widget.onLogout();
    } on AccountDeletionException catch (e) {
      if (!mounted) return;
      final message = _deletionErrorMessage(e);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(message), backgroundColor: Colors.red),
        );
      setState(() => _isDeleting = false);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _localize(
                'accountDeleteFailed',
                'Could not delete account. Please try again.',
              ),
            ),
            backgroundColor: Colors.red,
          ),
        );
      setState(() => _isDeleting = false);
    }
  }

  String _deletionErrorMessage(AccountDeletionException e) {
    switch (e.code) {
      case 'PENDING_SYNC':
        return _localize(
          'accountDeletePendingSync',
          'You have unsynchronized transactions. Sync them before deleting '
          'your account.',
        );
      case 'NOT_AUTHENTICATED':
        return _localize(
          'accountDeleteNotAuthenticated',
          'Not authenticated. Cannot delete account.',
        );
      case 'OFFLINE':
        return _localize(
          'deleteAccountOffline',
          'You are offline. Connect to the internet and try again.',
        );
      case 'REAUTH_FAILED':
        return _localize(
          'deleteAccountWrongPassword',
          'Incorrect password. Try again.',
        );
      default:
        return e.message;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      child: Text(
                        _initials,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.user.fullName,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            AuthService.formatPhoneForDisplay(
                              widget.user.phone,
                            ),
                            style: TextStyle(color: Colors.grey.shade700),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: _localize('editProfile', 'Edit profile'),
                      onPressed: _isUpdating ? null : _editName,
                      icon: _isUpdating
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.edit_outlined),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.lock_outline,
                      size: 16,
                      color: Colors.grey.shade600,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _localize(
                          'phoneLinkedNote',
                          'Your phone number links your credit history and '
                          'cannot be changed.',
                        ),
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 6,
                  ),
                  child: Text(
                    _localize(
                      'accountInformation',
                      'Account information',
                    ),
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                  ),
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: const Icon(Icons.assignment_ind_outlined),
                  title: Text(_localize('accountType', 'Account type')),
                  subtitle: Text(
                    widget.user.isShopper
                        ? _localize('roleShopper', 'Shopper')
                        : _localize('roleCustomer', 'Customer'),
                  ),
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: const Icon(Icons.phone_outlined),
                  title: Text(_localize('phoneNumber', 'Phone number')),
                  subtitle: Text(
                    AuthService.formatPhoneForDisplay(widget.user.phone),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () async {
              await widget.onLogout();
            },
            icon: const Icon(Icons.logout),
            label: Text(_localize('logOut', 'Log Out')),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: Colors.redAccent,
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _isDeleting ? null : _showDeleteAccountFlow,
            icon: _isDeleting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.delete_forever),
            label: Text(_localize('deleteAccount', 'Delete Account')),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              foregroundColor: Colors.red.shade700,
              side: BorderSide(color: Colors.red.shade400),
            ),
          ),
        ),
      ],
    );
  }
}

class _DeletePasswordDialog extends StatefulWidget {
  const _DeletePasswordDialog({
    required this.title,
    required this.prompt,
    required this.label,
    required this.cancelLabel,
    required this.confirmLabel,
  });

  final String title;
  final String prompt;
  final String label;
  final String cancelLabel;
  final String confirmLabel;

  @override
  State<_DeletePasswordDialog> createState() => _DeletePasswordDialogState();
}

class _DeletePasswordDialogState extends State<_DeletePasswordDialog> {
  final _controller = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.prompt),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            obscureText: _obscure,
            autofocus: true,
            decoration: InputDecoration(
              labelText: widget.label,
              prefixIcon: const Icon(Icons.lock_outline),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscure ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) {
                Navigator.of(context).pop(value.trim());
              }
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () {
            final value = _controller.text.trim();
            if (value.isEmpty) return;
            Navigator.of(context).pop(value);
          },
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

class AppStrings {
  static const Map<String, Map<String, String>> values = {
    'en': {
      'appName': 'Dube Credit Collector',
      'signIn': 'Sign in',
      'createAccount': 'Create account',
      'backToLogin': 'Back to sign in',
      'forgotPassword': 'Forgot password?',
      'loginSubtitle': 'Access your account and continue managing credits.',
      'registerSubtitle': 'Create a secure account to keep your profile organized.',
      'fullName': 'Full name',
      'phoneNumber': 'Phone number',
      'password': 'Password',
      'fullNameRequired': 'Enter your full name',
      'phoneRequired': 'Enter your phone number',
      'invalidPhone': 'Enter a valid phone number',
      'passwordRequired': 'Enter your password',
      'passwordLength': 'Password must be at least 6 characters',
      'rolePrompt': 'Register as a Customer or a Shopper',
      'roleCustomer': 'Customer',
      'roleShopper': 'Shopper',
      'dashboard': 'Dashboard',
      'profile': 'Profile',
      'accountType': 'Account type',
      'logOut': 'Log Out',
      'welcomeBack': 'Welcome back, {name}',
      'creditIntro':
          'Collect credit professionally. Enter customer details, add the amount, and track due dates instantly.',
      'customers': 'Customers',
      'customersCountSub': '{count} customers',
      'totalCustomersOwe': 'Total customers owe',
      'customersTitle': 'Customers',
      'dueThisMonth': 'Due this month',
      'totalCredit': 'Total Credit',
      'recentEntries': 'Recent entries',
      'searchCustomers': 'Search customers',
      'searchHint': 'Search customers by name or phone',
      'noResults': 'No customers found',
      'totalYouOwe': 'Total you owe',
      'unpaid': 'Unpaid',
      'paid': 'Paid',
      'paymentReceived': 'Payment received: {store}',
      'newCreditAdded': 'New credit from {store}',
      'markAsPaid': 'Mark as paid',
      'markUnpaid': 'Mark unpaid',
      'addCustomerCredit': 'Add a credit sale',
      'customerName': 'Customer name',
      'customerNameRequired': 'Enter a customer name',
      'item': 'Item',
      'itemHint': 'e.g. Sugar, Flour',
      'itemRequired': 'Enter the product',
      'creditAmount': 'Credit amount',
      'invalidAmount': 'Enter a valid price',
      'dueDate': 'Due date',
      'addCredit': 'Add sale',
      'dueDateMarked': 'Due date marked',
      'selectDueDate': 'Select due date',
      'dueOn': 'Due {date}',
      'noEntries': 'No credit entries yet',
      'noEntriesSubtitle':
          'Add the first customer and use the calendar to track due dates.',
      'saveFailed': 'Could not save the sale. Please try again.',
      'creditsCount': '{count} credits',
      'customerDetails': 'Customer details',
      'creditHistory': 'Sale history',
      'noCredits': 'No sales for this customer yet',
      'addedOn': 'Added on {date}',
      'overdue': 'Overdue',
      'errorGeneric': 'Something went wrong. Please try again.',
      'recentSales': 'Recent sales',
      'noSales': 'No sales recorded yet',
      'noSalesSubtitle':
          'Record the first credit sale and it will appear here.',
      'noShop': 'No shop linked to this account',
      'noShopSubtitle':
          'Register a new account as a Shopper to create a shop, or contact support.',
      'edit': 'Edit',
      'editTransaction': 'Edit sale',
      'productName': 'Product',
      'quantity': 'Quantity',
      'unitPrice': 'Unit price',
      'totalPrice': 'Total',
      'notes': 'Notes (optional)',
      'outstanding': 'Outstanding',
      'saleLine': '{qty} x {price}',
      'salesCount': '{count} sales',
      'save': 'Save',
      'unlinked': 'Unregistered',
      'none': 'None',
      'invalidQuantity': 'Enter a valid quantity',
      'syncStatusSynced': 'Synced',
      'syncStatusPending': 'Waiting for internet',
      'syncStatusSyncing': 'Syncing...',
      'syncStatusFailed': 'Failed',
      'waitingToSync': '{count} waiting to sync',
      'retryAll': 'Retry all',
      'retrySync': 'Retry sync',
      'offlineRetryMessage':
          'You are offline. Reconnect to sync pending sales.',
      'syncFailedMessage':
          'Could not sync this sale. Please try again.',
      'syncedMessage': 'Sale synced',
      'deleteCustomer': 'Delete customer',
      'deleteCustomerConfirm':
          'Delete this customer and all their credit sales? This cannot be undone.',
      'customerDeleted': 'Customer deleted',
      'notifications': 'Notifications',
      'markAllRead': 'Mark all as read',
      'newCreditTitle': 'New credit — {shop}',
      'paymentReceivedTitle': 'Payment received — {shop}',
      'noNotifications': 'No notifications yet',
      'noNotificationsSubtitle':
          'New credits and payments will show up here.',
      'receivePayment': 'Receive payment',
      'recordPayment': 'Record payment',
      'paymentAmount': 'Amount',
      'paymentExceedsOutstanding':
          'Payment cannot exceed the outstanding balance',
      'cash': 'Cash',
      'other': 'Other',
      'paymentHistory': 'Payments',
      'paymentTotal': 'Paid {amount}',
      'noPayments': 'No payments recorded yet',
      'paymentSynced': 'Payment synced',
      'paymentSyncFailed': 'Could not sync this payment. Please try again.',
      'yourBalance': 'Your balance',
      'creditTotal': 'Credit',
      'paidTotal': 'Paid',
      'payment': 'Payment',
      'ledger': 'Ledger',
      'balance': 'Balance',
      'filterAll': 'All',
      'filterCredit': 'Credit',
      'filterPayments': 'Payments',
      'history': 'History',
      'totalPayments': 'Total payments',
      'noHistory': 'No entries yet',
      'editProfile': 'Edit profile',
      'editName': 'Edit name',
      'phoneLinkedNote':
          'Your phone number links your credit history and cannot be changed.',
      'accountInformation': 'Account information',
      'profileUpdated': 'Profile updated',
      'profileUpdateFailed': 'Could not update your profile. Try again.',
      'cancel': 'Cancel',
      'noCreditOrPaymentHistory': 'No credit or payment history yet.',
      'credit': 'Credit',
      'shopName': 'Shop',
      'receipt': 'Receipt',
      'viewReceipt': 'View receipt',
      'shareReceipt': 'Share receipt',
      'copyReceipt': 'Copy receipt',
      'receiptCopied': 'Receipt copied',
      'receiptShareFailed': 'Could not share the receipt. Try again.',
      'pendingSynchronization': 'Pending synchronization',
      'dateTime': 'Date/Time',
      'transactionType': 'Transaction type',
      'paymentMethodLabel': 'Payment method',
      'reference': 'Reference',
      'remainingBalance': 'Remaining balance',
      'qtyLabel': 'Qty',
      'viewReports': 'View reports',
      'reportsTitle': 'Reports',
      'todayCredit': 'Today\'s credit',
      'todayPayments': 'Today\'s payments',
      'customersOwing': 'Customers owing',
      'recentPayments': 'Recent payments',
      'paymentFor': 'Payment · {date}',
      'today': 'Today',
      'last7Days': 'Last 7 days',
      'thisMonth': 'This month',
      'creditSales': 'Credit sales',
      'paymentsReceived': 'Payments',
      'paymentsCount': '{count} payments',
      'outstandingLabel': 'Outstanding credit',
      'allTime': 'All time',
      'customersOwingSub': 'with a balance',
      'pendingInPeriod':
          '{count} entries in this period are still waiting to sync.',
      'retry': 'Retry',
      'search': 'Search',
      'products': 'Products',
      'transactions': 'Transactions',
      'searchCustomersHint': 'Search customers, products, or sales',
      'clear': 'Clear',
      'fromDate': 'From',
      'toDate': 'To',
      'clearDate': 'Clear dates',
      'results': 'Results',
      'searchFailed': 'Search failed. Try again.',
      'noSearchResults': 'No results found',
      'matchedSales': '{count} matching sales',
      'customerNotFound': 'Customer not found.',
      'settings': 'Settings',
      'deleteAccount': 'Delete Account',
      'deleteAccountWarning':
          'This permanently deletes your account and cannot be undone. '
          'Your financial records will be preserved for shop owner accounting.',
      'deleteAccountConfirm': 'I understand, delete my account',
      'deleteAccountCancel': 'Cancel',
      'accountDeletion': 'Account Deletion',
      'deletingAccount': 'Deleting account...',
      'accountDeleted': 'Account deleted',
      'accountDeleteFailed': 'Could not delete account. Please try again.',
      'accountDeleteNotAuthenticated': 'Not authenticated. Cannot delete account.',
      'accountDeletePendingSync':
          'You have unsynchronized transactions. '
          'Sync them before deleting your account.',
      'deleteAccountPasswordTitle': 'Confirm your password',
      'deleteAccountPasswordPrompt':
          'Enter your password to permanently delete your account. '
          'This cannot be undone.',
      'deleteAccountPasswordLabel': 'Password',
      'deleteAccountOffline': 'You are offline. Connect to the internet and try again.',
      'deleteAccountWrongPassword': 'Incorrect password. Try again.',
    },
    'am': {
      'appName': 'ዱቤ ብድር ሰብሳቢ',
      'signIn': 'ግባ',
      'createAccount': 'መለያ ፍጠር',
      'backToLogin': 'ወደ መግቢያ ተመለስ',
      'forgotPassword': 'የይለፍ ቃል ረስተሃл?',
      'loginSubtitle': 'መለያህን ይክፈቱ እና እዳዎችህን ይቀጥሉ።',
      'registerSubtitle': 'ደህንነቱ የተጠበቀ መለያ ይፍጠሩ ፣ መገለጫዎትን ይያዙ።',
      'fullName': 'ሙሉ ስም',
      'phoneNumber': 'ስልክ ቁጥር',
      'password': 'የይለፍ ቃል',
      'fullNameRequired': 'ሙሉ ስምዎን ያስገቡ',
      'phoneRequired': 'ስልክ ቁጥርዎን ያስገቡ',
      'invalidPhone': 'ትክክለኛ የስልክ ቁጥር ያስገቡ',
      'passwordRequired': 'የይለፍ ቃል ያስገቡ',
      'passwordLength': 'የይለፍ ቃል ቢያንስ 6 ቁምፊ መሆን አለበት',
      'rolePrompt': 'እንደ ደንበኛ ወይም ሻጭ ይመዝገቡ',
      'roleCustomer': 'ደንበኛ',
      'roleShopper': 'ሻጭ',
      'dashboard': 'ዳሽቦርድ',
      'profile': 'መገለጫ',
      'accountType': 'የመለያ አይነት',
      'logOut': 'ውጣ',
      'welcomeBack': 'እንኳን ደህና መጣህ ፣ {name}',
      'creditIntro':
          'ብድርን በሙያዊ መልኩ ይሰብስቡ ። የደንበኛ ዝርዝር ያስገቡ ፣ መጠኑን ይጨምሩ እና የመክፈያ ቀኖችን ወዲያውኑ ይከታተሉ ።',
      'customers': 'ደንበኞች',
      'customersCountSub': '{count} ደንበኞች',
      'totalCustomersOwe': 'ደንበኞች የሚከፍሉት አጠቃላይ',
      'customersTitle': 'ደንበኞች',
      'dueThisMonth': 'በዚህ ወር የሚከፈል',
      'totalCredit': 'አጠቃላይ ብድር',
      'recentEntries': 'የቅርብ ጊዜ መዝገቦች',
      'searchCustomers': 'ደንበኞችን ይፈልጉ',
      'searchHint': 'በስም ወይም በስልክ ቁጥር ደንበኞችን ይፈልጉ',
      'noResults': 'ምንም ደንበኛ አልተገኘም',
      'totalYouOwe': 'በአጠቃላይ የሚከፍሉት',
      'unpaid': 'ያልተከፈለ',
      'paid': 'የተከፈለ',
      'paymentReceived': 'ክፍያ ተቀብሏል: {store}',
      'newCreditAdded': 'ከ{store} አዲስ ብድር',
      'markAsPaid': 'እንደተከፈለ ምልክት ያድርጉ',
      'markUnpaid': 'እንዳልተከፈለ ምልክት ያድርጉ',
      'addCustomerCredit': 'የብድር ሽያጭ ይጨምሩ',
      'customerName': 'የደንበኛ ስም',
      'customerNameRequired': 'የደንበኛ ስም ያስገቡ',
      'item': 'እቃ',
      'itemHint': 'ለምሳሌ ስኳር ፣ ዱቄት',
      'itemRequired': 'ምርቱን ያስገቡ',
      'creditAmount': 'የብድር መጠን',
      'invalidAmount': 'ትክክለኛ ዋጋ ያስገቡ',
      'dueDate': 'የመክፈያ ቀን',
      'addCredit': 'ሽያጭ ይጨምሩ',
      'dueDateMarked': 'የመክፈያ ቀን ምልክት ተደርጓል',
      'selectDueDate': 'የመክፈያ ቀን ይምረጡ',
      'dueOn': 'የመክፈያ ቀን {date}',
      'noEntries': 'እስካሁን ምንም የብድር መዝገብ የለም',
      'noEntriesSubtitle':
          'የመጀመሪያውን ደንበኛ ይጨምሩ እና የመክፈያ ቀኖችን ለመከታተል የቀን መቁጠሪያውን ይጠቀሙ ።',
      'saveFailed': 'ሽያጩን ማስቀመጥ አልተቻለም ፣ እባክዎ እንደገና ይሞክሩ።',
      'creditsCount': '{count} ብድሮች',
      'customerDetails': 'የደንበኛ ዝርዝር',
      'creditHistory': 'የሽያጭ ታሪክ',
      'noCredits': 'ለዚህ ደንበኛ እስካሁን ምንም ሽያጭ የለም',
      'addedOn': 'የተጨመረበት {date}',
      'overdue': 'ጊዜው ያለፈ',
      'errorGeneric': 'የሆነ ችግር ተከስቷል ፣ እባክዎ እንደገና ይሞክሩ።',
      'recentSales': 'የቅርብ ጊዜ ሽያጮች',
      'noSales': 'እስካሁን ምንም ሽያጭ የለም',
      'noSalesSubtitle':
          'የመጀመሪያውን የብድር ሽያጭ ይመዝግቡ እና እዚህ ይታያል ።',
      'noShop': 'ለዚህ መለያ ምንም ሱቅ የተገናኘ የለም',
      'noShopSubtitle':
          'ሱቅ ለመፍጠር እንደ ሻጭ አዲስ መለያ ይመዝገቡ ወይም ድጋፍን ያግኙ ።',
      'edit': 'አስተካክል',
      'editTransaction': 'ሽያጭ አስተካክል',
      'productName': 'ምርት',
      'quantity': 'ብዛት',
      'unitPrice': 'የአንድ ዋጋ',
      'totalPrice': 'ጠቅላላ',
      'notes': 'ማስታወሻ (አማራጭ)',
      'outstanding': 'ያልተከፈለ ድምር',
      'saleLine': '{qty} x {price}',
      'salesCount': '{count} ሽያጮች',
      'save': 'አስቀምጥ',
      'unlinked': 'ያልተመዘገበ',
      'none': 'የለም',
      'invalidQuantity': 'ትክክለኛ ብዛት ያስገቡ',
      'syncStatusSynced': 'ተመሳስሏል',
      'syncStatusPending': 'በይነመረብ በመጠበቅ ላይ',
      'syncStatusSyncing': 'በማመሳሰል ላይ...',
      'syncStatusFailed': 'አልተሳካም',
      'waitingToSync': '{count} ለማመሳሰል በመጠባበቅ ላይ',
      'retryAll': 'ሁሉንም ይድገሙ',
      'retrySync': 'ማመሳሰል ይድገሙ',
      'offlineRetryMessage':
          'ከበይነመረብ ጋር አልተገናኘህም። ያልተመሳሰሉ ሽያጮችን ለማመሳሰል እንደገና ይገናኙ።',
      'syncFailedMessage':
          'ይህን ሽያጭ ማመሳሰል አልተቻለም። እባክዎ እንደገና ይሞክሩ።',
      'syncedMessage': 'ሽያጭ ተመስሷል',
      'deleteCustomer': 'ደንበኛን ሰርዝ',
      'deleteCustomerConfirm':
          'ይህን ደንበኛ እና ሁሉንም የብድር ሽያጮቹን ይሰርዙ? ይህ መቀልበስ አይቻልም ።',
      'customerDeleted': 'ደንበኛ ተሰርዟል',
      'notifications': 'ማሳወቂያዎች',
      'markAllRead': 'ሁሉንም እንደተነበቡ ምልክት ያድርጉ',
      'newCreditTitle': 'አዲስ ብድር — {shop}',
      'paymentReceivedTitle': 'ክፍያ ተቀብሏል — {shop}',
      'noNotifications': 'እስካሁን ምንም ማሳወቂያ የለም',
      'noNotificationsSubtitle':
          'አዲስ ብድር እና ክፍያዎች እዚህ ይታያሉ።',
      'receivePayment': 'ክፍያ ይቀበሉ',
      'recordPayment': 'ክፍያ መዝግብ',
      'paymentAmount': 'መጠን',
      'paymentExceedsOutstanding':
          'ክፍያው ካልተከፈለው ድምር መብለጥ አይችልም',
      'cash': 'ጥሬ ገንዘብ',
      'other': 'ሌላ',
      'paymentHistory': 'ክፍያዎች',
      'paymentTotal': 'የተከፈለ {amount}',
      'noPayments': 'እስካሁን ምንም ክፍያ አልተመዘገበም',
      'paymentSynced': 'ክፍያ ተመሳስሏል',
      'paymentSyncFailed':
          'ይህን ክፍያ ማመሳሰል አልተቻለም። እባክዎ እንደገና ይሞክሩ።',
      'yourBalance': 'የእርስዎ ቀሪ ድምር',
      'creditTotal': 'ብድር',
      'paidTotal': 'የተከፈለ',
      'payment': 'ክፍያ',
      'ledger': 'መዝገብ',
      'balance': 'ቀሪ ድምር',
      'filterAll': 'ሁሉም',
      'filterCredit': 'ብድር',
      'filterPayments': 'ክፍያዎች',
      'history': 'ታሪክ',
      'totalPayments': 'ጠቅላላ ክፍያ',
      'noHistory': 'እስካሁን ምንም መዝገብ የለም',
      'editProfile': 'መገለጫ አስተካክል',
      'editName': 'ስም አስተካክል',
      'phoneLinkedNote':
          'የስልክ ቁጥርዎ የብድር ታሪክዎን ያገናኛል ፣ መቀየር አይቻልም ።',
      'accountInformation': 'የመለያ መረጃ',
      'profileUpdated': 'መገለጫ ተዘምኗል',
      'profileUpdateFailed':
          'መገለጫዎን ማዘመን አልተቻለም ፣ እባክዎ እንደገና ይሞክሩ ።',
      'cancel': 'ሰርዝ',
      'noCreditOrPaymentHistory':
          'እስካሁን የብድር ወይም የክፍያ ታሪክ የለም ።',
      'credit': 'ብድር',
      'shopName': 'ሱቅ',
      'receipt': 'ደረሰኝ',
      'viewReceipt': 'ደረሰኝ ይመልከቱ',
      'shareReceipt': 'ደረሰኝ ያጋሩ',
      'copyReceipt': 'ደረሰኝ ይቅዱ',
      'receiptCopied': 'ደረሰኝ ተቀድቷል',
      'receiptShareFailed':
          'ደረሰኝን ማጋራት አልተቻለም ፣ እባክዎ እንደገና ይሞክሩ ።',
      'pendingSynchronization': 'ማመሳሰል በመጠበቅ ላይ',
      'dateTime': 'ቀን/ሰዓት',
      'transactionType': 'የግብይት አይነት',
      'paymentMethodLabel': 'የክፍያ ዘዴ',
      'reference': 'ማጣቀሻ',
      'remainingBalance': 'ቀሪ ቀረጥ',
      'qtyLabel': 'ብዛት',
      'viewReports': 'ሪፖርቶችን ይመልከቱ',
      'reportsTitle': 'ሪፖርቶች',
      'todayCredit': 'የዛሬ ብድር',
      'todayPayments': 'የዛሬ ክፍያዎች',
      'customersOwing': 'ብድር ያለባቸው ደንበኞች',
      'recentPayments': 'የቅርብ ክፍያዎች',
      'paymentFor': 'ክፍያ · {date}',
      'today': 'ዛሬ',
      'last7Days': 'የመጨረሻዎቹ 7 ቀናት',
      'thisMonth': 'ይህ ወር',
      'creditSales': 'የብድር ሽያጭ',
      'paymentsReceived': 'ክፍያዎች',
      'paymentsCount': '{count} ክፍያዎች',
      'outstandingLabel': 'ያልተከፈለ ብድር',
      'allTime': 'ሁል ጊዜ',
      'customersOwingSub': 'ከቀሪ ጋር',
      'pendingInPeriod':
          'በዚህ ጊዜ ውስጥ {count} ግቤቶች እስካሁን ለማመሳሰል እየጠበቁ ናቸው ።',
      'retry': 'እንደገና ይሞክሩ',
      'search': 'ፈልግ',
      'products': 'ምርቶች',
      'transactions': 'ግብይቶች',
      'searchCustomersHint': 'ደንበኞችን ፣ ምርቶችን ወይም ሽያጮችን ይፈልጉ',
      'clear': 'አጽዳ',
      'fromDate': 'ከ',
      'toDate': 'እስከ',
      'clearDate': 'ቀኖችን አጽዳ',
      'results': 'ውጤቶች',
      'searchFailed': 'ፍለጋው አልተሳካም ። እንደገና ይሞክሩ ።',
      'noSearchResults': 'ምንም ውጤት አልተገኘም',
      'matchedSales': '{count} ተዛማጅ ሽያጮች',
      'customerNotFound': 'ደንበኛው አልተገኘም ።',
      'settings': 'ቅንብሮች',
      'deleteAccount': 'መለያ ሰርዝ',
      'deleteAccountWarning':
          'ይህ መለያዎን ለዘላለም ይሰርዘዋል እና ተመልሶ ሊወሰድ አይችልም ። '
          'የሚኒሪአችሁ የፋይናንሳል መዝገቦች ሱቅ ባለቤቶች ሂሳብ ለማስያዙ ይቀመጣሉ ።',
      'deleteAccountConfirm': 'ተረድቼ ፣ መለያዬን ሰርዝ',
      'deleteAccountCancel': 'ሰርዝ',
      'accountDeletion': 'መለያ ሰርዛሁ',
      'deletingAccount': 'መለያ እየሰረዘ ነው...',
      'accountDeleted': 'መለያ ሰርዞ ዋለ',
      'accountDeleteFailed': 'መለያ ሰርዝ አልተቻለም ፣ እባክዎ እንደገና ይሞክሩ።',
      'accountDeleteNotAuthenticated':
          'ታዊቅ አልሆንም ። መለያ ሰርዝ አልቻልም።',
      'accountDeletePendingSync':
          'ያልተመሳሰሉ ብድር-ሽያጮች አሉዎት ። '
          'መለያዎን ከመሰረዝዎ በፊት ያመሳሰሉ።',
      'deleteAccountPasswordTitle': 'የይለፍ ቃልዎን ያረጋግጡ',
      'deleteAccountPasswordPrompt':
          'መለያዎን ለዘላለም ለመሰረዝ የይለፍ ቃልዎን ያስገቡ ። '
          'ይህ ተመልሶ ሊወሰድ አይችልም ።',
      'deleteAccountPasswordLabel': 'የይለፍ ቃል',
      'deleteAccountOffline':
          'ከበይነመረብ ጋር አልተገናኘህም ። መለያዎን ከመሰረዝዎ በፊት በይነመረብ ይገናኙ።',
      'deleteAccountWrongPassword': 'የይለፍ ቃል ትክክል አይደለም ። እንደገና ይሞክሩ ።',
    },
  };

  static String get(String languageCode, String key) {
    final localeMap = values[languageCode] ?? values['en']!;
    return localeMap[key] ?? values['en']![key] ?? key;
  }
}
