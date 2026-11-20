import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/dube_locale.dart';
import '../scope/dube_scope.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/splash_screen.dart';
import '../screens/onboarding/onboarding_screen.dart';
import '../screens/shopkeeper/shopkeeper_shell.dart';
import '../services/account_deletion_service.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/offline_transaction_store.dart';
import '../services/onboarding_prefs.dart';
import '../services/push_notification_service.dart';
import '../services/sync_service.dart';
import '../services/transaction_service.dart';
import '../theme/dube_theme.dart';

/// Dube application root: owns auth state and opens the shopkeeper dashboard
/// after a session is restored.
///
/// The app is shopkeeper-only. There is no customer experience and no
/// account-type choice: every signed-in user lands on the shopkeeper shell.
/// Customer records (details, balances, payments, statements and the SMS
/// composer) remain part of the shopkeeper flow.
class DubeApp extends StatefulWidget {
  const DubeApp({
    super.key,
    required this.syncService,
    required this.notificationService,
    required this.pushService,
    required this.offlineStore,
  });

  final SyncService syncService;
  final NotificationService notificationService;
  final PushNotificationService pushService;
  final OfflineTransactionStore offlineStore;

  @override
  State<DubeApp> createState() => _DubeAppState();
}

class _DubeAppState extends State<DubeApp> {
  late final AuthService _authService;
  late final TransactionService _transactionService;
  late final AccountDeletionService _accountDeletionService;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final DubeLocaleController _locale = DubeLocaleController();

  AppUser? _activeUser;
  bool _isLoading = true;
  bool _initializing = true;
  bool _onboardingDone = false;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _authService = AuthService(Supabase.instance.client);
    _transactionService = TransactionService(
      Supabase.instance.client,
      offlineStore: widget.offlineStore,
      syncService: widget.syncService,
    );
    _accountDeletionService = AccountDeletionService(
      Supabase.instance.client,
      offlineStore: widget.offlineStore,
    );
    _locale.load();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      debugPrint('[DUBE_STARTUP] first frame: ${_startupSw.elapsedMilliseconds}ms');
    });
    _listenToAuthChanges();
    _restoreSession();
  }

  final Stopwatch _startupSw = Stopwatch()..start();

  @override
  void dispose() {
    _authSubscription?.cancel();
    _locale.dispose();
    super.dispose();
  }

  void _listenToAuthChanges() {
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (AuthState state) async {
        final event = state.event;
        if (event == AuthChangeEvent.signedOut) {
          widget.pushService.detachUser();
          if (mounted) {
            setState(() {
              _activeUser = null;
              _isLoading = false;
            });
          }
          return;
        }
        if (event == AuthChangeEvent.initialSession ||
            event == AuthChangeEvent.signedIn) {
          AppUser? user;
          try {
            user = await _authService.profileForUser(state.session?.user);
          } catch (_) {
            user = null;
          }
          if (mounted) _applyUser(user);
        }
      },
    );
  }

  Future<void> _restoreSession() async {
    final sw = Stopwatch()..start();
    debugPrint('[DUBE_STARTUP] restoreSession start');
    AppUser? user;
    try {
      user = await _authService.restoreSession();
    } catch (_) {
      user = null;
    }
    // Read the onboarding flag in the same await as session restore so the
    // splash never flashes a login screen before the intro has been checked.
    final onboardingDone = await OnboardingPrefs.isCompleted();
    debugPrint('[DUBE_STARTUP] restoreSession done: ${sw.elapsedMilliseconds}ms user=${user?.id}');
    if (!mounted) return;
    // Preview hook for the web build: opening /?onboarding shows the intro
    // on every load so illustration changes can be checked without clearing
    // site data. Normal visits still honour the saved first-launch flag.
    setState(() => _onboardingDone =
        onboardingDone && !(kIsWeb && Uri.base.queryParameters.containsKey('onboarding')));
    _initializing = false;
    _applyUser(user);
  }

  void _applyUser(AppUser? user) {
    // The auth stream can fire before the first session/flag check completes;
    // _restoreSession applies the final state once both are known.
    if (_initializing) return;
    debugPrint('[DUBE_STARTUP] applyUser: ${user?.id}');
    setState(() {
      _isLoading = false;
      _activeUser = user;
    });
    if (user == null) {
      widget.pushService.detachUser();
    } else {
      widget.pushService.attachUser(user.id);
      // A sign-up screen is pushed on top of the login route. Now that the
      // home switches to the shopkeeper shell, drop any pushed auth routes so
      // the dashboard is shown immediately instead of the register form.
      _navigatorKey.currentState?.popUntil((route) => route.isFirst);
    }
  }

  Future<void> _signOut() async {
    widget.pushService.detachUser();
    await _authService.signOut();
    if (mounted) {
      setState(() => _activeUser = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DubeScope(
      user: _activeUser,
      authService: _authService,
      transactionService: _transactionService,
      syncService: widget.syncService,
      notificationService: widget.notificationService,
      accountDeletionService: _accountDeletionService,
      pushService: widget.pushService,
      offlineStore: widget.offlineStore,
      child: DubeLocaleScope(
        controller: _locale,
        child: ListenableBuilder(
          listenable: _locale,
          builder: (context, _) => MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'dube',
            navigatorKey: _navigatorKey,
            locale: _locale.locale,
            supportedLocales: const [Locale('en'), Locale('am')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: DubeTheme.light(),
            home: _home(),
          ),
        ),
      ),
    );
  }

  void _onboardingFinished() {
    if (mounted) setState(() => _onboardingDone = true);
  }

  /// Re-shows the animated introduction from the Profile tab.
  Future<void> replayOnboarding() async {
    await OnboardingPrefs.setCompleted(false);
    if (mounted) setState(() => _onboardingDone = false);
  }

  Widget _home() {
    if (_isLoading) return const SplashScreen();
    if (!_onboardingDone) {
      return OnboardingScreen(onFinished: _onboardingFinished);
    }
    final user = _activeUser;
    if (user == null) {
      return LoginScreen(
        authService: _authService,
        onAuthenticated: (value) => _applyUser(value),
      );
    }
    return ShopkeeperShell(
      user: user,
      onLogout: _signOut,
      onUserUpdated: (updated) {
        if (mounted) setState(() => _activeUser = updated);
      },
      onReplayOnboarding: replayOnboarding,
    );
  }
}