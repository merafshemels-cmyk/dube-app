import 'package:dube_app/l10n/dube_language.dart';
import 'package:dube_app/l10n/dube_locale.dart';
import 'package:dube_app/screens/auth/forgot_password_screen.dart';
import 'package:dube_app/services/auth_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _ConfirmCall {
  const _ConfirmCall(this.phone, this.code, this.newPassword);

  final String phone;
  final String code;
  final String newPassword;
}

/// Overrides only the reset calls; no Supabase network traffic is attempted.
class _FakeAuthService extends AuthService {
  _FakeAuthService()
      : super(
          SupabaseClient(
            'https://example.supabase.co',
            'anon-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
          ),
        );

  final List<String> sentPhones = <String>[];
  final List<_ConfirmCall> confirmations = <_ConfirmCall>[];

  PasswordResetException? sendError;
  PasswordResetException? confirmError;

  @override
  Future<void> sendPasswordResetCode(String phone) async {
    sentPhones.add(phone);
    if (sendError != null) throw sendError!;
  }

  @override
  Future<void> confirmPasswordReset({
    required String phone,
    required String code,
    required String newPassword,
  }) async {
    confirmations.add(_ConfirmCall(phone, code, newPassword));
    if (confirmError != null) throw confirmError!;
  }
}

Widget _pumpTarget(_FakeAuthService auth, {String phone = '0912345678'}) =>
    MaterialApp(
      home: ForgotPasswordScreen(authService: auth, initialPhone: phone),
    );

Future<void> _enterResetDetails(WidgetTester tester) async {
  await tester.enterText(find.byType(TextFormField).at(0), '123456');
  await tester.enterText(find.byType(TextFormField).at(1), '654321');
  await tester.enterText(find.byType(TextFormField).at(2), '654321');
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('phone → Telegram code → new password completes the reset',
      (tester) async {
    final auth = _FakeAuthService();
    await tester.binding.setSurfaceSize(const Size(1000, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_pumpTarget(auth));

    expect(find.text('Reset your password'), findsOneWidget);
    expect(find.text('Open @Dubeapp_bot in Telegram'), findsOneWidget);
    expect(find.text('Send code'), findsOneWidget);
    expect(find.text('Reset code'), findsNothing);

    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    expect(auth.sentPhones, <String>['0912345678']);
    expect(find.text('Reset code'), findsOneWidget);
    expect(
      find.text('Code sent to +251912345678. It expires in 5 minutes.'),
      findsOneWidget,
    );

    await _enterResetDetails(tester);
    await tester.ensureVisible(find.text('Change password'));
    await tester.tap(find.text('Change password'));
    await tester.pumpAndSettle();

    expect(auth.confirmations, hasLength(1));
    expect(auth.confirmations.single.phone, '0912345678');
    expect(auth.confirmations.single.code, '123456');
    expect(auth.confirmations.single.newPassword, '654321');
    expect(
      find.text('Password changed. Sign in with your new 6-digit password.'),
      findsOneWidget,
    );
    expect(find.text('Back to sign in'), findsOneWidget);
  });

  testWidgets('shows a localized error when Telegram is not linked',
      (tester) async {
    final auth = _FakeAuthService()
      ..sendError = const PasswordResetException(
        'TELEGRAM_NOT_LINKED',
        'Link your Telegram chat first.',
      );
    await tester.binding.setSurfaceSize(const Size(1000, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_pumpTarget(auth));
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Open @Dubeapp_bot in Telegram, press /start and share your phone '
        'number first.',
      ),
      findsOneWidget,
    );
    expect(find.text('Reset code'), findsNothing);
  });

  testWidgets('resend requests another code without leaving step two',
      (tester) async {
    final auth = _FakeAuthService();
    await tester.binding.setSurfaceSize(const Size(1000, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_pumpTarget(auth));
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(auth.sentPhones, hasLength(1));

    await tester.ensureVisible(find.text('Send a new code'));
    await tester.tap(find.text('Send a new code'));
    await tester.pumpAndSettle();

    expect(auth.sentPhones, hasLength(2));
    expect(find.text('Reset code'), findsOneWidget);
  });

  testWidgets('Amharic copy and invalid-code error are localized',
      (tester) async {
    final auth = _FakeAuthService()
      ..confirmError = const PasswordResetException(
        'INVALID_OTP',
        'Wrong code.',
      );
    await tester.binding.setSurfaceSize(const Size(1000, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      DubeLocaleScope(
        controller: DubeLocaleController(initial: DubeLanguage.amharic),
        child: _pumpTarget(auth),
      ),
    );

    expect(find.text('የይለፍ ቃልዎን ይቀይሩ'), findsOneWidget);
    expect(find.text('ኮድ ላክ'), findsOneWidget);

    await tester.tap(find.text('ኮድ ላክ'));
    await tester.pumpAndSettle();

    expect(find.text('የማስተካከያ ኮድ'), findsOneWidget);
    expect(find.text('አዲስ የይለፍ ቃል'), findsOneWidget);

    await _enterResetDetails(tester);
    await tester.ensureVisible(find.text('የይለፍ ቃል ይቀይሩ'));
    await tester.tap(find.text('የይለፍ ቃል ይቀይሩ'));
    await tester.pumpAndSettle();

    expect(
      find.text('ያ ኮድ ትክክል አይደለም። እባክዎ እንደገና ይሞክሩ።'),
      findsOneWidget,
    );
  });
}
