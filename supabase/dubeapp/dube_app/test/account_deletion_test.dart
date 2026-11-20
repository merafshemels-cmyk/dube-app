import 'dart:io';

import 'live_test_gate.dart';
import 'package:dube_app/models/local_transaction.dart';
import 'package:dube_app/services/account_deletion_service.dart';
import 'package:dube_app/services/auth_service.dart';
import 'package:dube_app/services/offline_transaction_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Live integration tests for account deletion against a real Supabase
/// project.
///
/// Every scenario creates throwaway users and verifies real database behavior:
///   1. A customer can delete their own account (password re-auth)
///   2. Deletion is refused without a session
///   3. A wrong password never starts the deletion
///   4. Deletion is refused while offline
///   5. Unsynchronized local records block deletion
///   6. Notifications and device tokens are removed
///   7. OTP verification records are removed
///   8. A shop owner's shop, ledger, credits and transactions are preserved
///      (orphaned, not destroyed)
///   9. A customer's financial records are unlinked but preserved
///  10. Only the authenticated user is affected (RLS equivalent on the RPC)
///  11. Deleting twice fails with NOT_AUTHENTICATED
///  12. A backend failure leaves the account intact
///  13. Local offline data is cleared after a successful deletion
///
/// Test data is created in throwaway accounts and removed in [tearDownAll].
///
/// These tests WRITE to a real database and are DISABLED BY DEFAULT. They only
/// run with `--dart-define=RUN_LIVE_TESTS=true`, and even then they refuse to
/// run against the production project (see `live_test_gate.dart`). Use a
/// separate development Supabase project for live runs. The credentials are
/// read from SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY / SUPABASE_SECRET_KEY
/// (env or the repo's `.env` file).
void main() {
  if (!runLiveTests) {
    test(
      'live account-deletion tests are disabled by default',
      () => fail('must not run without explicit opt-in'),
      skip: liveTestsSkipReason,
    );
    return;
  }

  final env = _readConfig() ?? const <String, String>{};
  final enabled = env.isNotEmpty;

  late SupabaseClient admin;
  late SupabaseClient anon;

  final createdUserIds = <String>[];
  final createdTransactionIds = <String>[];
  final createdPaymentIds = <String>[];
  final createdShopIds = <String>[];
  final createdCustomerIds = <String>[];
  final createdOtpPhones = <String>[];

  if (enabled) {
    admin = SupabaseClient(
      env['SUPABASE_URL']!,
      env['SUPABASE_SECRET_KEY']!,
      authOptions: AuthClientOptions(
        autoRefreshToken: false,
        pkceAsyncStorage: _MemoryAsyncStorage(),
      ),
    );
    anon = SupabaseClient(
      env['SUPABASE_URL']!,
      env['SUPABASE_PUBLISHABLE_KEY']!,
      authOptions: AuthClientOptions(
        autoRefreshToken: false,
        pkceAsyncStorage: _MemoryAsyncStorage(),
      ),
    );
  }

  String normalize(String phone) => AuthService.normalizePhone(phone);

  Future<_TestUser> createTestUser({
    required String name,
    required bool isShopper,
    int seed = 0,
  }) async {
    final timestamp = DateTime.now().millisecondsSinceEpoch + seed;
    final digits = timestamp.toString();
    final tail = digits.length > 8
        ? digits.substring(digits.length - 8)
        : digits.padLeft(8, '0');
    final phone = normalize('09$tail');
    final response = await admin.auth.admin.createUser(
      AdminUserAttributes(
        phone: '+$phone',
        password: _password,
        userMetadata: {
          'phone': phone,
          'full_name': name,
          'object_type': isShopper ? 'shopper' : 'customer',
          'is_shopper': isShopper,
        },
        phoneConfirm: true,
      ),
    );
    final userId = response.user!.id;
    createdUserIds.add(userId);
    return _TestUser(userId, phone);
  }

  Future<void> signIn(_TestUser user) async {
    await anon.auth.signInWithPassword(phone: '+${user.phone}', password: _password);
  }

  Future<String> fetchShopFor(String ownerId) async {
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (DateTime.now().isBefore(deadline)) {
      final rows = await admin.from('shops').select('id').eq('owner_id', ownerId);
      if (rows.isNotEmpty) {
        final shopId = rows.first['id'] as String;
        createdShopIds.add(shopId);
        return shopId;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    fail('shop was not auto-created for owner $ownerId');
  }

  Future<bool> authUserExists(String id) async {
    try {
      final result = await admin.auth.admin.getUserById(id);
      return result.user != null;
    } on AuthApiException {
      return false;
    }
  }

  Future<bool> profileExists(String id) async {
    final rows = await admin.from('profiles').select('id').eq('id', id);
    return rows.isNotEmpty;
  }

  setUpAll(() async {
    if (!enabled) {
      throw StateError(
          'RUN_LIVE_TESTS is enabled but SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY'
          ' / SUPABASE_SECRET_KEY (.env) are missing or incomplete. Point them '
          'at a NON-production Supabase project.');
    }
    ensureSafeLiveTestTarget(env['SUPABASE_URL']!);
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  tearDownAll(() async {
    if (!enabled) return;
    for (final phone in createdOtpPhones) {
      try {
        await admin.from('otp_verifications').delete().eq('phone', phone);
      } catch (_) {}
    }
    for (final id in createdPaymentIds) {
      try {
        await admin.from('payments').delete().eq('id', id);
      } catch (_) {}
    }
    for (final id in createdTransactionIds) {
      try {
        await admin.from('transactions').delete().eq('id', id);
      } catch (_) {}
    }
    for (final id in createdCustomerIds) {
      try {
        await admin.from('customers').delete().eq('id', id);
      } catch (_) {}
    }
    for (final id in createdShopIds) {
      try {
        await admin.from('shops').delete().eq('id', id);
      } catch (_) {}
    }
    for (final id in createdUserIds) {
      try {
        await admin.from('profiles').delete().eq('id', id);
      } catch (_) {}
    }
    for (final id in createdUserIds) {
      try {
        await admin.auth.admin.deleteUser(id);
      } catch (_) {}
    }
    createdOtpPhones.clear();
    createdPaymentIds.clear();
    createdTransactionIds.clear();
    createdCustomerIds.clear();
    createdShopIds.clear();
    createdUserIds.clear();
  });

  group('Account Deletion', () {
    test('Test 1 — a customer deletes their own account with their password',
        () async {
      final user = await createTestUser(
          name: 'AD Customer 1', isShopper: false, seed: 1000);
      await signIn(user);
      expect(anon.auth.currentUser?.id, user.userId);

      final service = AccountDeletionService(anon);
      await service.deleteCurrentUserAccount(password: _password);

      expect(anon.auth.currentUser, isNull, reason: 'session must be cleared');
      expect(await profileExists(user.userId), isFalse,
          reason: 'profile must be deleted');
      expect(await authUserExists(user.userId), isFalse,
          reason: 'the auth account must be gone');

      var signedInAfterDeletion = false;
      try {
        final retry = await anon.auth.signInWithPassword(
            phone: '+${user.phone}', password: _password);
        signedInAfterDeletion = retry.user != null;
      } on AuthApiException {
        signedInAfterDeletion = false;
      }
      expect(signedInAfterDeletion, isFalse,
          reason: 'the deleted customer must not be able to sign in again');
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Test 2 — deletion is refused without a session', () async {
      await anon.auth.signOut();
      final service = AccountDeletionService(anon);
      await expectLater(
        service.deleteCurrentUserAccount(password: _password),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'NOT_AUTHENTICATED',
        )),
      );
    });

    test('Test 3 — a wrong password never starts the deletion', () async {
      final user = await createTestUser(
          name: 'AD Customer 2', isShopper: false, seed: 2000);
      await signIn(user);
      final service = AccountDeletionService(anon);

      await expectLater(
        service.deleteCurrentUserAccount(password: 'definitely-wrong'),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'REAUTH_FAILED',
        )),
      );

      expect(await profileExists(user.userId), isTrue,
          reason: 'a bad password must leave the account intact');
      expect(await authUserExists(user.userId), isTrue,
          reason: 'the auth account must survive a bad password');
      expect(anon.auth.currentUser?.id, user.userId,
          reason: 'the user must stay signed in');
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Test 4 — deletion is refused while offline', () async {
      final user = await createTestUser(
          name: 'AD Customer 3', isShopper: false, seed: 3000);
      await signIn(user);
      final service = AccountDeletionService(
        anon,
        connectivityCheck: () async => false,
      );

      await expectLater(
        service.deleteCurrentUserAccount(password: _password),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'OFFLINE',
        )),
      );
      expect(await profileExists(user.userId), isTrue,
          reason: 'offline deletion attempt must not delete anything');
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Test 5 — unsynchronized local records block deletion', () async {
      final user = await createTestUser(
          name: 'AD Customer 4', isShopper: false, seed: 4000);
      await signIn(user);

      final dir = Directory.systemTemp.createTempSync('dube_ad_pending_');
      addTearDown(() {
        try {
          dir.deleteSync(recursive: true);
        } catch (_) {}
      });
      final store =
          OfflineTransactionStore(path: p.join(dir.path, 'pending.db'));
      await store.ensureOpened();
      addTearDown(() async {
        try {
          await store.close();
        } catch (_) {}
      });
      await store.insertPending(_localTransaction());

      final service = AccountDeletionService(anon, offlineStore: store);
      await expectLater(
        service.deleteCurrentUserAccount(password: _password),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'PENDING_SYNC',
        )),
      );
      expect(await store.getUnsynced(), isNotEmpty,
          reason: 'the local record must survive a blocked deletion');
      expect(await profileExists(user.userId), isTrue,
          reason: 'no server deletion may happen while sync is pending');
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Test 6 — notifications, device tokens and OTP rows are removed',
        () async {
      final user = await createTestUser(
          name: 'AD Notify 1', isShopper: false, seed: 5000);
      await signIn(user);

      await admin.from('notifications').insert({
        'user_id': user.userId,
        'type': 'transaction_created',
        'shop_name': 'AD Shop',
        'amount': 50.0,
      });
      await admin.from('device_tokens').insert({
        'user_id': user.userId,
        'fcm_token': 'ad-token-${user.userId}',
        'platform': 'test',
      });
      await admin.from('otp_verifications').insert({
        'phone': user.phone,
        'code_hash': 'hash',
        'attempts': 0,
        'expires_at': DateTime.now()
            .toUtc()
            .add(const Duration(hours: 1))
            .toIso8601String(),
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'verified': false,
      });
      createdOtpPhones.add(user.phone);

      expect(
          (await admin.from('notifications').select().eq('user_id', user.userId))
              .length,
          1);
      expect(
          (await admin
                  .from('device_tokens')
                  .select()
                  .eq('user_id', user.userId))
              .length,
          1);
      expect(
          (await admin
                  .from('otp_verifications')
                  .select()
                  .eq('phone', user.phone))
              .length,
          1);

      final service = AccountDeletionService(anon);
      await service.deleteCurrentUserAccount(password: _password);

      expect(
          (await admin.from('notifications').select().eq('user_id', user.userId))
              .length,
          0);
      expect(
          (await admin
                  .from('device_tokens')
                  .select()
                  .eq('user_id', user.userId))
              .length,
          0);
      expect(
          (await admin
                  .from('otp_verifications')
                  .select()
                  .eq('phone', user.phone))
              .length,
          0);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Test 7 — shop owner: shop, ledger, credits and sales are preserved',
        () async {
      final owner = await createTestUser(
          name: 'AD Owner 1', isShopper: true, seed: 6000);
      final shopId = await fetchShopFor(owner.userId);
      await signIn(owner);

      final ledger = await admin.from('customers').insert({
        'user_id': owner.userId,
        'name': 'AD Ledger Customer',
        'phone': normalize('0988888888'),
      }).select();
      final customerId = (ledger as List).first['id'] as String;
      createdCustomerIds.add(customerId);

      final credit = await admin.from('credits').insert({
        'customer_id': customerId,
        'amount': 200.0,
        'due_date': '2026-09-01',
        'item': 'AD Chair',
      }).select();
      final creditId = (credit as List).first['id'] as String;

      final txn = await admin.from('transactions').insert({
        'shop_id': shopId,
        'customer_name': 'AD Ledger Customer',
        'customer_phone': normalize('0988888888'),
        'product_name': 'AD Chair',
        'quantity': 1,
        'unit_price': 200,
        'total_price': 200,
      }).select();
      final txnId = (txn as List).first['id'] as String;
      createdTransactionIds.add(txnId);

      final service = AccountDeletionService(anon);
      await service.deleteCurrentUserAccount(password: _password);

      expect(await profileExists(owner.userId), isFalse,
          reason: 'the owner profile must be deleted');

      final shops =
          await admin.from('shops').select('owner_id').eq('id', shopId);
      expect(shops.length, 1, reason: 'the shop must survive deletion');
      expect(shops.first['owner_id'], isNull,
          reason: 'the shop must be orphaned, not destroyed');

      final ledgerRows =
          await admin.from('customers').select('user_id').eq('id', customerId);
      expect(ledgerRows.length, 1,
          reason: 'the customer ledger must survive deletion');
      expect(ledgerRows.first['user_id'], isNull,
          reason: 'the ledger customer must be orphaned, not destroyed');

      expect(
          (await admin.from('credits').select('id').eq('id', creditId)).length,
          1,
          reason: 'credit records must survive deletion');
      expect(
          (await admin.from('transactions').select('id').eq('id', txnId)).length,
          1,
          reason: 'the shop sale must survive deletion');
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Test 8 — a customer\'s financial records are unlinked, not deleted',
        () async {
      final owner = await createTestUser(
          name: 'AD Owner 2', isShopper: true, seed: 7000);
      final shopId = await fetchShopFor(owner.userId);
      final customer = await createTestUser(
          name: 'AD Customer 5', isShopper: false, seed: 7001);
      await signIn(customer);

      final txn = await admin.from('transactions').insert({
        'shop_id': shopId,
        'customer_id': customer.userId,
        'customer_name': 'AD Linked Customer',
        'customer_phone': customer.phone,
        'product_name': 'AD Widget',
        'quantity': 1,
        'unit_price': 100,
        'total_price': 100,
      }).select();
      final txnId = (txn as List).first['id'] as String;
      createdTransactionIds.add(txnId);

      final pay = await admin.from('payments').insert({
        'shop_id': shopId,
        'customer_id': customer.userId,
        'customer_name': 'AD Linked Customer',
        'customer_phone': customer.phone,
        'amount': 40.0,
        'payment_method': 'cash',
      }).select();
      final payId = (pay as List).first['id'] as String;
      createdPaymentIds.add(payId);

      final service = AccountDeletionService(anon);
      await service.deleteCurrentUserAccount(password: _password);

      final txnRows =
          await admin.from('transactions').select().eq('id', txnId);
      expect(txnRows.length, 1, reason: 'the transaction must survive');
      expect(txnRows.first['customer_id'], isNull,
          reason: 'the personal link must be severed');
      expect(txnRows.first['customer_name'], 'AD Linked Customer',
          reason: 'the ledger name must be preserved');
      expect(txnRows.first['customer_phone'], customer.phone,
          reason: 'the ledger phone must be preserved');

      final payRows = await admin.from('payments').select().eq('id', payId);
      expect(payRows.length, 1, reason: 'the payment must survive');
      expect(payRows.first['customer_id'], isNull,
          reason: 'the payment link must be severed');
      expect(payRows.first['amount'], 40.0);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Test 9 — deleting one user never affects another user', () async {
      final userA = await createTestUser(
          name: 'AD Customer 6', isShopper: false, seed: 8000);
      final userB = await createTestUser(
          name: 'AD Customer 7', isShopper: false, seed: 8001);

      await signIn(userA);
      final service = AccountDeletionService(anon);
      await service.deleteCurrentUserAccount(password: _password);

      expect(await profileExists(userA.userId), isFalse);
      expect(await profileExists(userB.userId), isTrue,
          reason: 'the other customer must be untouched');
      expect(await authUserExists(userB.userId), isTrue,
          reason: 'the other auth account must be untouched');
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Test 10 — deleting twice fails with NOT_AUTHENTICATED', () async {
      final user = await createTestUser(
          name: 'AD Customer 8', isShopper: false, seed: 9000);
      await signIn(user);
      final service = AccountDeletionService(anon);
      await service.deleteCurrentUserAccount(password: _password);

      await expectLater(
        service.deleteCurrentUserAccount(password: _password),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'NOT_AUTHENTICATED',
        )),
      );
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Test 11 — a backend failure leaves the account intact', () async {
      final user = await createTestUser(
          name: 'AD Customer 9', isShopper: false, seed: 9500);
      await signIn(user);
      final service = AccountDeletionService(
        anon,
        rpcName: 'delete_account_data_that_does_not_exist',
      );

      await expectLater(
        service.deleteCurrentUserAccount(password: _password),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'DELETION_FAILED',
        )),
      );
      expect(await profileExists(user.userId), isTrue,
          reason: 'a failed RPC must leave the account intact');
      expect(await authUserExists(user.userId), isTrue);
      expect(anon.auth.currentUser?.id, user.userId,
          reason: 'the user must remain signed in after a failed deletion');
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('Test 12 — local offline data is cleared after a successful deletion',
        () async {
      final user = await createTestUser(
          name: 'AD Customer 10', isShopper: false, seed: 9800);
      await signIn(user);

      final dir = Directory.systemTemp.createTempSync('dube_ad_clear_');
      addTearDown(() {
        try {
          dir.deleteSync(recursive: true);
        } catch (_) {}
      });
      final store =
          OfflineTransactionStore(path: p.join(dir.path, 'clear.db'));
      await store.ensureOpened();
      addTearDown(() async {
        try {
          await store.close();
        } catch (_) {}
      });
      // A synced row is not "pending", so it does not block deletion, and we
      // can verify the local queue is wiped afterwards.
      await store.insertPending(
        _localTransaction().copyWith(syncStatus: SyncStatus.synced),
      );

      final service = AccountDeletionService(anon, offlineStore: store);
      await service.deleteCurrentUserAccount(password: _password);

      expect(await store.getUnsynced(), isEmpty);
      expect(await profileExists(user.userId), isFalse,
          reason: 'the backend deletion must still have run');
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}

const _password = 'IntegrationTest123!';

class _TestUser {
  const _TestUser(this.userId, this.phone);

  final String userId;

  /// Phone in the canonical `251...` storage format.
  final String phone;
}

LocalTransaction _localTransaction() {
  return LocalTransaction(
    localTransactionId: const Uuid().v4(),
    shopId: const Uuid().v4(),
    customerName: 'AD Pending Customer',
    customerPhone: '251911223344',
    productName: 'AD Pending Widget',
    quantity: 1,
    unitPrice: 100,
    totalPrice: 100,
    createdAt: DateTime.now().toUtc(),
    syncStatus: SyncStatus.pendingSync,
    retryCount: 0,
  );
}

class _MemoryAsyncStorage implements GotrueAsyncStorage {
  final _data = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => _data[key];

  @override
  Future<void> setItem({required String key, required String value}) async {
    _data[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    _data.remove(key);
  }
}

Map<String, String>? _readConfig() {
  final fromEnv = <String, String>{
    'SUPABASE_URL': Platform.environment['SUPABASE_URL'] ?? '',
    'SUPABASE_PUBLISHABLE_KEY':
        Platform.environment['SUPABASE_PUBLISHABLE_KEY'] ?? '',
    'SUPABASE_SECRET_KEY': Platform.environment['SUPABASE_SECRET_KEY'] ?? '',
  };
  if (fromEnv.values.every((value) => value.isNotEmpty)) return fromEnv;

  final file = File('.env');
  if (!file.existsSync()) return null;
  final result = <String, String>{};
  for (final line in file.readAsLinesSync()) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    final eq = trimmed.indexOf('=');
    if (eq <= 0) continue;
    result[trimmed.substring(0, eq).trim()] = trimmed.substring(eq + 1).trim();
  }
  if (result['SUPABASE_URL'] == null ||
      result['SUPABASE_PUBLISHABLE_KEY'] == null ||
      result['SUPABASE_SECRET_KEY'] == null) {
    return null;
  }
  return result;
}
