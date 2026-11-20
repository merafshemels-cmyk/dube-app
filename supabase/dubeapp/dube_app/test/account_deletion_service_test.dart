import 'dart:convert';
import 'dart:io';

import 'package:dube_app/models/local_payment.dart';
import 'package:dube_app/models/local_transaction.dart';
import 'package:dube_app/services/account_deletion_service.dart';
import 'package:dube_app/services/offline_transaction_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Unit tests for [AccountDeletionService].
///
/// The service talks to a local `HttpServer` (never the real project), so the
/// pre-flight guards (offline, pending sync, re-auth) and the RPC error
/// mapping are exercised deterministically without touching production data.
void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late HttpServer server;
  late int port;
  late int rpcHits;

  Future<void> startServer({
    required Map<String, int> rpcStatus,
  }) async {
    rpcHits = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    port = server.port;
    server.listen((request) async {
      final path = request.uri.path;
      try {
        if (path.startsWith('/rest/v1/rpc/')) {
          rpcHits++;
          final name = path.split('/').last;
          final status = rpcStatus[name] ?? 200;
          request.response.statusCode = status;
          request.response.headers.contentType = ContentType.json;
          if (status == 404) {
            request.response.write(jsonEncode({
              'code': 'PGRST216',
              'message': 'Could not find the function public.$name '
                  'in the schema cache',
              'details': null,
              'hint': null,
            }));
          } else if (status == 401) {
            request.response.write(jsonEncode({
              'code': 'PGRST301',
              'message': 'JWT invalid',
              'details': null,
              'hint': null,
            }));
          } else {
            request.response.write('null');
          }
        } else if (path.startsWith('/auth/v1/logout')) {
          request.response.statusCode = 200;
          request.response.headers.contentType = ContentType.json;
          request.response.write('{}');
        } else {
          request.response.statusCode = 404;
        }
      } finally {
        await request.response.close();
      }
    });
  }

  Future<void> stopServer() async {
    await server.close(force: true);
  }

  SupabaseClient buildClient() => SupabaseClient(
        'http://127.0.0.1:$port',
        'test-anon-key',
        authOptions: AuthClientOptions(
          autoRefreshToken: false,
          pkceAsyncStorage: _MemoryAsyncStorage(),
        ),
      );

  group('AccountDeletionService', () {
    tearDown(stopServer);

    test('refuses when there is no authenticated user', () async {
      await startServer(rpcStatus: const {'delete_account_data': 200});
      final service = _TestDeletionService(
        buildClient(),
        overrideUserId: null,
      );

      await expectLater(
        service.deleteCurrentUserAccount(password: 'whatever'),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'NOT_AUTHENTICATED',
        )),
      );
      expect(rpcHits, 0, reason: 'no backend call without a session');
    });

    test('refuses while the device is offline', () async {
      await startServer(rpcStatus: const {'delete_account_data': 200});
      final service = _TestDeletionService(
        buildClient(),
        connectivityCheck: () async => false,
      );

      await expectLater(
        service.deleteCurrentUserAccount(password: 'whatever'),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'OFFLINE',
        )),
      );
      expect(rpcHits, 0, reason: 'no backend call while offline');
    });

    test('refuses when a transaction is still unsynchronized', () async {
      await startServer(rpcStatus: const {'delete_account_data': 200});
      final store = OfflineTransactionStore(path: ':memory:');
      await store.ensureOpened();
      await store.insertPending(_localTransaction());
      final service = _TestDeletionService(
        buildClient(),
        offlineStore: store,
      );

      await expectLater(
        service.deleteCurrentUserAccount(password: 'whatever'),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'PENDING_SYNC',
        )),
      );
      expect(rpcHits, 0, reason: 'no backend call with pending local data');
      expect(await store.getUnsynced(), isNotEmpty,
          reason: 'local data must be untouched when deletion is blocked');
      await store.close();
    });

    test('refuses when a payment is still unsynchronized', () async {
      await startServer(rpcStatus: const {'delete_account_data': 200});
      final store = OfflineTransactionStore(path: ':memory:');
      await store.ensureOpened();
      await store.insertPendingPayment(_localPayment());
      final service = _TestDeletionService(
        buildClient(),
        offlineStore: store,
      );

      await expectLater(
        service.deleteCurrentUserAccount(password: 'whatever'),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'PENDING_SYNC',
        )),
      );
      expect(await store.getUnsyncedPayments(), isNotEmpty);
      await store.close();
    });

    test('refuses when the password is wrong (re-auth fails)', () async {
      await startServer(rpcStatus: const {'delete_account_data': 200});
      final service = _TestDeletionService(
        buildClient(),
        reauthError: AccountDeletionException(
          'Incorrect password.',
          code: 'REAUTH_FAILED',
        ),
      );

      await expectLater(
        service.deleteCurrentUserAccount(password: 'wrong'),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'REAUTH_FAILED',
        )),
      );
      expect(rpcHits, 0, reason: 'deletion must not start after a bad password');
    });

    test('maps a missing backend function to DELETION_FAILED', () async {
      await startServer(rpcStatus: const {'missing_rpc': 404});
      final service = _TestDeletionService(
        buildClient(),
        rpcName: 'missing_rpc',
      );

      await expectLater(
        service.deleteCurrentUserAccount(password: 'correct'),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'DELETION_FAILED',
        )),
      );
      expect(rpcHits, 1);
    });

    test('maps an expired-JWT backend rejection to NOT_AUTHENTICATED',
        () async {
      await startServer(rpcStatus: const {'delete_account_data': 401});
      final service = _TestDeletionService(buildClient());

      await expectLater(
        service.deleteCurrentUserAccount(password: 'correct'),
        throwsA(isA<AccountDeletionException>().having(
          (e) => e.code,
          'code',
          'NOT_AUTHENTICATED',
        )),
      );
      expect(rpcHits, 1);
    });

    test('deletes on success, clears local data and signs out', () async {
      await startServer(rpcStatus: const {'delete_account_data': 200});
      final store = _RecordingStore(':memory:');
      await store.ensureOpened();
      await store.insertPending(
        _localTransaction().copyWith(syncStatus: SyncStatus.synced),
      );
      final service = _TestDeletionService(buildClient(), offlineStore: store);

      await service.deleteCurrentUserAccount(password: 'correct');

      expect(rpcHits, 1, reason: 'the RPC must have been called exactly once');
      expect(store.cleared, isTrue,
          reason: 'local queue must be cleared after backend deletion');
      expect(await store.getUnsynced(), isEmpty);
      await store.close();
    });
  });
}

