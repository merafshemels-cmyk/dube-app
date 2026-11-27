import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'session_cache.dart';

/// Account types a user can register as.
///
/// Values match the `user_role` enum in the `profiles` table.
enum AppRole {
  customer('customer', 'Customer'),
  shopper('shopper', 'Shopper');

  const AppRole(this.apiValue, this.label);

  final String apiValue;
  final String label;

  bool get isShopper => this == AppRole.shopper;
}

/// The authenticated user as shown throughout the app.
class AppUser {
  const AppUser({
    required this.id,
    required this.fullName,
    required this.phone,
    required this.role,
  });

  final String id;
  final String fullName;
  final String phone;
  final AppRole role;

  bool get isShopper => role.isShopper;
}

/// Wraps all Supabase auth + profile operations.
///
/// Users sign in with a phone number and password. The phone number IS the
/// account identity: it is stored as the auth `phone` in E.164 form
/// (`+251XXXXXXXXX`) via the phone provider, and no email is ever requested
/// or derived. Profiles live in the `profiles` table, which is populated
/// automatically for every auth user.
class AuthService {
  AuthService(this._client, {SessionCache? cache})
      : _cache = cache ?? SessionCache();

  final SupabaseClient _client;

  /// Durable cache of the last-known signed-in profile, used to reopen the app
  /// offline after a successful login.
  final SessionCache _cache;

  static final RegExp _nonDigits = RegExp(r'[^\d]');

  /// A valid, fully-qualified Ethiopian mobile number in canonical form:
  /// country code `251`, a mobile prefix (`9` or `7`) and 8 more digits.
  static final RegExp _canonicalEthiopianPhone = RegExp(r'^251[97]\d{8}$');

  /// Normalizes an Ethiopian phone number to the canonical international form
  /// `251XXXXXXXXX` (12 digits) used as the authentication identity.
  ///
  /// Accepts the common ways a number is written in Ethiopia:
  /// * local/national: `09XXXXXXXX`, `07XXXXXXXX`, `9XXXXXXXX`, `7XXXXXXXX`
  /// * international: `+2519XXXXXXXX`, `2519XXXXXXXX`, `002519XXXXXXXX`
  ///   (and the `7` prefix equivalents)
  ///
  /// Digits and `+`/spaces/dashes are tolerated. Anything that is not a
  /// recognizable Ethiopian mobile number is returned as bare digits so
  /// unrelated callers (e.g. customer phone keys) keep their previous behavior.
  static String normalizePhone(String phone) {
    var digits = phone.replaceAll(_nonDigits, '');

    // International access prefix: 00251... -> 251...
    if (digits.length > 12 && digits.startsWith('00')) {
      digits = digits.substring(2);
    }

    // Local/national format with a leading trunk 0: 09XXXXXXXX -> 2519XXXXXXX
    if (digits.length == 10 && digits.startsWith('0')) {
      return '251${digits.substring(1)}';
    }
    // National significant number without the trunk 0: 9XXXXXXXX -> 2519XXXXXXX
    if (digits.length == 9 && (digits.startsWith('9') || digits.startsWith('7'))) {
      return '251$digits';
    }
    return digits;
  }

  /// Whether [phone] normalizes to a complete Ethiopian mobile number.
  static bool isValidPhone(String phone) =>
      _canonicalEthiopianPhone.hasMatch(normalizePhone(phone));

  /// Converts a phone number to the E.164 form Supabase's phone auth expects,
  /// e.g. `0912345678` -> `+251912345678`.
  static String toE164(String phone) {
    final normalized = normalizePhone(phone);
    return normalized.isEmpty ? normalized : '+$normalized';
  }

  /// Formats a stored phone number for display, e.g. `251912345678` ->
  /// `+251912345678`. Storage stays in the consistent `251...` format.
  static String formatPhoneForDisplay(String phone) {
    final digits = phone.replaceAll(_nonDigits, '');
    if (digits.isEmpty) return phone;
    return '+$digits';
  }

  /// Restores the persisted session, if any.
  ///
  /// Returns `null` when there is no active session (or no profile linked to
  /// the signed-in user).
  Future<AppUser?> restoreSession() async {
    try {
      final session = _client.auth.currentSession;
      final user = session?.user;
      if (user == null) return null;
      return await _loadProfileWithCache(user.id, user)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      return null;
    }
  }

  /// Loads the profile for a freshly signed-in user.
  Future<AppUser?> profileForUser(User? user) async {
    if (user == null) return null;
    return _loadProfileWithCache(user.id, user);
  }

  /// Signs an existing user in with their phone number and password.
  Future<AppUser> signIn({
    required String phone,
    required String password,
  }) async {
    if (!isValidPhone(phone)) {
      throw const AuthException(
        'Enter a valid Ethiopian phone number, e.g. 0912345678.',
      );
    }
    final response = await _client.auth.signInWithPassword(
      phone: toE164(phone),
      password: password,
    );

    final user = response.user;
    if (user == null) {
      throw const AuthException('Unable to sign in. Please try again.');
    }
    return _loadProfileWithCache(user.id, user);
  }

