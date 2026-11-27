import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/dube_locale.dart';
import '../../l10n/dube_strings.dart';
import '../../services/auth_service.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_language_toggle.dart';
import '../../widgets/dube_widgets.dart';
import 'forgot_password_screen.dart';
import 'register_screen.dart';

/// Shopkeeper sign-in screen: phone number + six-digit password.
///
/// The phone number is the account identity. It is normalized to the canonical
/// `251XXXXXXXXX` form and signed in through the phone provider. The app is
/// shopkeeper-only, so there is no account-type choice.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.authService,
    required this.onAuthenticated,
  });

  final AuthService authService;
  final ValueChanged<AppUser> onAuthenticated;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifier = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _identifier.dispose();
    _password.dispose();
    super.dispose();
  }

  String? _validateIdentifier(String? value, DubeStrings s) {
    final input = (value ?? '').trim();
    if (input.isEmpty) {
      return s.errEnterPhone;
    }
    if (input.contains('@')) {
      return s.errPhoneOnly;
    }
    return AuthService.isValidPhone(input) ? null : s.errValidPhone;
  }

  String? _validatePassword(String? value, DubeStrings s) {
    final digits = (value ?? '').trim();
    if (digits.isEmpty) return s.errEnterPassword;
    if (!RegExp(r'^\d{6}$').hasMatch(digits)) return s.errPasswordSixDigits;
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final identifier = _identifier.text.trim();
      final user = await widget.authService.signIn(
        phone: identifier,
        password: _password.text,
      );
      if (!mounted) return;
      widget.onAuthenticated(user);
    } on AuthException catch (error) {
      if (!mounted) return;
      debugPrint('DUBE_AUTH_ERR: ${error.message}');
      setState(() =>
          _error = DubeLocaleScope.stringsOf(context).tr(friendlyAuthMessage(error)));
    } catch (e) {
      if (!mounted) return;
      debugPrint('DUBE_AUTH_UNKNOWN: $e');
      setState(() =>
          _error = DubeLocaleScope.stringsOf(context).errSignInFailed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _openCreateAccount() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RegisterScreen(
          authService: widget.authService,
          onAuthenticated: widget.onAuthenticated,
        ),
      ),
    );
  }

  void _openForgotPassword() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ForgotPasswordScreen(
          authService: widget.authService,
          initialPhone: _identifier.text.trim(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _heroHeader(context),
            Padding(
              padding: const EdgeInsets.all(DubeSpace.s24),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(s.loginTitle,
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: DubeSpace.s6),
                    Text(
                      s.loginSubtitle,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: DubeColors.inkSoft,
                          ),
                    ),
                    const SizedBox(height: DubeSpace.s24),
                    DubeTextField(
                      controller: _identifier,
                      label: s.phoneNumber,
                      hint: s.phoneHint,
                      prefixIcon: Icons.phone_rounded,
                      keyboardType: TextInputType.phone,
                      validator: (value) => _validateIdentifier(value, s),
                    ),
                    const SizedBox(height: DubeSpace.s16),
                    DubeTextField(
                      controller: _password,
                      label: s.password,
                      hint: s.passwordHint,
                      prefixIcon: Icons.lock_outline_rounded,
                      obscure: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      validator: (value) => _validatePassword(value, s),
                    ),
                    const SizedBox(height: DubeSpace.s4),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _openForgotPassword,
                        child: Text(s.forgotPassword),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: DubeSpace.s16),
                      Row(
                        children: [
                          const Icon(Icons.error_outline_rounded,
                              size: 18, color: DubeColors.red),
                          const SizedBox(width: DubeSpace.s8),
                          Expanded(
                            child: Text(
                              _error!,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13.5,
                                color: DubeColors.red,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: DubeSpace.s24),
                    DubePrimaryButton(
                      label: s.signIn,
                      onPressed: _submitting ? null : _submit,
                      loading: _submitting,
                    ),
                    const SizedBox(height: DubeSpace.s20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          s.newToDube,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: DubeColors.inkSoft,
                              ),
                        ),
                        TextButton(
                          onPressed: _openCreateAccount,
                          child: Text(s.register),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroHeader(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).size.height * 0.05,
        bottom: DubeSpace.s32,
      ),
      decoration: const BoxDecoration(gradient: DubeTheme.heroGradient),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(
              left: DubeSpace.s16,
              right: DubeSpace.s16,
              bottom: DubeSpace.s8,
            ),
            child: Align(
              alignment: Alignment.centerRight,
              child: DubeLanguageToggle(dark: true),
            ),
          ),
          const DubeLogo(dark: true),
          const SizedBox(height: DubeSpace.s12),
          Text(
            s.loginTagline,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: Color(0xFFC6D5EC),
            ),
          ),
        ],
      ),
    );
  }
}
