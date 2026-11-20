import 'dart:async';
import 'dart:io';

import 'package:dube_app/models/local_payment.dart';
import 'package:dube_app/models/local_transaction.dart';
import 'package:dube_app/services/notification_service.dart';
import 'package:dube_app/services/offline_transaction_store.dart';
import 'package:dube_app/services/sync_service.dart';
import 'package:dube_app/services/transaction_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Fake uploader that behaves like the `upsert_transaction` RPC: it is
/// idempotent per idempotency key (a retry of the same sale returns the
/// existing row instead of inserting a duplicate), and it can be told to fail
/// for some calls or products to simulate a flaky / dead network.
class _FakeUploader {
  final List<LocalTransaction> calls = [];
  final Map<String, Map<String, dynamic>> created = {};

  /// Number of upcoming calls that should fail before succeeding again.
  int failNext = 0;

  /// Product names that always fail to upload.
  final Set<String> failFor = {};

  /// `customer_id` the server returns on insert; null means unregistered.
  String? customerId;

  Future<Map<String, dynamic>> call(LocalTransaction txn) async {
    calls.add(txn);
    if (failFor.contains(txn.productName) || failNext > 0) {
      if (failNext > 0) failNext--;
      throw Exception('network unavailable');
    }

    final existing = created[txn.localTransactionId];
    if (existing != null) return existing;

    final row = <String, dynamic>{
      'id': 'server-${created.length + 1}',
      'shop_id': txn.shopId,
      'customer_id': customerId,
      'customer_name': txn.customerName,
      'customer_phone': txn.customerPhone,
      'product_name': txn.productName,
      'quantity': txn.quantity,
      'unit_price': txn.unitPrice,
      'total_price': txn.totalPrice,
      'payment_status': 'unpaid',
      'due_date': txn.dueDate == null
          ? null
          : LocalTransaction.formatDateOnly(txn.dueDate!),
      'paid_at': null,
      'created_at': txn.createdAt.toUtc().toIso8601String(),
      'notes': txn.notes,
    };
    created[txn.localTransactionId] = row;
    return row;
  }
}

/// Fake payment uploader that behaves like the `upsert_payment` RPC: it is
/// idempotent per idempotency key, and it can be told to fail for some calls
/// or amounts to simulate a flaky / dead network.
class _FakePaymentUploader {
  final List<LocalPayment> calls = [];
  final Map<String, Map<String, dynamic>> created = {};

  /// Number of upcoming calls that should fail before succeeding again.
  int failNext = 0;

  /// Amounts that always fail to upload.
  final Set<double> failFor = {};

  /// `customer_id` the server returns on insert; null means unregistered.
  String? customerId;

  Future<Map<String, dynamic>> call(LocalPayment payment) async {
    calls.add(payment);
    if (failFor.contains(payment.amount) || failNext > 0) {
      if (failNext > 0) failNext--;
      throw Exception('network unavailable');
    }

    final existing = created[payment.localPaymentId];
    if (existing != null) return existing;

    final row = <String, dynamic>{
      'id': 'pay-server-${created.length + 1}',
      'shop_id': payment.shopId,
      'customer_id': customerId,
      'customer_name': payment.customerName,
      'customer_phone': payment.customerPhone,
      'amount': payment.amount,
      'payment_method': payment.paymentMethod.dbValue,
      'notes': payment.notes,
      'created_at': payment.createdAt.toUtc().toIso8601String(),
    };
    created[payment.localPaymentId] = row;
    return row;
  }
}

