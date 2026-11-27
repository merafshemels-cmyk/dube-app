import 'dart:async';
import 'dart:io';

import 'package:dube_app/models/local_payment.dart';
import 'package:dube_app/models/local_transaction.dart';
import 'package:dube_app/services/auth_service.dart';
import 'package:dube_app/services/offline_transaction_store.dart';
import 'package:dube_app/services/session_cache.dart';
import 'package:dube_app/services/sync_service.dart';
import 'package:dube_app/services/transaction_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A local HTTP server that always answers `500`, so every Supabase request
/// fails *without* touching the network. This simulates the device being
/// offline (or the connection being dead) for the read fall-backs under test.
Future<HttpServer> startFailingServer() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) {
    request.response
      ..statusCode = HttpStatus.internalServerError
      ..write('offline')
      ..close();
  });
  return server;
}

/// A server that accepts the connection but never answers, so any network
/// attempt would stall until a timeout fires.
Future<HttpServer> startHangingServer() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((_) {});
  return server;
}

class _OfflineSync extends SyncService {
  _OfflineSync(SupabaseClient client)
      : super(
          client,
          OfflineTransactionStore(path: ':memory:'),
          connectivityStream: const Stream<bool>.empty(),
          uploader: (_) async => <String, dynamic>{},
          paymentUploader: (_) async => <String, dynamic>{},
        );

  @override
  bool get isOnline => false;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory tempDir;
  late HttpServer server;
  late SupabaseClient client;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('dube_open_test_');
    server = await startFailingServer();
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  });

  tearDown(() async {
    await server.close(force: true);
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {
      // Windows may briefly hold the SQLite file.
    }
  });

  group('SessionCache', () {
    test('round-trips and clears the cached profile and shop', () async {
      final cache = SessionCache();
      await cache.write(SessionCache.profileKey, {
        'id': 'u1',
        'full_name': 'Abebe',
        'phone': '251911111111',
        'role': 'shopper',
      });
      await cache.write(SessionCache.shopKey('u1'), {
        'id': 'shop-1',
        'name': 'My Shop',
      });

      expect((await cache.read(SessionCache.profileKey))?['id'], 'u1');
      expect((await cache.read(SessionCache.shopKey('u1')))?['name'], 'My Shop');

      await cache.clear();

      expect(await cache.read(SessionCache.profileKey), isNull);
      expect(await cache.read(SessionCache.shopKey('u1')), isNull);
    });
  });

  group('offline reopen', () {
    test('AuthService falls back to the cached profile when offline', () async {
      await SessionCache().write(SessionCache.profileKey, {
        'id': 'u1',
        'full_name': 'Abebe Kebede',
        'phone': '251911111111',
        'role': 'shopper',
      });

      final auth = AuthService(client);
      final user = await auth.profileForUser(User.fromJson({
        'id': 'u1',
        'phone': '+251911111111',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      }));

      expect(user, isNotNull);
      expect(user!.id, 'u1');
      expect(user.fullName, 'Abebe Kebede');
      expect(user.role, AppRole.shopper);
      expect(user.isShopper, isTrue);
    });

    test('AuthService returns null for a different cached user', () async {
      await SessionCache().write(SessionCache.profileKey, {
        'id': 'someone-else',
        'full_name': 'Other',
        'phone': '251900000000',
        'role': 'shopper',
      });

      final auth = AuthService(client);
      await expectLater(
        auth.profileForUser(User.fromJson({
          'id': 'u1',
          'phone': '+251911111111',
          'created_at': DateTime.now().toUtc().toIso8601String(),
        })),
        throwsA(isA<Exception>()),
      );
    });

    test('TransactionService.fetchShop falls back to the cached shop offline',
        () async {
      await SessionCache().write(SessionCache.shopKey('u1'), {
        'id': 'shop-1',
        'name': 'Cached Shop',
      });

      final service = TransactionService(client);
      final shop = await service.fetchShop('u1');

      expect(shop, isNotNull);
      expect(shop!.id, 'shop-1');
      expect(shop.name, 'Cached Shop');
    });

    test('TransactionService.fetchCustomers keeps local pending sales offline',
        () async {
      final store = OfflineTransactionStore(
          path: p.join(tempDir.path, 'dube_offline.db'));
      await store.ensureOpened();
      await store.insertPending(LocalTransaction(
        localTransactionId: 'local-1',
        shopId: 'shop-1',
        customerName: 'Abebe',
        customerPhone: '251911111111',
        productName: 'Sugar',
        quantity: 2,
        unitPrice: 250,
        totalPrice: 500,
        createdAt: DateTime.now(),
        syncStatus: SyncStatus.pendingSync,
        retryCount: 0,
      ));

      final service = TransactionService(client, offlineStore: store);
      final customers = await service.fetchCustomers('shop-1');

      expect(customers, hasLength(1));
      expect(customers.single.transactions.single.id, 'local-1');
      expect(customers.single.transactions.single.isLocalOnly, isTrue);
      await store.close();
    });

    test('TransactionService.fetchPayments keeps local pending payments offline',
        () async {
      final store = OfflineTransactionStore(
          path: p.join(tempDir.path, 'dube_offline.db'));
      await store.ensureOpened();
      await store.insertPendingPayment(LocalPayment(
        localPaymentId: 'pay-local-1',
        shopId: 'shop-1',
        customerName: 'Abebe',
        customerPhone: '251911111111',
        amount: 200,
        paymentMethod: PaymentMethod.cash,
        createdAt: DateTime.now(),
        syncStatus: SyncStatus.pendingSync,
        retryCount: 0,
      ));

      final service = TransactionService(client, offlineStore: store);
      final payments = await service.fetchPayments('shop-1');

      expect(payments, hasLength(1));
      expect(payments.single.id, 'pay-local-1');
      expect(payments.single.isLocalOnly, isTrue);
      await store.close();
    });

    test('cached shop data is returned instantly when offline', () async {
      final hanging = await startHangingServer();
      addTearDown(() => hanging.close(force: true));
      final offlineClient = SupabaseClient(
        'http://127.0.0.1:${hanging.port}',
        'anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );

      await SessionCache().write('dube.session.customers.shop-1', {
        'transactions': [
          {
            'id': 't-cached',
            'shop_id': 'shop-1',
            'customer_id': null,
            'customer_name': 'Cached Abebe',
            'customer_phone': '251911111111',
            'product_name': 'Sugar',
            'quantity': 2,
            'unit_price': 250,
            'total_price': 500,
            'payment_status': 'unpaid',
            'created_at': DateTime.now().toUtc().toIso8601String(),
          },
        ],
        'payments': [],
      });

      final service = TransactionService(
        offlineClient,
        syncService: _OfflineSync(offlineClient),
      );
      final sw = Stopwatch()..start();
      final customers = await service.fetchCustomers('shop-1');

      // The hanging server would take seconds to answer. Offline must not wait.
      expect(sw.elapsedMilliseconds, lessThan(1000));
      expect(customers, hasLength(1));
      expect(customers.single.transactions.single.customerName, 'Cached Abebe');
    });
  });
}
