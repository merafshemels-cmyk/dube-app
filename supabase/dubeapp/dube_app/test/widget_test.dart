import 'package:dube_app/l10n/dube_locale.dart';
import 'package:dube_app/screens/auth/login_screen.dart';
import 'package:dube_app/screens/auth/register_screen.dart';
import 'package:dube_app/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

AuthService _authService() => AuthService(
      SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      ),
    );

Widget _wrap(Widget child) => MaterialApp(home: child);

void main() {
  setUp(() {
    // Tall surface so the whole auth form is laid out for tapping.
    // (Set on each test via the binding below.)
  });

  testWidgets('login asks for phone + password and offers registration only',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(LoginScreen(authService: _authService(), onAuthenticated: (_) {})),
    );

    expect(find.text('Phone number'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Register'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(
      find.text('Use the number you registered with (09…, 07… or +251…).'),
      findsNothing,
    );

    // Shopkeeper-only: no account-type choice anywhere.
    expect(find.text('Customer'), findsNothing);
    expect(find.text('Shopper'), findsNothing);
    expect(find.text('Create account'), findsNothing);
  });

  testWidgets('register opens the shopkeeper sign-up with no role choice',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(LoginScreen(authService: _authService(), onAuthenticated: (_) {})),
    );

    await tester.ensureVisible(find.text('Register'));
    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();

    expect(find.text('Shopkeeper sign-up'), findsOneWidget);
    expect(find.text('Your name'), findsOneWidget);
    expect(find.text('Phone number'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);
    expect(find.text('Register'), findsOneWidget);

    expect(find.text('Customer'), findsNothing);
    expect(find.text('Shopper'), findsNothing);
    expect(find.text('Register as a Customer or a Shopper'), findsNothing);
  });

  testWidgets('login rejects a password that is not exactly six digits',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(LoginScreen(authService: _authService(), onAuthenticated: (_) {})),
    );

    await tester.enterText(find.byType(TextFormField).at(0), '0912345678');
    await tester.enterText(find.byType(TextFormField).at(1), '12345');
    await tester.ensureVisible(find.text('Sign in'));
    await tester.tap(find.text('Sign in'));
    await tester.pump();

    expect(find.text('Password must be exactly 6 digits.'), findsOneWidget);
  });

  testWidgets('register requires an exactly six-digit password and matching confirm',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(RegisterScreen(authService: _authService(), onAuthenticated: (_) {})),
    );

    await tester.enterText(find.byType(TextFormField).at(0), 'Meraf');
    await tester.enterText(find.byType(TextFormField).at(1), '0912345678');
    await tester.enterText(find.byType(TextFormField).at(2), '123');
    await tester.enterText(find.byType(TextFormField).at(3), '456789');
    await tester.ensureVisible(find.text('Register'));
    await tester.tap(find.text('Register'));
    await tester.pump();

    expect(find.text('Password must be exactly 6 digits.'), findsOneWidget);
    expect(find.text('Passwords do not match.'), findsOneWidget);
  });

  testWidgets('language switch flips the auth copy to Amharic',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = DubeLocaleController();

    await tester.binding.setSurfaceSize(const Size(1000, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      DubeLocaleScope(
        controller: controller,
        child: MaterialApp(
          home: LoginScreen(authService: _authService(), onAuthenticated: (_) {}),
        ),
      ),
    );

    expect(find.text('Welcome back'), findsOneWidget);

    await tester.tap(find.text('አማርኛ'));
    await tester.pumpAndSettle();

    expect(find.text('እንኳን ደህና ተመለሱ'), findsOneWidget);
    expect(find.text('Welcome back'), findsNothing);
    expect(find.text('ግባ'), findsOneWidget);
  });

  testWidgets('forgot password opens from login with the phone prefilled',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      _wrap(LoginScreen(authService: _authService(), onAuthenticated: (_) {})),
    );

    await tester.enterText(find.byType(TextFormField).at(0), '0912345678');
    await tester.ensureVisible(find.text('Forgot password?'));
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();

    expect(find.text('Reset your password'), findsOneWidget);
    final phoneField = tester.widget<TextFormField>(
      find.byType(TextFormField).first,
    );
    expect(phoneField.controller?.text, '0912345678');
  });
}
