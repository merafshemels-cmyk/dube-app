import 'dart:convert';
import 'dart:io';

import 'live_test_gate.dart';
import 'package:dube_app/services/auth_service.dart';
import 'package:dube_app/services/offline_transaction_store.dart';
import 'package:dube_app/services/sync_service.dart';
import 'package:dube_app/services/transaction_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Live integration test against a real Supabase project.
///
/// Verifies that the existing offline-sync database functions hold up against
/// the actual database:
///   1. `upsert_transaction` is idempotent on `idempotency_key`
///   2. Existing customers are linked to their profile
///   3. Unknown customers stay unlinked (name/phone preserved)
///   4. A customer registering later retroactively links the transaction
///   5. RLS isolates shop owners and customers
///
/// Every record created here is tracked and removed in [tearDownAll]. Nothing
/// that pre-existed is ever modified or deleted. All test data is clearly
/// prefixed (`IT ...`) and lives under throwaway auth users created for the
/// run.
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
      'live integration tests are disabled by default',
      () => fail('must not run without explicit opt-in'),
      skip: liveTestsSkipReason,
    );
    return;
  }

  final env = _readConfig() ?? const <String, String>{};
  final enabled = env.isNotEmpty;

  late SupabaseClient admin;
  late SupabaseClient anon;

  late String shopA;
  late String shopB;
  late _TestUser ownerA;
  late _TestUser ownerB;
  late _TestUser knownCustomer;
  late _TestUser otherCustomer;
  late String latePhone;

  final createdTransactionIds = <String>[];
  final createdShopIds = <String>[];
  final createdUserIds = <String>[];
  final createdPaymentIds = <String>[];
  final createdTokens = <(String, String)>[];

  if (enabled) {
    final config = env;
    admin = SupabaseClient(
      config['SUPABASE_URL']!,
      config['SUPABASE_SECRET_KEY']!,
      authOptions: AuthClientOptions(autoRefreshToken: false, pkceAsyncStorage: _MemoryAsyncStorage()),
    );
    anon = SupabaseClient(
      config['SUPABASE_URL']!,
      config['SUPABASE_PUBLISHABLE_KEY']!,
      authOptions: AuthClientOptions(autoRefreshToken: false, pkceAsyncStorage: _MemoryAsyncStorage()),
    );
  }

  String normalize(String phone) => AuthService.normalizePhone(phone);

  Future<void> signIn(_TestUser user) async {
    await anon.auth.signInWithPassword(
      phone: '+${user.normalizedPhone}',
      password: _password,
    );
  }

  String uniquePhone(int seed) {
    final value = DateTime.now().millisecondsSinceEpoch + seed;
    final digits = value.toString();
    final tail = digits.length > 8
        ? digits.substring(digits.length - 8)
        : digits.padLeft(8, '0');
    return '09$tail';
  }

  Future<_TestUser> createUser(
    String name, {
    required bool isShopper,
    int seed = 0,
  }) async {
    final phone = uniquePhone(seed);
    final normalized = normalize(phone);
    final response = await admin.auth.admin.createUser(
      AdminUserAttributes(
        phone: '+$normalized',
        password: _password,
        userMetadata: {
          'phone': normalized,
          'full_name': name,
          'object_type': isShopper ? 'shopper' : 'customer',
          'is_shopper': isShopper,
        },
        phoneConfirm: true,
      ),
    );
    final userId = response.user!.id;
    createdUserIds.add(userId);
    return _TestUser(userId, phone, normalized);
  }

  Future<String> fetchShopFor(String ownerId) async {
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (DateTime.now().isBefore(deadline)) {
      final rows =
          await admin.from('shops').select('id').eq('owner_id', ownerId);
      if (rows.isNotEmpty) {
        final shopId = rows.first['id'] as String;
        createdShopIds.add(shopId);
        return shopId;
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    fail('shop was not auto-created for owner $ownerId');
  }

  Future<Map<String, dynamic>> upsert(Map<String, dynamic> params) async {
    final response =
        await anon.rpc('upsert_transaction', params: params).single();
    return (response as Map).cast<String, dynamic>();
  }

  void trackTransaction(Map<String, dynamic> row) {
    createdTransactionIds.add(row['id'] as String);
  }

  Map<String, dynamic> rpcParams({
    required String shopId,
    required String phone,
    required String name,
    required String product,
    String? key,
  }) {
    return {
      'p_idempotency_key': key ?? const Uuid().v4(),
      'p_shop_id': shopId,
      'p_customer_phone': phone,
      'p_customer_name': name,
      'p_product_name': product,
      'p_quantity': 1,
      'p_unit_price': 100,
    };
  }

  Future<int> countShop(String shopId) async {
    final rows = await anon.from('transactions').select('id').eq('shop_id', shopId);
    return rows.length;
  }

  Future<int> countCustomer(String customerId) async {
    final rows =
        await anon.from('transactions').select('id').eq('customer_id', customerId);
    return rows.length;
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
    ownerA = await createUser('IT Owner A', isShopper: true, seed: 1);
    ownerB = await createUser('IT Owner B', isShopper: true, seed: 2);
    knownCustomer =
        await createUser('IT Known Customer', isShopper: false, seed: 3);
    otherCustomer =
        await createUser('IT Other Customer', isShopper: false, seed: 4);
    latePhone = uniquePhone(5);
    shopA = await fetchShopFor(ownerA.userId);
    shopB = await fetchShopFor(ownerB.userId);
  });

  tearDownAll(() async {
    if (!enabled) return;
    for (final entry in createdTokens) {
      try {
        await admin
            .from('device_tokens')
            .delete()
            .eq('user_id', entry.$1)
            .eq('fcm_token', entry.$2);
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
    createdTransactionIds.clear();
    createdShopIds.clear();
    createdUserIds.clear();
    createdPaymentIds.clear();
    createdTokens.clear();
  });

  test('Test 1 â€” upsert_transaction is idempotent', () async {
    await signIn(ownerA);
    final key = const Uuid().v4();
    final params = rpcParams(
      shopId: shopA,
      phone: '',
      name: 'Idempotency Tester',
      product: 'IT Idem Widget',
      key: key,
    );

    final first = await upsert(params);
    final second = await upsert(params);

    expect(first['id'], isNotNull);
    expect(second['id'], first['id'],
        reason: 'same idempotency key must return the same transaction id');

    final rows = await admin
        .from('transactions')
        .select('id')
        .eq('idempotency_key', key);
    expect(rows.length, 1,
        reason: 'two calls with one idempotency key must create one row');

    trackTransaction(first);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Test 2 â€” existing customer is linked to their profile', () async {
    await signIn(ownerA);
    final row = await upsert(rpcParams(
      shopId: shopA,
      phone: knownCustomer.normalizedPhone,
      name: 'Known Customer Tester',
      product: 'IT Known Widget',
    ));
    expect(row['customer_id'], knownCustomer.userId,
        reason: 'existing profile phone must be linked at insert time');
    trackTransaction(row);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Test 3 â€” unknown customer stays unlinked, data preserved', () async {
    await signIn(ownerA);
    final phone = normalize(uniquePhone(1000));
    final name = 'Unknown Customer Tester';
    final row = await upsert(rpcParams(
      shopId: shopA,
      phone: phone,
      name: name,
      product: 'IT Unknown Widget',
    ));
    expect(row['customer_id'], isNull);
    expect(row['customer_phone'], phone,
        reason: 'customer_phone must be preserved for unknown customers');
    expect(row['customer_name'], name,
        reason: 'customer_name must be preserved for unknown customers');
    trackTransaction(row);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Test 4 â€” a customer registering later gets retroactively linked',
      () async {
    await signIn(ownerA);
    final row = await upsert(rpcParams(
      shopId: shopA,
      phone: normalize(latePhone),
      name: 'Late Customer Tester',
      product: 'IT Late Widget',
    ));
    expect(row['customer_id'], isNull,
        reason: 'transaction must start unlinked for a not-yet-registered phone');
    final transactionId = row['id'] as String;
    trackTransaction(row);

    final created = await admin.auth.admin.createUser(
      AdminUserAttributes(
        phone: '+${normalize(latePhone)}',
        password: _password,
        userMetadata: {
          'phone': normalize(latePhone),
          'full_name': 'Late Customer Tester',
          'object_type': 'customer',
          'is_shopper': false,
        },
        phoneConfirm: true,
      ),
    );
    createdUserIds.add(created.user!.id);

    final deadline = DateTime.now().add(const Duration(seconds: 15));
    String? linkedId;
    while (DateTime.now().isBefore(deadline)) {
      final current = await admin
          .from('transactions')
          .select('customer_id')
          .eq('id', transactionId)
          .single();
      linkedId = current['customer_id'] as String?;
      if (linkedId != null) break;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    expect(linkedId, created.user!.id,
        reason: 'registration must attach the previously unlinked transaction');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Test 5 â€” RLS isolates shop owners and customers', () async {
    await signIn(knownCustomer);
    final knownBefore = await countCustomer(knownCustomer.userId);
    await signIn(otherCustomer);
    final otherBefore = await countCustomer(otherCustomer.userId);

    await signIn(ownerA);
    final shopABefore = await countShop(shopA);
    final shopBBefore = await countShop(shopB);

    final a1 = await upsert(rpcParams(
      shopId: shopA,
      phone: knownCustomer.normalizedPhone,
      name: 'RLS A1',
      product: 'IT RLS A1',
    ));
    final a2 = await upsert(rpcParams(
      shopId: shopA,
      phone: knownCustomer.normalizedPhone,
      name: 'RLS A2',
      product: 'IT RLS A2',
    ));
    final a3 = await upsert(rpcParams(
      shopId: shopA,
      phone: otherCustomer.normalizedPhone,
      name: 'RLS A3',
      product: 'IT RLS A3',
    ));
    trackTransaction(a1);
    trackTransaction(a2);
    trackTransaction(a3);

    await signIn(ownerB);
    final b1 = await upsert(rpcParams(
      shopId: shopB,
      phone: otherCustomer.normalizedPhone,
      name: 'RLS B1',
      product: 'IT RLS B1',
    ));
    trackTransaction(b1);

    // Delta-based: earlier tests also created rows in shopA, so assert on the
    // new transactions this test added rather than absolute totals.
    await signIn(ownerA);
    expect(await countShop(shopA), shopABefore + 3,
        reason: 'owner must see every transaction in their own shop');
    expect(await countShop(shopB), 0,
        reason: 'owner must not see another shop\'s transactions');

    await signIn(ownerB);
    expect(await countShop(shopB), shopBBefore + 1,
        reason: 'owner must see every transaction in their own shop');
    expect(await countShop(shopA), 0,
        reason: 'owner must not see another shop\'s transactions');

    await signIn(knownCustomer);
    expect(await countCustomer(knownCustomer.userId), knownBefore + 2,
        reason: 'customer must see the new transactions recorded for them');
    expect(await countCustomer(otherCustomer.userId), 0,
        reason: 'customer must not see another customer\'s transactions');

    await signIn(otherCustomer);
    expect(await countCustomer(otherCustomer.userId), otherBefore + 2,
        reason: 'customer must see their new transactions across shops');
    expect(await countCustomer(knownCustomer.userId), 0,
        reason: 'customer must not see another customer\'s transactions');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('Test 6 â€” notification history is persisted and scoped', () async {
    await signIn(ownerA);
    final shopRows = await admin.from('shops').select('shop_name').eq('id', shopA);
    final shopName = shopRows.first['shop_name'] as String;

    final sale = await upsert(rpcParams(
      shopId: shopA,
      phone: knownCustomer.normalizedPhone,
      name: 'IT Notify Customer',
      product: 'IT Notify Widget',
    ));
    final saleId = sale['id'] as String;
    trackTransaction(sale);

    Future<List<Map<String, dynamic>>> notifsFor(String transactionId,
        {required String type}) async {
      final deadline = DateTime.now().add(const Duration(seconds: 15));
      while (DateTime.now().isBefore(deadline)) {
        final rows = await admin
            .from('notifications')
            .select()
            .eq('transaction_id', transactionId)
            .eq('type', type);
        if (rows.isNotEmpty) {
          return (rows as List).cast<Map<String, dynamic>>();
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      fail('no "$type" notification persisted for $transactionId');
    }

    final credit = await notifsFor(saleId, type: 'transaction_created');
    expect(credit.first['user_id'], knownCustomer.userId,
        reason: 'notification must target the linked customer profile');
    expect(credit.first['shop_name'], shopName,
        reason: 'notification must carry the shop name');
    expect(credit.first['amount'], 100,
        reason: 'notification must carry the sale total');
    expect(credit.first['read'], false);

    // Owner marks the sale as paid -> a payment_received notification is added.
    await anon.from('transactions').update({
      'payment_status': 'paid',
      'paid_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', saleId);
    final payment = await notifsFor(saleId, type: 'payment_received');
    expect(payment.first['user_id'], knownCustomer.userId);
    expect(payment.first['amount'], 100);

    // The customer sees their own history; another customer sees nothing.
    await signIn(knownCustomer);
    final mine = await anon
        .from('notifications')
        .select('type,transaction_id')
        .order('created_at', ascending: false);
    expect((mine as List).length, greaterThanOrEqualTo(2),
        reason: 'customer must see their persisted notifications');
    expect((mine as List).where((n) => n['transaction_id'] == saleId).length, 2,
        reason: 'both events for the sale must be visible to the customer');

    await signIn(otherCustomer);
    final theirs = await anon
        .from('notifications')
        .select('id')
        .eq('user_id', knownCustomer.userId);
    expect(theirs.length, 0,
        reason: 'customer must not see another customer\'s notifications');
  }, timeout: const Timeout(Duration(minutes: 2)));

  test(
    'Test 7 â€” profile editing is scoped to the user and the phone is protected',
    () async {
      await signIn(knownCustomer);

      // A customer can edit their own profile; the phone never changes.
      final own = await anon
          .from('profiles')
          .update({'full_name': 'IT Updated Name'})
          .eq('id', knownCustomer.userId)
          .select('id, full_name, phone')
          .single();
      expect(own['full_name'], 'IT Updated Name');
      expect(own['phone'], knownCustomer.normalizedPhone,
          reason: 'editing the profile must never touch the phone');

      // A direct phone change is rejected by the DB trigger.
      final stolenPhone = normalize(uniquePhone(7000));
      await expectLater(
        anon
            .from('profiles')
            .update({'phone': stolenPhone})
            .eq('id', knownCustomer.userId)
            .select()
            .single(),
        throwsA(anything),
        reason: 'a customer cannot change their own phone without verification',
      );

      // RLS: a customer cannot update another customer's profile.
      await expectLater(
        anon
            .from('profiles')
            .update({'full_name': 'IT Hacked Name'})
            .eq('id', otherCustomer.userId)
            .select()
            .single(),
        throwsA(anything),
        reason: 'RLS must prevent editing another user\'s profile',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'Test 8 â€” search helpers are shop-scoped and match partials',
    () async {
      await signIn(ownerA);
      final svc = TransactionService(anon);
      final suffix = const Uuid().v4().substring(0, 8);
      final exactName = 'SearchExact_$suffix';
      final partialName = 'SearchPartial_$suffix';
      final productA = 'SearchProdA_$suffix';
      final productB = 'SearchProdB_$suffix';
      final phone = normalize(uniquePhone(3000));

      final a = await upsert(rpcParams(
        shopId: shopA,
        phone: '',
        name: exactName,
        product: productA,
      ));
      final b = await upsert(rpcParams(
        shopId: shopA,
        phone: '',
        name: partialName,
        product: productB,
      ));
      final c = await upsert(rpcParams(
        shopId: shopA,
        phone: phone,
        name: 'SearchPhone_$suffix',
        product: 'SearchPhoneProd_$suffix',
      ));
      trackTransaction(a);
      trackTransaction(b);
      trackTransaction(c);

      // Product search: exact and partial both resolve, other product does not.
      final prods = await svc.searchProducts(shopA, 'SearchProdA_');
      expect(prods, contains(productA));
      expect(prods, isNot(contains(productB)));

      // Customer search by exact name resolves just that customer.
      final exact = await svc.searchCustomers(shopA, exactName);
      expect(exact.map((m) => m.name), contains(exactName));
      expect(exact.map((m) => m.name), isNot(contains(partialName)));

      // Customer search by partial name resolves only the partial match.
      final partial = await svc.searchCustomers(shopA, 'SearchPartial');
      expect(partial.map((m) => m.name), contains(partialName));
      expect(partial.map((m) => m.name), isNot(contains(exactName)));

      // Transaction search resolves by product and is newest-first scoped.
      final byProduct = await svc.searchTransactions(shopA, productA);
      expect(byProduct.length, 1);
      expect(byProduct.first.productName, productA);
      expect(byProduct.first.customerName, exactName);

      // Date windowing: everything created today is inside the window.
      final now = DateTime.now();
      final windowed = await svc.searchTransactions(
        shopA,
        '',
        dateFrom: now.subtract(const Duration(hours: 1)),
        dateTo: now.add(const Duration(hours: 1)),
      );
      expect(
        windowed.map((t) => t.id),
        containsAll([a['id'], b['id'], c['id']]),
      );

      // Shop isolation: ownerA never sees ownerB's sales through search.
      expect(await svc.searchTransactions(shopA, 'IT RLS B1'), isEmpty);
      expect(await svc.searchProducts(shopA, 'IT RLS B1'), isEmpty);
      expect(await svc.searchCustomers(shopA, 'RLS B1'), isEmpty);

      // fetchCustomerByPhone downloads only that customer's rows.
      final customer = await svc.fetchCustomerByPhone(shopA, phone);
      expect(customer, isNotNull);
      expect(customer!.transactions.map((t) => t.id), contains(c['id']));
      expect(customer.payments, isEmpty);
      final otherPhone = normalize(uniquePhone(3001));
      expect(await svc.fetchCustomerByPhone(shopA, otherPhone), isNull);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'Test 9 â€” signUp registers a profile and auto-creates a shop for shoppers',
    () async {
      final appClient = SupabaseClient(
        env['SUPABASE_URL']!,
        env['SUPABASE_PUBLISHABLE_KEY']!,
        authOptions: AuthClientOptions(autoRefreshToken: false, pkceAsyncStorage: _MemoryAsyncStorage()),
      );
      final authService = AuthService(appClient);

      Future<String?> confirmPhone(String phone) async {
        final all = await admin.auth.admin.listUsers(page: 1, perPage: 1000);
        final user =
            all.where((u) => u.phone == '+${normalize(phone)}').firstOrNull;
        if (user == null) return null;
        await admin.auth.admin.updateUserById(
          user.id,
          attributes: AdminUserAttributes(phoneConfirm: true),
        );
        return user.id;
      }

      Future<AppUser> register(
          String phone, String fullName, AppRole role) async {
        AppUser? user;
        var pending = false;
        try {
          user = await authService.signUp(
            phone: phone,
            password: _password,
            fullName: fullName,
            role: role,
          );
        } on AuthException catch (e) {
          final msg = e.message.toLowerCase();
          if (!msg.contains('confirm')) rethrow;
          pending = true;
        }
        if (pending) {
          await confirmPhone(phone);
          final signInClient = SupabaseClient(
            env['SUPABASE_URL']!,
            env['SUPABASE_PUBLISHABLE_KEY']!,
            authOptions: AuthClientOptions(autoRefreshToken: false, pkceAsyncStorage: _MemoryAsyncStorage()),
          );
          user = await AuthService(signInClient)
              .signIn(phone: phone, password: _password);
        }
        expect(user, isNotNull);
        return user!;
      }

      // Shopper: profile must exist with the chosen role and a shop must be
      // auto-created for them.
      final shopperPhone = uniquePhone(9001);
      final shopper = await register(shopperPhone, 'IT App Shopper',
          AppRole.shopper);
      createdUserIds.add(shopper.id);
      expect(shopper.isShopper, isTrue);
      expect(shopper.fullName, 'IT App Shopper');
      expect(shopper.phone, normalize(shopperPhone));
      expect(await fetchShopFor(shopper.id), isNotEmpty,
          reason: 'registering as a shopper must auto-create a shop');

      // Customer: profile must exist but never get a shop.
      final customerPhone = uniquePhone(9002);
      final customer = await register(customerPhone, 'IT App Customer',
          AppRole.customer);
      createdUserIds.add(customer.id);
      expect(customer.isShopper, isFalse);
      final shops =
          await admin.from('shops').select('id').eq('owner_id', customer.id);
      expect(shops, isEmpty,
          reason: 'registering as a customer must never create a shop');
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'Test 10 â€” payment is idempotent, linked, notified, and reflected',
    () async {
      await signIn(ownerA);
      final svc = TransactionService(anon);
      final before =
          await svc.fetchCustomerByPhone(shopA, knownCustomer.normalizedPhone);

      final sale = await upsert(rpcParams(
        shopId: shopA,
        phone: knownCustomer.normalizedPhone,
        name: 'IT Pay Customer',
        product: 'IT Pay Widget',
      ));
      final saleId = sale['id'] as String;
      trackTransaction(sale);

      final paymentKey = const Uuid().v4();
      Map<String, dynamic> paymentParams() => {
            'p_idempotency_key': paymentKey,
            'p_shop_id': shopA,
            'p_amount': 40,
            'p_payment_method': 'cash',
            'p_customer_id': knownCustomer.userId,
            'p_customer_phone': knownCustomer.normalizedPhone,
            'p_customer_name': 'IT Pay Customer',
          };

      final first =
          await anon.rpc('upsert_payment', params: paymentParams()).single();
      final second =
          await anon.rpc('upsert_payment', params: paymentParams()).single();
      expect(second['id'], first['id'],
          reason: 'payment must be idempotent on idempotency_key');
      final paymentId = first['id'] as String;
      createdPaymentIds.add(paymentId);
      final rows =
          await admin.from('payments').select('id').eq('idempotency_key', paymentKey);
      expect(rows.length, 1,
          reason: 'two upsert_payment calls must create one row');
      expect(first['customer_id'], knownCustomer.userId,
          reason: 'payment must be linked to the customer profile');
      expect(first['payment_method'], 'cash');

      // payment_received notification persisted by the DB trigger.
      final deadline = DateTime.now().add(const Duration(seconds: 15));
      Map<String, dynamic>? notif;
      while (DateTime.now().isBefore(deadline)) {
        final notifs = await admin
            .from('notifications')
            .select()
            .eq('payment_id', paymentId)
            .eq('type', 'payment_received');
        if (notifs.isNotEmpty) {
          notif = (notifs.first as Map).cast<String, dynamic>();
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      expect(notif, isNotNull,
          reason: 'a payment_received notification must be persisted');
      expect(notif!['user_id'], knownCustomer.userId);
      expect(notif['amount'], 40);

      // Balance reflects the credit minus the payment.
      final after = await svc.fetchCustomerByPhone(shopA, knownCustomer.normalizedPhone);
      final beforeBalance = before?.outstandingBalance ?? 0;
      final beforeSales = before?.totalSales ?? 0;
      final beforePaid = before?.totalPaid ?? 0;
      expect(after, isNotNull);
      expect(after!.outstandingBalance, beforeBalance + 100 - 40);
      expect(after.totalSales, beforeSales + 100);
      expect(after.totalPaid, beforePaid + 40);

      // Customer payment + sale history.
      await signIn(knownCustomer);
      final myPayments = await anon
          .from('payments')
          .select('id, amount')
          .eq('customer_id', knownCustomer.userId);
      expect((myPayments as List).any((r) => r['id'] == paymentId), isTrue);
      final myTxns = await anon
          .from('transactions')
          .select('id')
          .eq('customer_id', knownCustomer.userId);
      expect((myTxns as List).any((r) => r['id'] == saleId), isTrue);

      // RLS: another customer can see neither the payment nor the sale.
      await signIn(otherCustomer);
      final leak =
          await anon.from('payments').select('id').eq('id', paymentId);
      expect(leak.length, 0,
          reason: 'payment must be invisible to other customers');
      final leakSale =
          await anon.from('transactions').select('id').eq('id', saleId);
      expect(leakSale.length, 0,
          reason: 'sale must be invisible to other customers');
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'Test 11 â€” offline-first sale is persisted, auto-synced, and notifies',
    () async {
      await signIn(ownerA);
      final tempDir = Directory.systemTemp.createTempSync('dube_it_sync');
      addTearDown(() {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {}
      });
      final store =
          OfflineTransactionStore(path: p.join(tempDir.path, 'it.db'));
      await store.ensureOpened();
      addTearDown(() async {
        try {
          await store.close();
        } catch (_) {}
      });
      final sync = SyncService(anon, store);
      final svc =
          TransactionService(anon, offlineStore: store, syncService: sync);

      final local = await svc.recordCreditSale(
        shopId: shopA,
        customerName: 'IT E2E Customer',
        customerPhone: knownCustomer.normalizedPhone,
        productName: 'IT E2E Widget',
        quantity: 2,
        unitPrice: 75,
      );

      // Persisted to the device queue before any server acknowledgment.
      expect(await store.getUnsynced(), isNotEmpty,
          reason: 'the sale must be written to the local queue first');

      // The unawaited requestSync() uploads it; wait for the queue to drain.
      final deadline = DateTime.now().add(const Duration(seconds: 20));
      while (await store.getUnsynced().then((l) => l.length) > 0 &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      expect(await store.getUnsynced(), isEmpty,
          reason: 'auto-sync must clear the local queue');

      final serverRows = await admin
          .from('transactions')
          .select('id, customer_id, total_price')
          .eq('idempotency_key', local.id);
      expect(serverRows.length, 1);
      final serverRow = (serverRows.first as Map).cast<String, dynamic>();
      trackTransaction(serverRow);
      expect(serverRow['customer_id'], knownCustomer.userId,
          reason: 'phone linking must resolve at upload time');
      expect(serverRow['total_price'], 150,
          reason: 'total must be quantity x unit price');

      // DB notification persisted for the customer.
      final notifDeadline = DateTime.now().add(const Duration(seconds: 15));
      Map<String, dynamic>? notif;
      while (DateTime.now().isBefore(notifDeadline)) {
        final notifs = await admin
            .from('notifications')
            .select('user_id, amount')
            .eq('transaction_id', serverRow['id'])
            .eq('type', 'transaction_created');
        if (notifs.isNotEmpty) {
          notif = (notifs.first as Map).cast<String, dynamic>();
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      expect(notif, isNotNull,
          reason: 'a transaction_created notification must be persisted');
      expect(notif!['user_id'], knownCustomer.userId);
      expect(notif['amount'], 150);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'Test 12 â€” push plumbing: device tokens scoped, edge function guarded',
    () async {
      final baseUrl = env['SUPABASE_URL']!;
      final client = HttpClient();
      addTearDown(() => client.close(force: true));

      Future<int> postEdge(Map<String, dynamic> body, {String? auth}) async {
        final req = await client
            .postUrl(Uri.parse('$baseUrl/functions/v1/notify-transaction'))
            .timeout(const Duration(seconds: 20));
        req.headers.set('Content-Type', 'application/json');
        if (auth != null) {
          req.headers.set('Authorization', 'Bearer $auth');
        }
        req.add(utf8.encode(jsonEncode(body)));
        final res = await req.close().timeout(const Duration(seconds: 20));
        final status = res.statusCode;
        await res.drain<void>();
        return status;
      }

      // Without the shared secret the endpoint must reject the caller.
      expect(
        await postEdge({
          'transaction_id': const Uuid().v4(),
          'type': 'transaction_created',
        }),
        401,
        reason: 'edge function must reject callers missing the shared secret',
      );

      // Positive path: with the real secret, an unlinked sale is skipped
      // cleanly and a linked customer with no tokens triggers no FCM attempt.
      final secretRow = await admin
          .from('app_config')
          .select('value')
          .eq('key', 'fcm_push_secret')
          .maybeSingle();
      final secret = (secretRow as Map?)?.cast<String, dynamic>()['value'] as String?;
      if (secret != null) {
        await signIn(ownerA);
        final unlinked = await upsert(rpcParams(
          shopId: shopA,
          phone: '',
          name: 'IT Push Unlinked',
          product: 'IT Push Widget',
        ));
        trackTransaction(unlinked);
        expect(
          await postEdge({
            'transaction_id': unlinked['id'],
            'type': 'transaction_created',
          }, auth: secret),
          200,
        );
        final linked = await upsert(rpcParams(
          shopId: shopA,
          phone: otherCustomer.normalizedPhone,
          name: 'IT Push Linked',
          product: 'IT Push Widget 2',
        ));
        trackTransaction(linked);
        expect(
          await postEdge({
            'transaction_id': linked['id'],
            'type': 'transaction_created',
          }, auth: secret),
          200,
        );
      }

      // device_tokens upsert is RLS-scoped to its owner.
      await signIn(knownCustomer);
      final token = 'it-fake-token-${const Uuid().v4()}';
      await anon.from('device_tokens').upsert({
        'user_id': knownCustomer.userId,
        'fcm_token': token,
        'platform': 'test',
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id,fcm_token');
      createdTokens.add((knownCustomer.userId, token));
      final mine = await anon
          .from('device_tokens')
          .select('fcm_token')
          .eq('user_id', knownCustomer.userId);
      expect((mine as List).any((r) => r['fcm_token'] == token), isTrue);

      await signIn(otherCustomer);
      final leak =
          await anon.from('device_tokens').select('user_id').eq('user_id', knownCustomer.userId);
      expect(leak.length, 0,
          reason: 'device_tokens must be invisible to other users');
      await expectLater(
        anon.from('device_tokens').upsert({
          'user_id': knownCustomer.userId,
          'fcm_token': 'it-other-${const Uuid().v4()}',
          'platform': 'test',
        }, onConflict: 'user_id,fcm_token'),
        throwsA(anything),
        reason: 'a user must not register a token for someone else',
      );
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

const _password = 'IntegrationTest123!';

class _TestUser {
  const _TestUser(this.userId, this.phone, this.normalizedPhone);

  final String userId;

  /// Raw local phone format (`09...`) as a shopper would type it.
  final String phone;

  /// Phone in the canonical `251...` storage format.
  final String normalizedPhone;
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