  /// Creates a new account and returns the signed-in user.
  ///
  /// The `handle_new_user` database trigger mirrors `phone`, `full_name` and
  /// the chosen role into the `profiles` table, so no manual insert is needed.
  Future<AppUser> signUp({
    required String phone,
    required String password,
    required String fullName,
    required AppRole role,
  }) async {
    if (!isValidPhone(phone)) {
      throw const AuthException(
        'Enter a valid Ethiopian phone number, e.g. 0912345678.',
      );
    }
    final response = await _client.auth.signUp(
      phone: toE164(phone),
      password: password,
      data: {
        'phone': normalizePhone(phone),
        'full_name': fullName.trim(),
        'object_type': role.apiValue,
        'is_shopper': role.isShopper,
      },
    );

    final signedUpUser = response.user;
    if (response.session == null || signedUpUser == null) {
      throw const AuthException(
        'Account created, but it still needs to be confirmed before you can '
        'sign in.',
      );
    }
    // The `handle_new_user` trigger mirrors these fields into `profiles`. We
    // build the AppUser from the values just submitted instead of re-reading
    // the row, which removes a full network round-trip from sign-up.
    final trimmedName = fullName.trim();
    final canonicalPhone = normalizePhone(phone);
    final user = AppUser(
      id: signedUpUser.id,
      fullName: trimmedName.isNotEmpty ? trimmedName : canonicalPhone,
      phone: canonicalPhone,
      role: role,
    );
    await _cacheProfile(user);
    return user;
  }

  Future<void> signOut() async {
    await _cache.clear();
    await _client.auth.signOut();
  }

  /// The password-reset Edge Function name (public: the user is signed out).
  static const passwordResetFunction = 'password-reset';

  /// Sends a 6-digit reset code to the shopkeeper's linked Telegram chat.
  Future<void> sendPasswordResetCode(String phone) async {
    if (!isValidPhone(phone)) {
      throw const PasswordResetException(
        'INVALID_PHONE',
        'Enter a valid Ethiopian phone number, e.g. 0912345678.',
      );
    }
    await _invokePasswordReset({
      'action': 'send',
      'phone': toE164(phone),
    });
  }