LocalTransaction _localTransaction() {
  final id = const Uuid().v4();
  return LocalTransaction(
    localTransactionId: id,
    shopId: const Uuid().v4(),
    customerName: 'Unit Test Customer',
    customerPhone: '251911223344',
    productName: 'Unit Widget',
    quantity: 1,
    unitPrice: 100,
    totalPrice: 100,
    createdAt: DateTime.now().toUtc(),
    syncStatus: SyncStatus.pendingSync,
    retryCount: 0,
  );
}

LocalPayment _localPayment() {
  return LocalPayment(
    localPaymentId: const Uuid().v4(),
    shopId: const Uuid().v4(),
    customerName: 'Unit Test Customer',
    customerPhone: '251911223344',
    amount: 50,
    paymentMethod: PaymentMethod.cash,
    createdAt: DateTime.now().toUtc(),
    syncStatus: SyncStatus.pendingSync,
    retryCount: 0,
  );
}

class _TestDeletionService extends AccountDeletionService {
  _TestDeletionService(
    super.client, {
    super.offlineStore,
    super.rpcName,
    super.connectivityCheck,
    this.overrideUserId = 'unit-test-user',
    this.reauthError,
  });

  final String? overrideUserId;
  final Object? reauthError;

  @override
  String? getCurrentUserId() => overrideUserId;

  @override
  Future<void> reauthenticate(String password) async {
    if (reauthError != null) throw reauthError!;
  }
}

class _RecordingStore extends OfflineTransactionStore {
  _RecordingStore(String path) : super(path: path);

  bool cleared = false;

  @override
  Future<void> clear() async {
    cleared = true;
    await super.clear();
  }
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
