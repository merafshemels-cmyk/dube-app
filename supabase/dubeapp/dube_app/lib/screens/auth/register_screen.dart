import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/dube_locale.dart';
import '../../l10n/dube_strings.dart';
import '../../services/auth_service.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_language_toggle.dart';
import '../../widgets/dube_widgets.dart';

/// Shopkeeper registration form.
///
/// The app is shopkeeper-only, so there is no account-type choice: every
/// registration creates a shopkeeper account identified by phone number and a
/// six-digit password. The number is normalized to the canonical
/// `251XXXXXXXXX` form, which is the key shops use to link a customer's credit
/// history.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({
    super.key,
    required this.authService,
    required this.onAuthenticated,
  });

  final AuthService authService;
  final ValueChanged<AppUser> onAuthenticated;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _submitting = false;
  String? _error;
  bool _createdPending = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? _validatePassword(String? value, DubeStrings s) {
    final digits = (value ?? '').trim();
    if (digits.isEmpty) return s.choosePassword;
    if (!RegExp(r'^\d{6}$').hasMatch(digits)) {
      return s.errPasswordSixDigits;
    }
    return null;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final s = DubeLocaleScope.stringsOf(context);
    setState(() {
      _submitting = true;
      _error = null;
      _createdPending = false;
    });
    try {
      final user = await widget.authService.signUp(
        phone: _phone.text.trim(),
        password: _password.text,
        fullName: _name.text.trim(),
        role: AppRole.shopper,
      );
      if (!mounted) return;
      widget.onAuthenticated(user);
    } on AuthException catch (error) {
      if (!mounted) return;
      debugPrint('DUBE_AUTH_ERR: ${error.message}');
      if (error.message.toLowerCase().contains('needs to be confirmed')) {
        setState(() {
          _createdPending = true;
          _error = s.registerCreatedPending;
        });
      } else {
        setState(() => _error = s.tr(friendlyAuthMessage(error)));
      }
    } catch (e) {
      if (!mounted) return;
      debugPrint('DUBE_AUTH_UNKNOWN: $e');
      setState(() => _error = s.errCreateFailed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.registerTitle),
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
              Row(
                children: [
                  const DubeAvatar(
                    name: 'Shopkeeper',
                    backgroundColor: DubeColors.navy,
                  ),
                  const SizedBox(width: DubeSpace.s12),
                  Expanded(
                    child: Text(
                      s.registerHeading,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DubeSpace.s24),
              DubeTextField(
                controller: _name,
                label: s.yourName,
                hint: s.yourNameHint,
                prefixIcon: Icons.person_outline_rounded,
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? s.errEnterName
                    : null,
              ),
              const SizedBox(height: DubeSpace.s16),
              DubeTextField(
                controller: _phone,
                label: s.phoneNumber,
                hint: s.phoneHint,
                prefixIcon: Icons.phone_rounded,
                keyboardType: TextInputType.phone,
                validator: (value) {
                  final phone = (value ?? '').trim();
                  if (phone.isEmpty) return s.errEnterPhone;
                  if (!AuthService.isValidPhone(phone)) {
                    return s.errValidPhone;
                  }
                  return null;
                },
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
              const SizedBox(height: DubeSpace.s16),
              DubeTextField(
                controller: _confirm,
                label: s.confirmPassword,
                hint: s.passwordHint,
                prefixIcon: Icons.lock_rounded,
                obscure: true,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                validator: (value) =>
                    value != _password.text ? s.errPasswordsMismatch : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: DubeSpace.s16),
                Row(
                  children: [
                    Icon(
                      _createdPending
                          ? Icons.check_circle_outline_rounded
                          : Icons.error_outline_rounded,
                      size: 18,
                      color: _createdPending
                          ? DubeColors.green
                          : DubeColors.red,
                    ),
                    const SizedBox(width: DubeSpace.s8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13.5,
                          color: _createdPending
                              ? DubeColors.green
                              : DubeColors.red,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: DubeSpace.s24),
              DubePrimaryButton(
                label: s.register,
                onPressed: _submitting ? null : _submit,
                loading: _submitting,
              ),
              const SizedBox(height: DubeSpace.s12),
              Text(
                s.registerSignInNote,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