class _Harness {
  late OfflineTransactionStore store;
  late SyncService sync;
  late TransactionService transactions;
  late _FakeUploader uploader;
  late _FakePaymentUploader paymentUploader;
  late StreamController<bool> connectivity;
  late NotificationService notifications;
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory tempDir;
  late SupabaseClient client;
  _Harness? activeHarness;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('dube_test_');
    client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  });

  /// Lets any un-awaited background sync pass finish before the store is
  /// closed. `recordCreditSale` fires `requestSync()` without awaiting it, so
  /// a test that returns immediately may otherwise tear down the SQLite file
  /// underneath an in-flight upload.
  Future<void> drainSync(_Harness h) async {
    await h.sync.syncAll();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await h.sync.syncAll();
  }

  tearDown(() async {
    final h = activeHarness;
    if (h != null) {
      await drainSync(h);
      await h.sync.dispose();
      await h.store.close();
      if (!h.connectivity.isClosed) await h.connectivity.close();
    }
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {
      // Windows may briefly hold the SQLite file; nothing to assert here.
    }
  });

  _Harness buildHarness() {
    final h = _Harness();
    final path = p.join(tempDir.path, 'dube_offline.db');
    h.store = OfflineTransactionStore(path: path);
    h.uploader = _FakeUploader();
    h.paymentUploader = _FakePaymentUploader();
    h.connectivity = StreamController<bool>.broadcast();
    h.notifications = NotificationService(client);
    h.sync = SyncService(
      client,
      h.store,
      notificationService: h.notifications,
      uploader: h.uploader.call,
      paymentUploader: h.paymentUploader.call,
      connectivityStream: h.connectivity.stream,
      syncInterval: const Duration(hours: 1),
    );
    h.transactions = TransactionService(
      client,
      offlineStore: h.store,
      syncService: h.sync,
    );
    activeHarness = h;
    return h;
  }

  Future<TransactionRecord> recordSale(
    _Harness h, {
    String shopId = 's1',
    String name = 'Abebe',
    String phone = '0912345678',
    String product = 'Sugar',
    double quantity = 2,
    double unitPrice = 250,
  }) {
    return h.transactions.recordCreditSale(
      shopId: shopId,
      customerName: name,
      customerPhone: phone,
      productName: product,
      quantity: quantity,
      unitPrice: unitPrice,
    );
  }

  Future<bool> waitFor(
    _Harness h,
    bool Function(List<LocalTransaction> queue) predicate, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final queue = await h.store.getUnsynced();
      if (predicate(queue)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return predicate(await h.store.getUnsynced());
  }

  Future<bool> waitForPayments(
    _Harness h,
    bool Function(List<LocalPayment> queue) predicate, {
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final queue = await h.store.getUnsyncedPayments();
      if (predicate(queue)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return predicate(await h.store.getUnsyncedPayments());
  }

  Future<PaymentRecord> recordPayment(
    _Harness h, {
    String shopId = 's1',
    String name = 'Abebe',
    String phone = '0912345678',
    double amount = 200,
    PaymentMethod method = PaymentMethod.cash,
    String? notes,
  }) {
    return h.transactions.recordPayment(
      shopId: shopId,
      customerName: name,
      customerPhone: phone,
      amount: amount,
      paymentMethod: method,
      notes: notes,
    );
  }

  test('A: sale recorded online syncs immediately and the customer is notified',
      () async {
    final h = buildHarness();
    h.uploader.customerId = 'cust-1';
    h.sync.shopName = 'My Shop';

    final notifications = <AppNotificationEvent>[];
    final sub = h.notifications.events.listen(notifications.add);

    await recordSale(h);
    final ok = await waitFor(h, (queue) => queue.isEmpty);
    expect(ok, isTrue, reason: 'queue should drain after a successful upload');
    expect(h.uploader.calls.length, 1);
    expect(h.uploader.created.length, 1);

    expect(
      notifications.any((n) => n.type == AppNotificationType.transactionCreated),
      isTrue,
      reason: 'notification must fire only after the server confirms the sale',
    );
    final notify = notifications.last.data;
    expect(notify['customer_id'], 'cust-1');
    expect(notify['shop_name'], 'My Shop');
    expect(notify['total_price'], 500.0);

    await sub.cancel();
    await h.connectivity.close();
  });

  test('B: sale recorded with no internet stays on the device, never duplicated',
      () async {
    final h = buildHarness();
    h.uploader.failNext = 100000; // network is dead

    final saved = await recordSale(h);
    expect(saved.syncStatus, SyncStatus.pendingSync);
    expect(saved.totalPrice, 500.0);

    final ok = await waitFor(
      h,
      (queue) =>
          queue.length == 1 &&
          queue.single.syncStatus == SyncStatus.syncFailed &&
          queue.single.retryCount >= 1,
    );
    expect(ok, isTrue,
        reason: 'a failed upload must leave exactly one queued sale');
    expect(h.uploader.created.length, 0);
    await h.connectivity.close();
  });

  test('C: a queued sale uploads as soon as connectivity returns', () async {
    final h = buildHarness();
    h.uploader.failNext = 100000; // offline first

    await recordSale(h);
    await waitFor(
        h, (queue) => queue.isNotEmpty &&
            queue.single.syncStatus == SyncStatus.syncFailed);

    h.uploader.failNext = 0; // connection restored

    // start() also exercises the initial connectivity probe.
    await h.sync.start();
    h.connectivity.add(true);

    final ok = await waitFor(h, (queue) => queue.isEmpty);
    expect(ok, isTrue, reason: 'reconnect must trigger the queued upload');
    expect(h.uploader.created.length, 1);

    await h.connectivity.close();
  });

  test('D: offline sales survive an app restart (persisted on disk)', () async {
    final h = buildHarness();
    h.uploader.failNext = 100000;

    await recordSale(h, product: 'Flour', quantity: 3, unitPrice: 100);
    await waitFor(
        h, (queue) => queue.isNotEmpty &&
            queue.single.syncStatus == SyncStatus.syncFailed);
    final id = (await h.store.getUnsynced()).single.localTransactionId;

    await h.store.close();

    // "Restart": a fresh store on the same database file.
    final reopened = OfflineTransactionStore(
        path: p.join(tempDir.path, 'dube_offline.db'));
    await reopened.ensureOpened();

    final persisted = await reopened.getUnsynced();
    expect(persisted.length, 1);
    expect(persisted.single.localTransactionId, id);
    expect(persisted.single.productName, 'Flour');
    expect(persisted.single.totalPrice, 300.0);
    expect(persisted.single.syncStatus, SyncStatus.syncFailed);

    await reopened.close();
    await h.connectivity.close();
  });

  test('E: duplicate delivery of the same sale collapses to one server row',
      () async {
    final h = buildHarness();
    final saved = await recordSale(h);
    await waitFor(h, (queue) => queue.isEmpty);
    expect(h.uploader.created.length, 1);

    // Simulate the app re-sending the same sale (e.g. local delete lost the
    // ack). Same idempotency key -> RPC resolves to the existing row.
    await h.store.insertPending(LocalTransaction(
      localTransactionId: saved.id,
      shopId: saved.shopId,
      customerName: saved.customerName,
      customerPhone: saved.customerPhone,
      productName: saved.productName,
      quantity: saved.quantity,
      unitPrice: saved.unitPrice,
      totalPrice: saved.totalPrice,
      createdAt: saved.createdAt,
      dueDate: saved.dueDate,
      notes: saved.notes,
      syncStatus: SyncStatus.pendingSync,
      retryCount: 0,
    ));
    await h.sync.syncAll();
    await waitFor(h, (queue) => queue.isEmpty);

    expect(h.uploader.calls.length, 2);
    expect(h.uploader.calls.first.localTransactionId, saved.id);
    expect(h.uploader.calls.last.localTransactionId, saved.id);
    expect(h.uploader.created.length, 1,
        reason: 'one idempotency key must never become two rows');

    await h.connectivity.close();
  });

  test('F: connection dropping mid-upload retries without losing the sale',
      () async {
    final h = buildHarness();
    h.uploader.failNext = 1; // first attempt fails mid-flight

    await recordSale(h);
    await waitFor(
      h,
      (queue) =>
          queue.length == 1 &&
          queue.single.syncStatus == SyncStatus.syncFailed &&
          queue.single.retryCount == 1 &&
          queue.single.lastSyncError != null,
    );

    expect(h.uploader.created.length, 0,
        reason: 'failed upload must not create a server row');

    await h.sync.syncAll(); // automatic retry
    final ok = await waitFor(h, (queue) => queue.isEmpty);
    expect(ok, isTrue);
    expect(h.uploader.created.length, 1);

    await h.connectivity.close();
  });

  test('G: a failing sale never blocks the rest of the queue', () async {
    final h = buildHarness();
    h.uploader.failFor.add('Salt'); // only this product fails

    await recordSale(h, product: 'Sugar');
    await recordSale(h, product: 'Oil');
    await recordSale(h, product: 'Salt');

    final ok = await waitFor(
      h,
      (queue) =>
          queue.length == 1 && queue.single.productName == 'Salt',
    );
    expect(ok, isTrue);
    expect(h.uploader.created.length, 2,
        reason: 'the two good sales must sync while the bad one stays queued');

    h.uploader.failFor.clear();
    await h.sync.syncAll();
    await waitFor(h, (queue) => queue.isEmpty);
    expect(h.uploader.created.length, 3);

    await h.connectivity.close();
  });

  test('H: deleting an offline sale removes it from the local queue', () async {
    final h = buildHarness();
    h.uploader.failNext = 100000; // offline: sale only exists on the device

    final saved = await recordSale(h, product: 'Salt');
    expect(saved.syncStatus, SyncStatus.pendingSync);

    await h.transactions.deleteTransaction(saved.id);

    final queue = await h.store.getUnsynced();
    expect(queue, isEmpty,
        reason: 'deleting a local-only sale must clear the device queue');

    await h.connectivity.close();
  });

  test('I: deleting a customer clears every one of their offline sales',
      () async {
    final h = buildHarness();
    h.uploader.failFor.addAll(['Sugar', 'Oil', 'Salt']); // all offline

    await recordSale(h, product: 'Sugar');
    await recordSale(h, product: 'Oil');
    await recordSale(h, product: 'Salt');
    await waitFor(
      h,
      (queue) =>
          queue.length == 3 &&
          queue.every((t) => t.syncStatus == SyncStatus.syncFailed),
    );

    final queued = await h.store.getUnsynced();
    expect(queued.length, 3);

    final customer = ShopCustomer(
      key: 'phone:251912345678',
      name: 'Abebe',
      phone: '0912345678',
      transactions: queued.map(TransactionRecord.fromLocal).toList(),
    );
    await h.transactions.deleteCustomer(customer);

    expect(await h.store.getUnsynced(), isEmpty,
        reason: 'deleting a customer must clear their whole local queue');

    await h.connectivity.close();
  });

  test('J: a manual retry uploads a stuck sale', () async {
    final h = buildHarness();
    h.uploader.failFor.add('Sugar'); // sale fails during auto-sync
    final saved = await recordSale(h);
    await waitFor(
      h,
      (queue) =>
          queue.length == 1 && queue.single.syncStatus == SyncStatus.syncFailed,
    );

    h.uploader.failFor.clear(); // network recovers
    final result = await h.sync.retryTransaction(saved.id);

    expect(result.status, SyncRetryStatus.success);
    expect(result.remaining, 0);
    await waitFor(h, (queue) => queue.isEmpty);
    expect(h.uploader.created.length, 1);
    await h.connectivity.close();
  });

  test('K: manual retry while offline returns offline and never hits the network',
      () async {
    final h = buildHarness();
    h.uploader.failFor.add('Sugar');
    await recordSale(h);
    await waitFor(
      h,
      (queue) =>
          queue.length == 1 && queue.single.syncStatus == SyncStatus.syncFailed,
    );

    // start() runs an initial probe (online fallback in tests) and subscribes
    // to connectivity; the sale stays failing so that probe is harmless.
    await h.sync.start();
    final callsBefore = h.uploader.calls.length;

    h.connectivity.add(false);
    while (h.sync.isOnline) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    final result = await h.sync.retryTransaction(
      (await h.store.getUnsynced()).single.localTransactionId,
    );

    expect(result.status, SyncRetryStatus.offline);
    expect(h.uploader.calls.length, callsBefore,
        reason: 'an offline manual retry must not fire any upload');
    expect(await h.store.getUnsynced(), hasLength(1));
    await h.connectivity.close();
  });

  test('L: a manual retry after a lost ack never creates a duplicate',
      () async {
    final h = buildHarness();
    final saved = await recordSale(h);
    await waitFor(h, (queue) => queue.isEmpty);
    expect(h.uploader.created.length, 1);

    // Simulate the server ack being lost: the same sale is still queued
    // locally with its original idempotency key.
    await h.store.insertPending(LocalTransaction(
      localTransactionId: saved.id,
      shopId: saved.shopId,
      customerName: saved.customerName,
      customerPhone: saved.customerPhone,
      productName: saved.productName,
      quantity: saved.quantity,
      unitPrice: saved.unitPrice,
      totalPrice: saved.totalPrice,
      createdAt: saved.createdAt,
      dueDate: saved.dueDate,
      notes: saved.notes,
      syncStatus: SyncStatus.pendingSync,
      retryCount: 0,
    ));

    final result = await h.sync.retryTransaction(saved.id);

    expect(result.status, SyncRetryStatus.success);
    await waitFor(h, (queue) => queue.isEmpty);
    expect(h.uploader.created.length, 1,
        reason: 'one idempotency key must never become two rows');
    await h.connectivity.close();
  });

  test('M: Retry all uploads every stuck sale', () async {
    final h = buildHarness();
    h.uploader.failFor.addAll(['Sugar', 'Oil', 'Salt']);
    await recordSale(h, product: 'Sugar');
    await recordSale(h, product: 'Oil');
    await recordSale(h, product: 'Salt');
    await waitFor(
      h,
      (queue) =>
          queue.length == 3 &&
          queue.every((t) => t.syncStatus == SyncStatus.syncFailed),
    );

    h.uploader.failFor.clear();
    final result = await h.sync.retryAll();

    expect(result.status, SyncRetryStatus.success);
    expect(result.remaining, 0);
    await waitFor(h, (queue) => queue.isEmpty);
    expect(h.uploader.created.length, 3);
    await h.connectivity.close();
  });

  test('N: a manual retry that still fails keeps the sale stored', () async {
    final h = buildHarness();
    h.uploader.failFor.add('Sugar');
    await recordSale(h);
    await waitFor(
      h,
      (queue) =>
          queue.length == 1 && queue.single.syncStatus == SyncStatus.syncFailed,
    );
    final queued = (await h.store.getUnsynced()).single;
    final retriesBefore = queued.retryCount;

    final result = await h.sync.retryTransaction(queued.localTransactionId);

    expect(result.status, SyncRetryStatus.failed);
    expect(result.remaining, 1);
    final after = await h.store.getUnsynced();
    expect(after, hasLength(1));
    expect(after.single.localTransactionId, queued.localTransactionId);
    expect(after.single.syncStatus, SyncStatus.syncFailed);
    expect(after.single.retryCount, greaterThan(retriesBefore));
    expect(h.uploader.created.length, 0);
    await h.connectivity.close();
  });

  test('O: pending count drops to zero once Retry all succeeds', () async {
    final h = buildHarness();
    h.uploader.failFor.addAll(['Sugar', 'Oil']);
    await recordSale(h, product: 'Sugar');
    await recordSale(h, product: 'Oil');
    await waitFor(
      h,
      (queue) =>
          queue.length == 2 &&
          queue.every((t) => t.syncStatus == SyncStatus.syncFailed),
    );
    expect(await h.sync.pendingCount(), 2);

    h.uploader.failFor.clear();
    final result = await h.sync.retryAll();

    expect(result.status, SyncRetryStatus.success);
    expect(result.remaining, 0);
    expect(await h.sync.pendingCount(), 0);
    await h.connectivity.close();
  });

  test('P: payment recorded online syncs immediately and the customer is notified',
      () async {
    final h = buildHarness();
    h.paymentUploader.customerId = 'cust-1';
    h.sync.shopName = 'My Shop';

    final notifications = <AppNotificationEvent>[];
    final sub = h.notifications.events.listen(notifications.add);

    final saved = await recordPayment(h, amount: 200);
    expect(saved.amount, 200.0);
    expect(saved.syncStatus, SyncStatus.pendingSync);

    final ok = await waitForPayments(h, (queue) => queue.isEmpty);
    expect(ok, isTrue, reason: 'payment queue should drain after a successful upload');
    expect(h.paymentUploader.calls.length, 1);
    expect(h.paymentUploader.created.length, 1);

    expect(
      notifications.any((n) => n.type == AppNotificationType.paymentReceived),
      isTrue,
      reason: 'notification must fire only after the server confirms the payment',
    );
    final notify = notifications.last.data;
    expect(notify['customer_id'], 'cust-1');
    expect(notify['shop_name'], 'My Shop');
    expect(notify['amount'], 200.0);

    await sub.cancel();
    await h.connectivity.close();
  });

  test('Q: payment recorded with no internet stays on the device, never duplicated',
      () async {
    final h = buildHarness();
    h.paymentUploader.failNext = 100000; // network is dead

    final saved = await recordPayment(h, amount: 150);
    expect(saved.syncStatus, SyncStatus.pendingSync);
    expect(saved.amount, 150.0);

    final ok = await waitForPayments(
      h,
      (queue) =>
          queue.length == 1 &&
          queue.single.syncStatus == SyncStatus.syncFailed &&
          queue.single.retryCount >= 1,
    );
    expect(ok, isTrue,
        reason: 'a failed payment upload must leave exactly one queued payment');
    expect(h.paymentUploader.created.length, 0);
    await h.connectivity.close();
  });

  test('R: a queued payment uploads as soon as connectivity returns', () async {
    final h = buildHarness();
    h.paymentUploader.failNext = 100000; // offline first

    await recordPayment(h, amount: 100);
    await waitForPayments(
        h, (queue) => queue.isNotEmpty &&
            queue.single.syncStatus == SyncStatus.syncFailed);

    h.paymentUploader.failNext = 0; // connection restored
    await h.sync.start();
    h.connectivity.add(true);

    final ok = await waitForPayments(h, (queue) => queue.isEmpty);
    expect(ok, isTrue, reason: 'reconnect must trigger the queued payment upload');
    expect(h.paymentUploader.created.length, 1);

    await h.connectivity.close();
  });

  test('S: offline payments survive an app restart (persisted on disk)',
      () async {
    final h = buildHarness();
    h.paymentUploader.failNext = 100000;

    await recordPayment(h, amount: 300);
    await waitForPayments(
        h, (queue) => queue.isNotEmpty &&
            queue.single.syncStatus == SyncStatus.syncFailed);
    final id = (await h.store.getUnsyncedPayments()).single.localPaymentId;

    await h.store.close();

    final reopened = OfflineTransactionStore(
        path: p.join(tempDir.path, 'dube_offline.db'));
    await reopened.ensureOpened();

    final persisted = await reopened.getUnsyncedPayments();
    expect(persisted.length, 1);
    expect(persisted.single.localPaymentId, id);
    expect(persisted.single.amount, 300.0);
    expect(persisted.single.syncStatus, SyncStatus.syncFailed);

    await reopened.close();
    await h.connectivity.close();
  });

  test('T: duplicate delivery of the same payment collapses to one server row',
      () async {
    final h = buildHarness();
    final saved = await recordPayment(h, amount: 100);
    await waitForPayments(h, (queue) => queue.isEmpty);
    expect(h.paymentUploader.created.length, 1);

    // Re-insert the same payment (e.g. the local delete lost the ack). Same
    // idempotency key -> RPC resolves to the existing row.
    await h.store.insertPendingPayment(LocalPayment(
      localPaymentId: saved.id,
      shopId: saved.shopId,
      customerId: saved.customerId,
      customerName: saved.customerName,
      customerPhone: saved.customerPhone,
      amount: saved.amount,
      paymentMethod: saved.paymentMethod,
      createdAt: saved.createdAt,
      notes: saved.notes,
      syncStatus: SyncStatus.pendingSync,
      retryCount: 0,
    ));
    await h.sync.syncAll();
    await waitForPayments(h, (queue) => queue.isEmpty);

    expect(h.paymentUploader.calls.length, 2);
    expect(h.paymentUploader.created.length, 1,
        reason: 'one idempotency key must never become two payment rows');

    await h.connectivity.close();
  });

  test('U: a manual payment retry uploads a stuck payment', () async {
    final h = buildHarness();
    h.paymentUploader.failFor.add(250.0); // payment fails during auto-sync
    await recordPayment(h, amount: 250);
    await waitForPayments(
      h,
      (queue) =>
          queue.length == 1 &&
          queue.single.syncStatus == SyncStatus.syncFailed,
    );

    h.paymentUploader.failFor.clear(); // network recovers
    final result = await h.sync
        .retryPayment((await h.store.getUnsyncedPayments()).single.localPaymentId);

    expect(result.status, SyncRetryStatus.success);
    expect(result.remaining, 0);
    await waitForPayments(h, (queue) => queue.isEmpty);
    expect(h.paymentUploader.created.length, 1);
    await h.connectivity.close();
  });

  test('V: Retry all uploads stuck payments and pending count covers payments',
      () async {
    final h = buildHarness();
    h.uploader.failFor.add('Sugar');
    h.paymentUploader.failFor.addAll([100.0, 200.0]);
    await recordSale(h, product: 'Sugar');
    await recordPayment(h, amount: 100);
    await recordPayment(h, amount: 200);
    await waitFor(h, (queue) => queue.every((t) => t.syncStatus == SyncStatus.syncFailed));
    await waitForPayments(
      h,
      (queue) =>
          queue.length == 2 &&
          queue.every((p) => p.syncStatus == SyncStatus.syncFailed),
    );

    expect(await h.sync.pendingCount(), 3,
        reason: 'pending count must combine sales and payments');
    expect(await h.sync.paymentPendingCount(), 2);

    h.uploader.failFor.clear();
    h.paymentUploader.failFor.clear();
    final result = await h.sync.retryAll();

    expect(result.status, SyncRetryStatus.success);
    expect(result.remaining, 0);
    await waitFor(h, (queue) => queue.isEmpty);
    await waitForPayments(h, (queue) => queue.isEmpty);
    expect(h.uploader.created.length, 1);
    expect(h.paymentUploader.created.length, 2);
    await h.connectivity.close();
  });
}