  /// Checks the Telegram code and changes the password for [phone].
  ///
  /// The code is single-use and expires after 5 minutes on the server. After a
  /// successful change the user signs in normally with the new password.
  Future<void> confirmPasswordReset({
    required String phone,
    required String code,
    required String newPassword,
  }) async {
    if (!isValidPhone(phone)) {
      throw const PasswordResetException(
        'INVALID_PHONE',
        'Enter a valid Ethiopian phone number, e.g. 0912345678.',
      );
    }
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      throw const PasswordResetException(
        'INVALID_CODE',
        'Enter the 6-digit code.',
      );
    }
    if (!RegExp(r'^\d{6}$').hasMatch(newPassword)) {
      throw const PasswordResetException(
        'INVALID_PASSWORD',
        'Your password must be exactly 6 digits.',
      );
    }
    await _invokePasswordReset({
      'action': 'confirm',
      'phone': toE164(phone),
      'code': code,
      'new_password': newPassword,
    });
  }

  Future<void> _invokePasswordReset(Map<String, dynamic> body) async {
    try {
      final response = await _client.functions.invoke(
        passwordResetFunction,
        body: body,
      );
      final data = _resetBody(response.data);
      if (response.status < 200 || response.status >= 300 || data['ok'] == false) {
        throw PasswordResetException(
          (data['code'] ?? 'RESET_FAILED').toString(),
          (data['message'] ?? 'Could not reset your password.').toString(),
        );
      }
    } on FunctionException catch (error) {
      // A transport failure is reported by FunctionsClient as a
      // FunctionsFetchException with status 0, not as a generic error.
      if (error.status == 0) {
        throw const PasswordResetException(
          'OFFLINE',
          'No internet connection. Connect and try again.',
        );
      }
      final data = _resetBody(error.details);
      throw PasswordResetException(
        (data['code'] ?? 'RESET_FAILED').toString(),
        (data['message'] ?? 'Could not reset your password.').toString(),
      );
    } on PasswordResetException {
      rethrow;
    } catch (_) {
      throw const PasswordResetException(
        'OFFLINE',
        'No internet connection. Connect and try again.',
      );
    }
  }

  /// Function responses may arrive as a decoded map or a raw JSON string.
  Map<String, dynamic> _resetBody(dynamic value) {
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is String && value.isNotEmpty) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {
        // Fall through to the generic error below.
      }
    }
    return const <String, dynamic>{};
  }

  /// Updates the signed-in user's editable profile fields.
  ///
  /// Only [fullName] is accepted: the phone number is the linking key for a
  /// customer's credit history (and the auth identity), so it is never sent
  /// here and can only be changed through a verified flow (blocked by the
  /// `prevent_unverified_phone_change` trigger at the database level). RLS
  /// (`profiles_update_own`) restricts the write to the user's own row.
  Future<AppUser> updateProfile({required String fullName}) async {
    final trimmed = fullName.trim();
    if (trimmed.isEmpty) {
      throw const AuthException('Full name is required.');
    }
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AuthException(
        'You must be signed in to update your profile.',
      );
    }
    final row = await _client
        .from('profiles')
        .update({'full_name': trimmed})
        .eq('id', user.id)
        .select('id, full_name, phone, object_type, is_shopper')
        .single();
    return _mapProfile(row, user);
  }

  Future<AppUser> _loadProfile(String userId, User user) async {
    final profile = await _client
        .from('profiles')
        .select('id, full_name, phone, object_type, is_shopper')
        .eq('id', userId)
        .maybeSingle();

    if (profile == null) {
      throw const AuthException(
        'Account found but no profile is linked to it. Please contact support.',
      );
    }

    return _mapProfile(profile, user);
  }

  /// Loads the profile and caches it for offline reopen. When the network is
  /// unavailable, falls back to the last cached profile for the same user so a
  /// previously signed-in shopkeeper can open Dube without internet.
  Future<AppUser> _loadProfileWithCache(String userId, User user) async {
    // Return the cached profile instantly when available, and refresh it in the
    // background so startup never waits on the network.
    final cached = await _loadCachedProfile(userId);
    if (cached != null) {
      unawaited(() async {
        try {
          final profile = await _loadProfile(userId, user)
              .timeout(const Duration(seconds: 3));
          await _cacheProfile(profile);
        } catch (_) {
          // Keep the cached profile; a stale profile is better than a slow start.
        }
      }());
      return cached;
    }
    final profile = await _loadProfile(userId, user)
        .timeout(const Duration(seconds: 3));
    await _cacheProfile(profile);
    return profile;
  }

  Future<void> _cacheProfile(AppUser user) async {
    await _cache.write(SessionCache.profileKey, {
      'id': user.id,
      'full_name': user.fullName,
      'phone': user.phone,
      'role': user.role.apiValue,
    });
  }

  Future<AppUser?> _loadCachedProfile(String userId) async {
    final data = await _cache.read(SessionCache.profileKey);
    if (data == null || data['id'] != userId) return null;
    final role = data['role'] == AppRole.shopper.apiValue
        ? AppRole.shopper
        : AppRole.customer;
    return AppUser(
      id: userId,
      fullName: (data['full_name']?.toString() ?? '').trim(),
      phone: (data['phone']?.toString() ?? '').trim(),
      role: role,
    );
  }

  AppUser _mapProfile(Map<String, dynamic> profile, User user) {
    final metaPhone =
        user.userMetadata?['phone']?.toString() ?? user.phone ?? '';
    final objectType = profile['object_type']?.toString();
    final isShopper =
        profile['is_shopper'] == true || objectType == AppRole.shopper.apiValue;

    final phone = (profile['phone']?.toString() ?? metaPhone).trim();
    final fullName = (profile['full_name']?.toString() ?? '').trim();

    return AppUser(
      id: user.id,
      fullName: fullName.isNotEmpty ? fullName : phone,
      phone: phone,
      role: isShopper ? AppRole.shopper : AppRole.customer,
    );
  }
}

/// Error from the password-reset Edge Function, with a stable machine code so
/// the UI can show a localized message in English or Amharic.
class PasswordResetException implements Exception {
  const PasswordResetException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'PasswordResetException($code: $message)';
}

/// Maps raw Supabase auth errors to a localization key.
///
/// The returned value is a stable `DubeStrings` key (e.g.
/// `errInvalidCredentials`); callers should resolve it with `strings.tr(...)`.
/// Unrecognized errors fall through as the raw message, which `tr` returns
/// unchanged, so the user still sees something useful.
String friendlyAuthMessage(AuthException error) {
  final message = error.message.toLowerCase();

  if (message.contains('invalid login credentials') ||
      message.contains('invalid email') ||
      message.contains('invalid password')) {
    return 'errInvalidCredentials';
  }
  if (message.contains('already registered') ||
      message.contains('already has an account') ||
      message.contains('duplicate') ||
      message.contains('profiles_phone_key') ||
      message.contains('database error saving new user')) {
    return 'errAlreadyRegistered';
  }
  if (message.contains('not confirmed') ||
      message.contains('email not verified') ||
      message.contains('phone not confirmed')) {
    return 'errNotConfirmed';
  }
  if (message.contains('rate limit') || message.contains('too many')) {
    return 'errTooManyAttempts';
  }

  return error.message;
}
