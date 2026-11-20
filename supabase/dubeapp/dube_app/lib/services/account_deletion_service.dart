import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_transaction_store.dart';

/// Exception thrown during account deletion.
class AccountDeletionException implements Exception {
  AccountDeletionException(this.message, {this.code});

  final String message;
  final String? code;

  @override
  String toString() => message;
}

/// Manages secure account deletion for authenticated users.
///
/// The deletion process:
/// 1. Verifies the user is authenticated
/// 2. Refuses to run while the device is offline
/// 3. Refuses to run while there are unsynchronized local records (they would
///    otherwise be silently destroyed)
/// 4. Re-authenticates with the user's password (a recent, correct password
///    must be provided — this doubles as Supabase's "recent login" guard)
/// 5. Calls the backend `delete_account_data` RPC. The RPC derives the target
///    user exclusively from `auth.uid()` and is a single atomic transaction, so
///    no client-supplied identifier is ever trusted and no partial deletion can
///    occur. It deletes personal data (notifications, device tokens, profile,
///    auth account) and only severs links to shop financial records.
/// 6. Clears the local offline queue and signs out.
///
/// On any failure before the RPC succeeds the user's account and local data are
/// untouched. The operation is not reversible.
class AccountDeletionService {
  AccountDeletionService(
    this._client, {
    OfflineTransactionStore? offlineStore,
    String? rpcName,
    Future<bool> Function()? connectivityCheck,
  })  : _offlineStore = offlineStore,
        _rpcName = rpcName ?? 'delete_account_data',
        _connectivityCheck = connectivityCheck ?? _defaultConnectivityCheck;

  final SupabaseClient _client;
  final OfflineTransactionStore? _offlineStore;
  final String _rpcName;
  final Future<bool> Function() _connectivityCheck;

  /// Deletes the currently authenticated user's account.
  ///
  /// Requires [password] so the caller proves ownership of the account right
  /// before the irreversible deletion happens.
  ///
  /// Throws [AccountDeletionException] with one of these codes:
  /// - `NOT_AUTHENTICATED` — no session at all
  /// - `OFFLINE` — no network connection detected
  /// - `PENDING_SYNC` — local records still need to reach Supabase
  /// - `REAUTH_FAILED` — the password is wrong (nothing was deleted)
  /// - `DELETION_FAILED` — the backend rejected or failed the deletion
  /// - `NETWORK` — the request could not reach the server
  ///
  /// On success the backend account is gone and the local session + offline
  /// queue are cleared. The caller should navigate to the login screen.
  Future<void> deleteCurrentUserAccount({required String password}) async {
    if (getCurrentUserId() == null) {
      throw AccountDeletionException(
        'Not authenticated. Cannot delete account.',
        code: 'NOT_AUTHENTICATED',
      );
    }

    final online = await _checkOnline();
    if (!online) {
      throw AccountDeletionException(
        'No internet connection. Connect to the internet before deleting '
        'your account.',
        code: 'OFFLINE',
      );
    }

    await _assertNoPendingSync();

    await reauthenticate(password);

    await _deleteOnBackend();

    await _clearLocalData();

    await _signOutLocal();
  }

  /// The id of the current session, if any.
  ///
  /// Kept as a separate method so unit tests can override it without talking
  /// to Supabase.
  @protected
  String? getCurrentUserId() => _client.auth.currentUser?.id;

  /// Re-authenticates [password] against the current account.
  ///
  /// Separated out so tests can substitute their own behavior.
  @protected
  Future<void> reauthenticate(String password) async {
    final phone = _client.auth.currentUser?.phone;
    if (phone == null || phone.isEmpty) {
      throw AccountDeletionException(
        'Account has no recoverable phone number for re-authentication.',
        code: 'REAUTH_FAILED',
      );
    }
    try {
      await _client.auth.signInWithPassword(phone: phone, password: password);
    } on AuthException {
      throw AccountDeletionException(
        'Incorrect password. Enter the correct password to delete your '
        'account.',
        code: 'REAUTH_FAILED',
      );
    }
  }

  Future<bool> _checkOnline() async {
    try {
      return await _connectivityCheck();
    } catch (_) {
      // If the connectivity plugin is unavailable (e.g. on a test host),
      // assume the network is reachable rather than blocking deletion.
      return true;
    }
  }

  Future<void> _assertNoPendingSync() async {
    final store = _offlineStore;
    if (store == null) return;
    final unsynced = await store.getUnsynced();
    final unsyncedPayments = await store.getUnsyncedPayments();
    if (unsynced.isNotEmpty || unsyncedPayments.isNotEmpty) {
      throw AccountDeletionException(
        'You have unsynchronized transactions. '
        'Synchronize them before deleting your account.',
        code: 'PENDING_SYNC',
      );
    }
  }

  Future<void> _deleteOnBackend() async {
    try {
      await _client.rpc(_rpcName);
    } on PostgrestException catch (e) {
      final message = e.message.toLowerCase();
      final code = e.code?.toUpperCase() ?? '';
      if (code == 'PGRST204' ||
          code == 'PGRST301' ||
          code == '401' ||
          message.contains('not authenticated') ||
          message.contains('jwt')) {
        throw AccountDeletionException(
          'Not authenticated. Cannot delete account.',
          code: 'NOT_AUTHENTICATED',
        );
      }
      throw AccountDeletionException(
        'Failed to delete account: ${e.message}',
        code: 'DELETION_FAILED',
      );
    } on SocketException {
      throw AccountDeletionException(
        'Network error while deleting your account.',
        code: 'NETWORK',
      );
    } on TimeoutException {
      throw AccountDeletionException(
        'Network error while deleting your account.',
        code: 'NETWORK',
      );
    } catch (e) {
      throw AccountDeletionException(
        'Failed to delete account: $e',
        code: 'DELETION_FAILED',
      );
    }
  }

  Future<void> _clearLocalData() async {
    final store = _offlineStore;
    if (store == null) return;
    try {
      await store.clear();
    } catch (_) {
      // The backend account is already gone; local cleanup is best effort.
    }
  }

  Future<void> _signOutLocal() async {
    try {
      await _client.auth.signOut();
    } catch (_) {
      // The auth user was deleted server-side, so the session is already
      // invalid; sign-out may fail, but the local session must still be
      // considered finished.
    }
  }

  static Future<bool> _defaultConnectivityCheck() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.isNotEmpty && !results.contains(ConnectivityResult.none);
    } catch (_) {
      return true;
    }
  }
}
