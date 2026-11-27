import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/dube_locale.dart';
import '../../l10n/dube_strings.dart';
import '../../services/auth_service.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_language_toggle.dart';
import '../../widgets/dube_widgets.dart';

/// Two-step "Forgot password?" flow.
///
/// Step 1 asks for the registered phone number and sends a free 6-digit code
/// through the DUBE Telegram bot. Step 2 checks that code and sets a new
/// 6-digit password. Both calls go through the public `password-reset` Edge
/// Function, so no SMS provider or separate backend URL is needed.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({
    super.key,
    required this.authService,
    this.initialPhone = '',
  });

  final AuthService authService;
  final String initialPhone;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  int _step = 0; // 0 = phone, 1 = code + password, 2 = done
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _phone.text = widget.initialPhone;
  }

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String _localizedError(PasswordResetException error, DubeStrings s) {
    switch (error.code) {
      case 'INVALID_PHONE':
        return s.errValidPhone;
      case 'NO_ACCOUNT':
        return s.resetErrNoAccount;
      case 'TELEGRAM_NOT_LINKED':
        return s.resetErrTelegramNotLinked;
      case 'TELEGRAM_NOT_CONFIGURED':
        return s.resetErrTelegramNotConfigured;
      case 'OTP_COOLDOWN':
        return s.resetErrCooldown;
      case 'OTP_EXPIRED':
        return s.resetErrExpired;
      case 'INVALID_CODE':
      case 'INVALID_OTP':
        return s.resetErrInvalidCode;
      case 'TOO_MANY_ATTEMPTS':
        return s.resetErrTooMany;
      case 'OFFLINE':
        return s.resetErrOffline;
      default:
        return s.resetErrGeneric;
    }
  }

  String? _validatePhone(String? value, DubeStrings s) {
    final phone = (value ?? '').trim();
    if (phone.isEmpty) return s.errEnterPhone;
    return AuthService.isValidPhone(phone) ? null : s.errValidPhone;
  }

  Future<void> _sendCode() async {
    // Validate the phone directly so the resend button works even while the
    // second-step fields are empty or invalid.
    final phoneError = _validatePhone(
      _phone.text,
      DubeLocaleScope.stringsOf(context),
    );
    if (phoneError != null) {
      setState(() => _error = phoneError);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.authService.sendPasswordResetCode(_phone.text.trim());
      if (!mounted) return;
      setState(() => _step = 1);
    } on PasswordResetException catch (error) {
      if (!mounted) return;
      setState(() => _error = _localizedError(
            error,
            DubeLocaleScope.stringsOf(context),
          ));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error =
          DubeLocaleScope.stringsOf(context).resetErrGeneric);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openTelegramBot() async {
    final s = DubeLocaleScope.stringsOf(context);
    final uri = Uri.parse('https://t.me/Dubeapp_bot?start=link');
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) throw Exception('Could not launch $uri');
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.openDubeBotFailed)));
    }
  }

  Future<void> _changePassword() async {
    if (!_formKey.currentState!.validate()) return;
    if (_password.text != _confirm.text) {
      setState(() => _error =
          DubeLocaleScope.stringsOf(context).errPasswordsMismatch);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.authService.confirmPasswordReset(
        phone: _phone.text.trim(),
        code: _code.text.trim(),
        newPassword: _password.text.trim(),
      );
      if (!mounted) return;
      setState(() => _step = 2);
    } on PasswordResetException catch (error) {
      if (!mounted) return;
      setState(() => _error = _localizedError(
            error,
            DubeLocaleScope.stringsOf(context),
          ));
    } catch (_) {
      if (!mounted) return;
      setState(() => _error =
          DubeLocaleScope.stringsOf(context).resetErrGeneric);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.forgotPasswordTitle),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: DubeSpace.s12),
            child: Center(child: DubeLanguageToggle()),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(DubeSpace.s24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(DubeSpace.s16),
                decoration: BoxDecoration(
                  color: DubeColors.blue.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(DubeSpace.s14),
                  border: Border.all(
                    color: DubeColors.blue.withValues(alpha: 0.18),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.telegram_rounded,
                        size: 20, color: DubeColors.blue),
                    const SizedBox(width: DubeSpace.s12),
                    Expanded(
                      child: Text(
                        _step == 0
                            ? s.forgotPasswordIntro
                            : s.tr('codeSentTo').replaceAll(
                                  '{phone}',
                                  AuthService.formatPhoneForDisplay(
                                    AuthService.normalizePhone(_phone.text),
                                  ),
                                ),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: DubeSpace.s24),
              if (_step == 0) ...[
                DubeTextField(
                  controller: _phone,
                  label: s.phoneNumber,
                  hint: s.phoneHint,
                  prefixIcon: Icons.phone_rounded,
                  keyboardType: TextInputType.phone,
                  validator: (value) => _validatePhone(value, s),
                ),
                const SizedBox(height: DubeSpace.s12),
                Text(
                  s.forgotPasswordTelegramNote,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: DubeColors.inkSoft,
                      ),
                ),
                const SizedBox(height: DubeSpace.s12),
                DubeSecondaryButton(
                  label: s.openDubeBot,
                  icon: Icons.telegram_rounded,
                  onPressed: _openTelegramBot,
                ),
                const SizedBox(height: DubeSpace.s24),
                DubePrimaryButton(
                  label: s.sendResetCode,
                  onPressed: _busy ? null : _sendCode,
                  loading: _busy,
                ),
              ] else if (_step == 1) ...[
                DubeTextField(
                  controller: _code,
                  label: s.resetCode,
                  hint: s.resetCodeHint,
                  prefixIcon: Icons.pin_outlined,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  validator: (value) => (value ?? '').trim().length == 6
                      ? null
                      : s.resetErrInvalidCode,
                ),
                const SizedBox(height: DubeSpace.s12),
                DubeSecondaryButton(
                  label: s.openDubeBot,
                  icon: Icons.telegram_rounded,
                  onPressed: _openTelegramBot,
                ),
                const SizedBox(height: DubeSpace.s16),
                DubeTextField(
                  controller: _password,
                  label: s.newPassword,
                  hint: s.passwordHint,
                  prefixIcon: Icons.lock_outline_rounded,
                  obscure: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  validator: (value) => (value ?? '').trim().length == 6
                      ? null
                      : s.errPasswordSixDigits,
                ),
                const SizedBox(height: DubeSpace.s16),
                DubeTextField(
                  controller: _confirm,
                  label: s.confirmNewPassword,
                  hint: s.passwordHint,
                  prefixIcon: Icons.lock_rounded,
                  obscure: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  validator: (value) => value != _password.text
                      ? s.errPasswordsMismatch
                      : null,
                ),
                const SizedBox(height: DubeSpace.s24),
                DubePrimaryButton(
                  label: s.changePassword,
                  onPressed: _busy ? null : _changePassword,
                  loading: _busy,
                ),
                const SizedBox(height: DubeSpace.s12),
                Align(
                  alignment: Alignment.center,
                  child: TextButton(
                    onPressed: _busy ? null : _sendCode,
                    child: Text(s.resendCode),
                  ),
                ),
              ] else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(Icons.check_circle_outline_rounded,
                        size: 56, color: DubeColors.green),
                    const SizedBox(height: DubeSpace.s16),
                    Text(
                      s.resetPasswordDone,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: DubeSpace.s24),
                    DubePrimaryButton(
                      label: s.backToSignIn,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              if (_error != null) ...[
                const SizedBox(height: DubeSpace.s16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
            ],
          ),
        ),
      ),
    );
  }
}
