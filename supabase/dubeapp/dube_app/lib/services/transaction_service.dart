import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/balance.dart';
import '../models/local_payment.dart';
import '../models/local_transaction.dart';
import 'auth_service.dart';
import 'offline_transaction_store.dart';
import 'session_cache.dart';
import 'sync_service.dart';

/// Payment state of a transaction.
enum PaymentStatus {
  unpaid('unpaid'),
  paid('paid');

  const PaymentStatus(this.apiValue);

  final String apiValue;
}

/// The shop owned by a shopper (mirrors the `shops` table).
class ShopAccount {
  const ShopAccount({required this.id, required this.name});

  final String id;
  final String name;
}

/// A single credit sale stored in the `transactions` table.
///
/// [customerId] is null until the phone number matches a registered profile;
/// the database links it automatically whenever the customer registers.
class TransactionRecord {
  const TransactionRecord({
    required this.id,
    required this.shopId,
    required this.customerName,
    required this.customerPhone,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
    required this.status,
    required this.createdAt,
    this.customerId,
    this.dueDate,
    this.paidAt,
    this.notes,
    this.syncStatus = SyncStatus.synced,
  });

  final String id;
  final String shopId;
  final String? customerId;
  final String customerName;
  final String customerPhone;
  final String productName;
  final double quantity;
  final double unitPrice;
  final double totalPrice;
  final PaymentStatus status;
  final DateTime? dueDate;
  final DateTime? paidAt;
  final DateTime createdAt;
  final String? notes;

  /// Queue state of this record. Records loaded from Supabase are always
  /// [SyncStatus.synced]; records created offline carry their real queue state.
  final SyncStatus syncStatus;

  bool get isPaid => status == PaymentStatus.paid;
  bool get hasAccount => customerId != null;

  /// True while this record only exists on the device (not yet confirmed by
  /// Supabase).
  bool get isLocalOnly => syncStatus != SyncStatus.synced;

  factory TransactionRecord.fromRow(Map<String, dynamic> row) {
    return TransactionRecord(
      id: row['id'] as String,
      shopId: row['shop_id'] as String,
      customerId: row['customer_id'] as String?,
      customerName: (row['customer_name'] as String? ?? '').trim(),
      customerPhone: (row['customer_phone'] as String? ?? '').trim(),
      productName: (row['product_name'] as String? ?? '').trim(),
      quantity: (row['quantity'] as num).toDouble(),
      unitPrice: (row['unit_price'] as num).toDouble(),
      totalPrice: (row['total_price'] as num).toDouble(),
      status: (row['payment_status'] as String? ?? 'unpaid') ==
              PaymentStatus.paid.apiValue
          ? PaymentStatus.paid
          : PaymentStatus.unpaid,
      dueDate: row['due_date'] == null
          ? null
          : DateTime.parse(row['due_date'] as String),
      paidAt: row['paid_at'] == null
          ? null
          : DateTime.parse(row['paid_at'] as String).toLocal(),
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      notes: row['notes'] as String?,
    );
  }

  /// Maps a device-only sale to the dashboard's record type.
  factory TransactionRecord.fromLocal(LocalTransaction txn) {
    return TransactionRecord(
      id: txn.localTransactionId,
      shopId: txn.shopId,
      customerId: txn.customerId,
      customerName: txn.customerName,
      customerPhone: txn.customerPhone,
      productName: txn.productName,
      quantity: txn.quantity,
      unitPrice: txn.unitPrice,
      totalPrice: txn.totalPrice,
      status: PaymentStatus.unpaid,
      dueDate: txn.dueDate,
      createdAt: txn.createdAt.toLocal(),
      notes: txn.notes,
      syncStatus: txn.syncStatus,
    );
  }
}

/// A single payment stored in the `payments` table.
///
/// A payment is a separate ledger entry: recording one never modifies or
/// deletes the original credit-sale transaction it settles. The customer's
/// outstanding balance is always `SUM(transactions.total_price) - SUM(payments.amount)`.
class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.shopId,
    required this.customerName,
    required this.customerPhone,
    required this.amount,
    required this.paymentMethod,
    required this.createdAt,
    this.customerId,
    this.notes,
    this.syncStatus = SyncStatus.synced,
  });

  final String id;
  final String shopId;
  final String? customerId;
  final String customerName;
  final String customerPhone;
  final double amount;
  final PaymentMethod paymentMethod;
  final DateTime createdAt;
  final String? notes;

  /// Queue state of this record. Records loaded from Supabase are always
  /// [SyncStatus.synced]; records created offline carry their real queue state.
  final SyncStatus syncStatus;

  bool get hasAccount => customerId != null;

  /// True while this record only exists on the device (not yet confirmed by
  /// Supabase).
  bool get isLocalOnly => syncStatus != SyncStatus.synced;

  factory PaymentRecord.fromRow(Map<String, dynamic> row) {
    return PaymentRecord(
      id: row['id'] as String,
      shopId: row['shop_id'] as String,
      customerId: row['customer_id'] as String?,
      customerName: (row['customer_name'] as String? ?? '').trim(),
      customerPhone: (row['customer_phone'] as String? ?? '').trim(),
      amount: (row['amount'] as num).toDouble(),
      paymentMethod:
          PaymentMethod.fromDbValue(row['payment_method'] as String?),
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      notes: row['notes'] as String?,
    );
  }

  /// Maps a device-only payment to the dashboard's record type.
  factory PaymentRecord.fromLocal(LocalPayment payment) {
    return PaymentRecord(
      id: payment.localPaymentId,
      shopId: payment.shopId,
      customerId: payment.customerId,
      customerName: payment.customerName,
      customerPhone: payment.customerPhone,
      amount: payment.amount,
      paymentMethod: payment.paymentMethod,
      createdAt: payment.createdAt.toLocal(),
      notes: payment.notes,
      syncStatus: payment.syncStatus,
    );
  }
}

/// A customer as seen by a shop owner: every transaction and payment recorded
/// against one phone number at their shop, grouped together.
class ShopCustomer {
  const ShopCustomer({
    required this.key,
    required this.name,
    required this.phone,
    required this.transactions,
    this.payments = const [],
  });

  final String key;
  final String name;
  final String phone;
  final List<TransactionRecord> transactions;
  final List<PaymentRecord> payments;

  /// The customer's financial summary, computed by the single centralized
  /// balance formula (see [calculateBalance]). Pending local records included
  /// in [transactions] / [payments] affect it, so the owner sees the balance
  /// immediately even before the queue reaches Supabase.
  CustomerBalance get balance => calculateBalance(
        credits: [
          for (final t in transactions)
            BalanceItem(id: t.id, amount: t.totalPrice),
        ],
        payments: [
          for (final p in payments)
            BalanceItem(id: p.id, amount: p.amount),
        ],
      );

  /// Every credit sale made at the shop, paid or not.
  double get totalSales => balance.totalCreditSales;

  /// Everything this customer has paid at the shop.
  double get totalPaid => balance.totalPayments;

  /// Ledger balance: total credit sales minus total payments.
  double get outstandingBalance => balance.outstanding;

  int get transactionCount => transactions.length;

  int get paymentCount => payments.length;

  bool get hasAccount =>
      transactions.any((t) => t.customerId != null) ||
      payments.any((p) => p.customerId != null);
}

/// A sale as seen by the customer who owes it.
class MyTransaction {
  const MyTransaction({
    required this.id,
    required this.shopName,
    required this.customerName,
    required this.customerPhone,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
    required this.status,
    required this.createdAt,
    this.dueDate,
    this.paidAt,
    this.notes,
    this.syncStatus = SyncStatus.synced,
  });

  final String id;
  final String shopName;
  final String customerName;
  final String customerPhone;
  final String productName;
  final double quantity;
  final double unitPrice;
  final double totalPrice;
  final PaymentStatus status;
  final DateTime? dueDate;
  final DateTime? paidAt;
  final DateTime createdAt;
  final String? notes;

  /// Queue state of this record. Rows the customer loads from Supabase are
  /// always [SyncStatus.synced] — customers never record offline — but the
  /// model carries the state so a local-only record can be rendered with a
  /// "Pending synchronization" marker wherever one exists.
  final SyncStatus syncStatus;

  bool get isPaid => status == PaymentStatus.paid;
  bool get isSynced => syncStatus == SyncStatus.synced;
  bool get isLocalOnly => syncStatus != SyncStatus.synced;

  factory MyTransaction.fromRow(Map<String, dynamic> row) {
    final shop = row['shops'] as Map<String, dynamic>?;
    return MyTransaction(
      id: row['id'] as String,
      shopName: (shop?['shop_name'] as String? ?? '').trim(),
      customerName: (row['customer_name'] as String? ?? '').trim(),
      customerPhone: (row['customer_phone'] as String? ?? '').trim(),
      productName: (row['product_name'] as String? ?? '').trim(),
      quantity: (row['quantity'] as num).toDouble(),
      unitPrice: (row['unit_price'] as num).toDouble(),
      totalPrice: (row['total_price'] as num).toDouble(),
      status: (row['payment_status'] as String? ?? 'unpaid') ==
              PaymentStatus.paid.apiValue
          ? PaymentStatus.paid
          : PaymentStatus.unpaid,
      dueDate: row['due_date'] == null
          ? null
          : DateTime.parse(row['due_date'] as String),
      paidAt: row['paid_at'] == null
          ? null
          : DateTime.parse(row['paid_at'] as String).toLocal(),
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      notes: row['notes'] as String?,
      syncStatus: SyncStatus.synced,
    );
  }
}

/// A payment as seen by the customer who made it.
class MyPayment {
  const MyPayment({
    required this.id,
    required this.shopName,
    required this.customerName,
    required this.customerPhone,
    required this.amount,
    required this.paymentMethod,
    required this.createdAt,
    this.notes,
    this.syncStatus = SyncStatus.synced,
  });

  final String id;
  final String shopName;
  final String customerName;
  final String customerPhone;
  final double amount;
  final PaymentMethod paymentMethod;
  final DateTime createdAt;
  final String? notes;

  /// Queue state of this record (see [MyTransaction.syncStatus]).
  final SyncStatus syncStatus;

  bool get isSynced => syncStatus == SyncStatus.synced;
  bool get isLocalOnly => syncStatus != SyncStatus.synced;

  factory MyPayment.fromRow(Map<String, dynamic> row) {
    final shop = row['shops'] as Map<String, dynamic>?;
    return MyPayment(
      id: row['id'] as String,
      shopName: (shop?['shop_name'] as String? ?? '').trim(),
      customerName: (row['customer_name'] as String? ?? '').trim(),
      customerPhone: (row['customer_phone'] as String? ?? '').trim(),
      amount: (row['amount'] as num).toDouble(),
      paymentMethod:
          PaymentMethod.fromDbValue(row['payment_method'] as String?),
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      notes: row['notes'] as String?,
      syncStatus: SyncStatus.synced,
    );
  }
}

/// Persists credit sales and payments in the `transactions` / `payments`
/// tables.
///
/// Phone numbers are normalised to one consistent format (`251...`). The
/// database trigger links a sale to the matching customer profile by phone; a
/// second trigger attaches previously unlinked sales when the customer
/// registers. Row Level Security keeps every shop owner and customer isolated.
class TransactionService {
  TransactionService(
    this._client, {
    this.offlineStore,
    this.syncService,
    SessionCache? cache,
  }) : _cache = cache ?? SessionCache();

  final SupabaseClient _client;

  /// Device queue used to record sales before the network is touched. When
  /// null, [recordCreditSale] falls back to a direct online insert.
  final OfflineTransactionStore? offlineStore;

  /// Uploads queued sales when connectivity returns. When null, [recordCreditSale]
  /// falls back to a direct online insert.
  final SyncService? syncService;

  /// Durable cache of the last-known shop, used to open the dashboard offline
  /// after a successful login.
  final SessionCache _cache;

  /// Bound on startup reads. The cached snapshot is rendered immediately, so a
  /// slow or unreachable Supabase must never keep the app on a spinner.
  static const Duration readTimeout = Duration(seconds: 3);

  /// True once the connectivity listener has reported no internet. A null
  /// [syncService] (e.g. in unit tests) behaves as "unknown" and still tries.
  bool get _isOffline => syncService?.isOnline == false;

  final StreamController<void> _dataUpdated = StreamController<void>.broadcast();

  /// Emits whenever a background refresh replaces the cached shop snapshot.
  /// Screens listen here to repaint without ever blocking on the network.
  Stream<void> get updates => _dataUpdated.stream;

  final Set<String> _refreshing = <String>{};
  final Map<String, DateTime> _lastRefresh = <String, DateTime>{};

  /// Minimum gap between automatic refreshes of the same shop, so a stream
  /// notification can never trigger an endless refresh loop.
  static const Duration refreshCooldown = Duration(seconds: 10);

  void dispose() {
    _dataUpdated.close();
  }

  String _snapshotKey(String shopId) => 'dube.session.customers.$shopId';

  Future<Map<String, dynamic>?> _readSnapshot(String shopId) =>
      _cache.read(_snapshotKey(shopId));

  Future<void> _writeSnapshot(
    String shopId, {
    dynamic transactions,
    dynamic payments,
  }) async {
    final existing = await _readSnapshot(shopId) ?? <String, dynamic>{};
    await _cache.write(_snapshotKey(shopId), {
      'transactions': transactions ?? existing['transactions'] ?? const [],
      'payments': payments ?? existing['payments'] ?? const [],
    });
  }

  /// Loads the shop owned by [ownerId], if any.
  ///
  /// The app models a single shop per owner, but a legacy/merged account may
  /// end up with several rows. Ordered fetch with a limit keeps that case
  /// deterministic (oldest shop wins) instead of `maybeSingle` throwing on
  /// multiple matches.
  Future<ShopAccount?> fetchShop(String ownerId) async {
    // Always have the cached shop ready before touching the network.
    final cached = await _cache.read(SessionCache.shopKey(ownerId));
    final cachedId = cached?['id'];
    ShopAccount? cachedShop;
    if (cached != null && cachedId is String && cachedId.isNotEmpty) {
      cachedShop = ShopAccount(
        id: cachedId,
        name: (cached['name'] as String? ?? '').trim(),
      );
    }
    // Offline: return the cached shop without waiting for a connection timeout.
    if (_isOffline) {
      if (cachedShop != null) return cachedShop;
      throw StateError('No cached shop and no internet connection');
    }

    try {
      final row = await _client
          .from('shops')
          .select('id, shop_name')
          .eq('owner_id', ownerId)
          .order('created_at', ascending: true)
          .limit(1)
          .maybeSingle()
          .timeout(readTimeout);
      if (row == null) return null;
      final shop = ShopAccount(
        id: row['id'] as String,
        name: (row['shop_name'] as String? ?? '').trim(),
      );
      await _cache.write(SessionCache.shopKey(ownerId), {
        'id': shop.id,
        'name': shop.name,
      });
      return shop;
    } catch (_) {
      // Offline or a transient failure: use the shop cached on the last
      // successful load so the shopkeeper still reaches the dashboard.
      if (cachedShop != null) return cachedShop;
      rethrow;
    }
  }

  /// Loads every customer (grouped by phone) who has a transaction or a
  /// payment at [shopId], with their transactions and payments. Records
  /// created on this device but not yet confirmed by Supabase are included so
  /// the shop owner sees them immediately even while offline.
  Future<List<ShopCustomer>> fetchCustomers(String shopId) async {
    final cached = await _readSnapshot(shopId);
    if (cached != null) {
      // Return the cached register immediately and refresh in the background.
      // A dead connection can no longer hold the dashboard on a spinner.
      _scheduleRefresh(shopId);
      final rows = (cached['transactions'] as List?) ?? const [];
      final paymentRows = (cached['payments'] as List?) ?? const [];
      return _assembleCustomers(rows, paymentRows, shopId);
    }

    dynamic rows = const [];
    dynamic paymentRows = const [];
    if (!_isOffline) {
      try {
        rows = await _client
            .from('transactions')
            .select('*')
            .eq('shop_id', shopId)
            .order('created_at', ascending: false)
            .timeout(readTimeout);
        paymentRows = await _client
            .from('payments')
            .select('*')
            .eq('shop_id', shopId)
            .order('created_at', ascending: false)
            .timeout(readTimeout);
        await _writeSnapshot(
          shopId,
          transactions: rows,
          payments: paymentRows,
        );
      } catch (_) {
        // First launch with no cache and no connection: show queued rows only.
      }
    }

    return _assembleCustomers(rows, paymentRows, shopId);
  }

  /// Refreshes the snapshot without making callers wait for it. At most one
  /// refresh runs per shop, and notifications are rate-limited so screens can
  /// safely reload when [updates] fires.
  void _scheduleRefresh(String shopId) {
    if (_isOffline || _refreshing.contains(shopId)) return;
    final last = _lastRefresh[shopId];
    if (last != null &&
        DateTime.now().difference(last) < refreshCooldown) {
      return;
    }
    _lastRefresh[shopId] = DateTime.now();
    _refreshing.add(shopId);

    unawaited(() async {
      try {
        final rows = await _client
            .from('transactions')
            .select('*')
            .eq('shop_id', shopId)
            .order('created_at', ascending: false)
            .timeout(readTimeout);
        final paymentRows = await _client
            .from('payments')
            .select('*')
            .eq('shop_id', shopId)
            .order('created_at', ascending: false)
            .timeout(readTimeout);
        await _writeSnapshot(
          shopId,
          transactions: rows,
          payments: paymentRows,
        );
        _dataUpdated.add(null);
      } catch (_) {
        // Keep the last good snapshot; the next screen visit retries.
      } finally {
        _refreshing.remove(shopId);
      }
    }());
  }

  /// Builds a customer list from raw server (or cached) rows plus the sales
  /// still queued on this device, without touching the network.
  Future<List<ShopCustomer>> _assembleCustomers(
      dynamic rows, dynamic paymentRows, String shopId) async {
    final groups = <String, List<TransactionRecord>>{};
    final paymentGroups = <String, List<PaymentRecord>>{};

    final localPending =
        await offlineStore?.getUnsyncedForShop(shopId) ?? const [];
    for (final txn in localPending) {
      final record = TransactionRecord.fromLocal(txn);
      groups.putIfAbsent(_customerKey(record), () => []).add(record);
    }

    for (final row in rows) {
      final record = TransactionRecord.fromRow(row);
      groups.putIfAbsent(_customerKey(record), () => []).add(record);
    }

    final localPendingPayments =
        await offlineStore?.getUnsyncedPaymentsForShop(shopId) ?? const [];
    for (final payment in localPendingPayments) {
      final record = PaymentRecord.fromLocal(payment);
      paymentGroups.putIfAbsent(_paymentKey(record), () => []).add(record);
    }

    for (final row in paymentRows) {
      final record = PaymentRecord.fromRow(row);
      paymentGroups.putIfAbsent(_paymentKey(record), () => []).add(record);
    }

    final customers = <String, ShopCustomer>{};
    final keys = {...groups.keys, ...paymentGroups.keys};
    for (final key in keys) {
      final transactions = (groups[key] ?? [])
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final payments = (paymentGroups[key] ?? [])
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      final firstTxn = transactions.isNotEmpty ? transactions.first : null;
      final firstPayment = payments.isNotEmpty ? payments.first : null;
      customers[key] = ShopCustomer(
        key: key,
        name: firstTxn?.customerName ?? firstPayment!.customerName,
        phone: firstTxn?.customerPhone ?? firstPayment!.customerPhone,
        transactions: transactions,
        payments: payments,
      );
    }

    final customerList = customers.values.toList();
    DateTime newestOf(ShopCustomer c) {
      final txnDate = c.transactions.isNotEmpty
          ? c.transactions.first.createdAt
          : null;
      final paymentDate =
          c.payments.isNotEmpty ? c.payments.first.createdAt : null;
      if (txnDate == null && paymentDate == null) return DateTime(0);
      if (txnDate == null) return paymentDate!;
      if (paymentDate == null) return txnDate;
      return txnDate.isAfter(paymentDate) ? txnDate : paymentDate;
    }

    customerList.sort((a, b) => newestOf(b).compareTo(newestOf(a)));
    return customerList;
  }

  /// Returns the last cached customer snapshot for [shopId] without hitting the
  /// network, or null when nothing is cached yet.
  Future<List<ShopCustomer>?> cachedCustomers(String shopId) async {
    final cached = await _readSnapshot(shopId);
    if (cached == null) return null;
    final rows = (cached['transactions'] as List?) ?? const [];
    final paymentRows = (cached['payments'] as List?) ?? const [];
    return _assembleCustomers(rows, paymentRows, shopId);
  }

  /// Returns the last cached payments for [shopId] without hitting the
  /// network, or null when nothing is cached yet. Locally queued payments are
  /// included so a sale recorded offline is visible immediately.
  Future<List<PaymentRecord>?> cachedPayments(String shopId) async {
    final cached = await _readSnapshot(shopId);
    if (cached == null) return null;
    final rows = (cached['payments'] as List?) ?? const [];
    return _paymentRecords(rows, shopId, includeLocal: true);
  }

  /// Maps cached/server payment rows to records and, when requested, prepends
  /// payments still queued on this device.
  Future<List<PaymentRecord>> _paymentRecords(
    dynamic rows,
    String shopId, {
    required bool includeLocal,
  }) async {
    final records = <PaymentRecord>[
      for (final row in rows)
        PaymentRecord.fromRow(row as Map<String, dynamic>),
    ];
    if (includeLocal) {
      final store = offlineStore;
      if (store != null) {
        final localPending = await store.getUnsyncedPaymentsForShop(shopId);
        records.addAll(localPending.map(PaymentRecord.fromLocal));
      }
    }
    return records;
  }

  /// Loads a single customer by phone number at [shopId].
  Future<ShopCustomer?> fetchCustomer(String shopId, String phone) async {
    final customers = await fetchCustomers(shopId);
    final normalized = AuthService.normalizePhone(phone);
    for (final customer in customers) {
      if (customer.phone.isNotEmpty &&
          AuthService.normalizePhone(customer.phone) == normalized) {
        return customer;
      }
    }
    return null;
  }

  /// Records a new credit sale.
  ///
  /// [totalPrice] is derived from quantity * unit price. The database links
  /// the sale to the matching customer profile by [customerPhone] if one
  /// exists; otherwise [customerId] stays null and is linked on registration.
  Future<TransactionRecord> addTransaction({
    required String shopId,
    required String customerName,
    required String customerPhone,
    required String productName,
    required double quantity,
    required double unitPrice,
    DateTime? dueDate,
    String? notes,
  }) async {
    final trimmedName = customerName.trim();
    final trimmedPhone = customerPhone.trim().isEmpty
        ? ''
        : AuthService.normalizePhone(customerPhone.trim());
    final trimmedProduct = productName.trim();
    final trimmedNotes = notes?.trim();
    final totalPrice = quantity * unitPrice;

    final row = await _client
        .from('transactions')
        .insert({
          'shop_id': shopId,
          'customer_name': trimmedName,
          'customer_phone': trimmedPhone,
          'product_name': trimmedProduct,
          'quantity': quantity,
          'unit_price': unitPrice,
          'total_price': totalPrice,
          'due_date': dueDate == null ? null : _formatDateOnly(dueDate),
          'notes': trimmedNotes == null || trimmedNotes.isEmpty
              ? null
              : trimmedNotes,
        })
        .select()
        .single();

    return TransactionRecord.fromRow(row);
  }

  /// Records a new credit sale offline-first.
  ///
  /// The sale is written to the device queue *before* any network call and a
  /// permanent UUID is assigned as the idempotency key, so even if the app is
  /// killed before the response arrives, a retry can never create a duplicate.
  /// When a sync service is wired up, the upload happens in the background and
  /// the customer is notified only after Supabase confirms the insert.
  ///
  /// When no offline store / sync service is configured (e.g. isolated tests),
  /// this falls back to a direct online insert.
  Future<TransactionRecord> recordCreditSale({
    required String shopId,
    required String customerName,
    required String customerPhone,
    required String productName,
    required double quantity,
    required double unitPrice,
    DateTime? dueDate,
    String? notes,
  }) async {
    final trimmedName = customerName.trim();
    final trimmedPhone = customerPhone.trim().isEmpty
        ? ''
        : AuthService.normalizePhone(customerPhone.trim());
    final trimmedProduct = productName.trim();
    final trimmedNotes = notes?.trim();
    final totalPrice = quantity * unitPrice;

    final store = offlineStore;
    final sync = syncService;
    if (store == null || sync == null) {
      return addTransaction(
        shopId: shopId,
        customerName: trimmedName,
        customerPhone: trimmedPhone,
        productName: trimmedProduct,
        quantity: quantity,
        unitPrice: unitPrice,
        dueDate: dueDate,
        notes: trimmedNotes,
      );
    }

    final local = LocalTransaction(
      localTransactionId: const Uuid().v4(),
      shopId: shopId,
      customerName: trimmedName,
      customerPhone: trimmedPhone,
      productName: trimmedProduct,
      quantity: quantity,
      unitPrice: unitPrice,
      totalPrice: totalPrice,
      createdAt: DateTime.now(),
      dueDate: dueDate,
      notes: trimmedNotes == null || trimmedNotes.isEmpty ? null : trimmedNotes,
      syncStatus: SyncStatus.pendingSync,
      retryCount: 0,
    );

    await store.insertPending(local);
    unawaited(sync.requestSync());
    return TransactionRecord.fromLocal(local);
  }

  /// Records a payment offline-first (mirrors [recordCreditSale]).
  ///
  /// The payment is written to the device queue *before* any network call and
  /// a permanent UUID is assigned as the idempotency key, so even if the app
  /// is killed before the response arrives, a retry can never double-record a
  /// payment. When a sync service is wired up, the upload happens in the
  /// background and the customer is notified only after Supabase confirms the
  /// insert.
  ///
  /// When no offline store / sync service is configured (e.g. isolated tests),
  /// this falls back to a direct online insert.
  Future<PaymentRecord> recordPayment({
    required String shopId,
    required String customerName,
    required String customerPhone,
    required double amount,
    required PaymentMethod paymentMethod,
    String? customerId,
    String? notes,
  }) async {
    if (amount <= 0) {
      throw ArgumentError('amount must be positive');
    }
    final trimmedName = customerName.trim();
    final trimmedPhone = customerPhone.trim().isEmpty
        ? ''
        : AuthService.normalizePhone(customerPhone.trim());
    final trimmedNotes = notes?.trim();

    final store = offlineStore;
    final sync = syncService;
    if (store == null || sync == null) {
      return addPayment(
        shopId: shopId,
        customerName: trimmedName,
        customerPhone: trimmedPhone,
        amount: amount,
        paymentMethod: paymentMethod,
        customerId: customerId,
        notes: trimmedNotes,
      );
    }

    final local = LocalPayment(
      localPaymentId: const Uuid().v4(),
      shopId: shopId,
      customerId: customerId,
      customerName: trimmedName,
      customerPhone: trimmedPhone,
      amount: amount,
      paymentMethod: paymentMethod,
      createdAt: DateTime.now(),
      notes: trimmedNotes == null || trimmedNotes.isEmpty ? null : trimmedNotes,
      syncStatus: SyncStatus.pendingSync,
      retryCount: 0,
    );

    await store.insertPendingPayment(local);
    unawaited(sync.requestSync());
    return PaymentRecord.fromLocal(local);
  }

  /// Direct online payment insert (used when no offline store / sync service
  /// is configured, e.g. isolated tests). Never modifies the original
  /// credit-sale rows.
  Future<PaymentRecord> addPayment({
    required String shopId,
    required String customerName,
    required String customerPhone,
    required double amount,
    required PaymentMethod paymentMethod,
    String? customerId,
    String? notes,
  }) async {
    final trimmedName = customerName.trim();
    final trimmedPhone = customerPhone.trim().isEmpty
        ? ''
        : AuthService.normalizePhone(customerPhone.trim());
    final trimmedNotes = notes?.trim();

    final row = await _client
        .from('payments')
        .insert({
          'shop_id': shopId,
          'customer_id': customerId,
          'customer_name': trimmedName,
          'customer_phone': trimmedPhone,
          'amount': amount,
          'payment_method': paymentMethod.dbValue,
          'notes': trimmedNotes == null || trimmedNotes.isEmpty
              ? null
              : trimmedNotes,
        })
        .select()
        .single();

    return PaymentRecord.fromRow(row);
  }

  /// Loads every payment recorded at [shopId] (for the shop owner).
  Future<List<PaymentRecord>> fetchPayments(String shopId) async {
    final cached = await _readSnapshot(shopId);
    if (cached != null) {
      _scheduleRefresh(shopId);
      final rows = (cached['payments'] as List?) ?? const [];
      return _paymentRecords(rows, shopId, includeLocal: true);
    }

    dynamic rows = const [];
    if (!_isOffline) {
      try {
        rows = await _client
            .from('payments')
            .select('*')
            .eq('shop_id', shopId)
            .order('created_at', ascending: false)
            .timeout(readTimeout);
        await _writeSnapshot(shopId, payments: rows);
      } catch (_) {
        // Keep the cached snapshot; queued local payments are added below.
      }
    }

    return _paymentRecords(rows, shopId, includeLocal: true);
  }

  /// Server-side customer search scoped to [shopId].
  ///
  /// Only the matching rows are downloaded (never the whole shop), matching on
  /// customer name or phone with `ilike`. The caller's own shop is enforced by
  /// the `.eq('shop_id', shopId)` filter and by RLS. Results are grouped by
  /// customer (phone when present, otherwise by name) and ranked by the number
  /// of matching rows.
  Future<List<CustomerMatch>> searchCustomers(
    String shopId,
    String query, {
    int limit = 30,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final namePattern = '%$trimmed%';
    final phonePattern = _phoneSearchPattern(trimmed);

    var filter = 'customer_name.ilike.$namePattern,product_name.ilike.$namePattern';
    final builder = _client
        .from('transactions')
        .select('customer_name, customer_phone')
        .eq('shop_id', shopId);
    if (phonePattern != null) {
      filter = 'customer_name.ilike.$namePattern,customer_phone.ilike.$phonePattern';
    }

    final rows = await builder
        .or(filter)
        .order('created_at', ascending: false)
        .limit(limit);
    final buckets = <String, _CustomerBucket>{};
    for (final row in rows as List) {
      final name = (row as Map<String, dynamic>)['customer_name'] as String? ?? '';
      final phone = row['customer_phone'] as String? ?? '';
      if (name.trim().isEmpty && phone.trim().isEmpty) continue;
      final key = phone.trim().isNotEmpty
          ? 'phone:${AuthService.normalizePhone(phone.trim())}'
          : 'name:${name.trim()}';
      final bucket = buckets.putIfAbsent(key, () => _CustomerBucket());
      bucket.name = name.trim();
      bucket.phone = phone.trim();
      bucket.matchedSales++;
    }

    final results = buckets.values
        .map((b) =>
            CustomerMatch(name: b.name, phone: b.phone, matchedSales: b.matchedSales))
        .toList()
      ..sort((a, b) => b.matchedSales.compareTo(a.matchedSales));
    return results;
  }

  /// Distinct product names at [shopId] matching [query] (server-side `ilike`).
  Future<List<String>> searchProducts(
    String shopId,
    String query, {
    int limit = 30,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final rows = await _client
        .from('transactions')
        .select('product_name')
        .eq('shop_id', shopId)
        .ilike('product_name', '%$trimmed%')
        .order('created_at', ascending: false)
        .limit(limit);
    final seen = <String>{};
    final names = <String>[];
    for (final row in rows as List) {
      final name = (row as Map<String, dynamic>)['product_name'] as String?;
      final trimmedName = name?.trim();
      if (trimmedName == null || trimmedName.isEmpty || !seen.add(trimmedName)) {
        continue;
      }
      names.add(trimmedName);
    }
    names.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return names;
  }

  /// Server-side transaction search scoped to [shopId].
  ///
  /// Matches customer name, customer phone, or product name with `ilike`,
  /// and can be narrowed by an optional [dateFrom]/[dateTo] window (inclusive
  /// start, exclusive end, both in local time). Rows are newest first.
  Future<List<TransactionRecord>> searchTransactions(
    String shopId,
    String query, {
    DateTime? dateFrom,
    DateTime? dateTo,
    int limit = 50,
  }) async {
    final trimmed = query.trim();
    var builder = _client
        .from('transactions')
        .select('*')
        .eq('shop_id', shopId);

    if (trimmed.isNotEmpty) {
      final phonePattern = _phoneSearchPattern(trimmed);
      final namePattern = '%$trimmed%';
      final filter = phonePattern == null
          ? 'customer_name.ilike.$namePattern,product_name.ilike.$namePattern'
          : 'customer_name.ilike.$namePattern,customer_phone.ilike.$phonePattern,product_name.ilike.$namePattern';
      builder = builder.or(filter);
    }
    if (dateFrom != null) {
      builder = builder.gte('created_at', dateFrom.toUtc().toIso8601String());
    }
    if (dateTo != null) {
      builder = builder.lt('created_at', dateTo.toUtc().toIso8601String());
    }
    final rows = await builder.order('created_at', ascending: false).limit(limit);
    return (rows as List)
        .map((row) => TransactionRecord.fromRow(row as Map<String, dynamic>))
        .toList();
  }

  /// Loads one customer's records without scanning the shop's full dataset.
  ///
  /// Used by search so tapping a match downloads only that customer's rows
  /// plus that customer's pending offline rows, instead of the entire shop.
  Future<ShopCustomer?> fetchCustomerByPhone(String shopId, String phone) async {
    final normalized = AuthService.normalizePhone(phone);
    final txnRows = await _client
        .from('transactions')
        .select('*')
        .eq('shop_id', shopId)
        .eq('customer_phone', normalized)
        .order('created_at', ascending: false);
    final paymentRows = await _client
        .from('payments')
        .select('*')
        .eq('shop_id', shopId)
        .eq('customer_phone', normalized)
        .order('created_at', ascending: false);

    final store = offlineStore;
    final transactions = <TransactionRecord>[];
    final payments = <PaymentRecord>[];
    if (store != null) {
      final localTxns = await store.getUnsyncedForShop(shopId);
      final localPayments = await store.getUnsyncedPaymentsForShop(shopId);
      for (final local in localTxns) {
        if (local.customerPhone.isEmpty) continue;
        if (AuthService.normalizePhone(local.customerPhone) != normalized) {
          continue;
        }
        transactions.add(TransactionRecord.fromLocal(local));
      }
      for (final local in localPayments) {
        if (local.customerPhone.isEmpty) continue;
        if (AuthService.normalizePhone(local.customerPhone) != normalized) {
          continue;
        }
        payments.add(PaymentRecord.fromLocal(local));
      }
    }

    transactions.addAll((txnRows as List)
        .map((row) => TransactionRecord.fromRow(row as Map<String, dynamic>)));
    payments.addAll((paymentRows as List)
        .map((row) => PaymentRecord.fromRow(row as Map<String, dynamic>)));
    transactions.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    payments.sort((a, b) => b.createdAt.compareTo(a.createdAt));

    if (transactions.isEmpty && payments.isEmpty) return null;
    return ShopCustomer(
      key: 'phone:$normalized',
      name: transactions.isNotEmpty
          ? transactions.first.customerName
          : payments.first.customerName,
      phone: transactions.isNotEmpty
          ? transactions.first.customerPhone
          : payments.first.customerPhone,
      transactions: transactions,
      payments: payments,
    );
  }

  /// Loads every payment the logged-in customer has made, across all shops.
  Future<List<MyPayment>> fetchMyPayments() async {
    final rows = await _client
        .from('payments')
        .select('*, shops(shop_name)')
        .order('created_at', ascending: false);
    return (rows as List)
        .map((row) => MyPayment.fromRow(row as Map<String, dynamic>))
        .toList();
  }

  /// Edits the saleable fields of an existing transaction.
  Future<TransactionRecord> updateTransaction({
    required String id,
    required String productName,
    required double quantity,
    required double unitPrice,
    DateTime? dueDate,
    String? notes,
  }) async {
    final trimmedProduct = productName.trim();
    final trimmedNotes = notes?.trim();
    final row = await _client
        .from('transactions')
        .update({
          'product_name': trimmedProduct,
          'quantity': quantity,
          'unit_price': unitPrice,
          'total_price': quantity * unitPrice,
          'due_date': dueDate == null ? null : _formatDateOnly(dueDate),
          'notes': trimmedNotes == null || trimmedNotes.isEmpty
              ? null
              : trimmedNotes,
        })
        .eq('id', id)
        .select()
        .single();
    return TransactionRecord.fromRow(row);
  }

  /// Marks a transaction as paid (or back to unpaid).
  Future<void> setTransactionPaid(String id, {required bool isPaid}) async {
    await _client.from('transactions').update({
      'payment_status': isPaid
          ? PaymentStatus.paid.apiValue
          : PaymentStatus.unpaid.apiValue,
      'paid_at': isPaid ? DateTime.now().toUtc().toIso8601String() : null,
    }).eq('id', id);
  }

  /// Permanently removes a sale. Only the shop owner may do this (RLS).
  ///
  /// Sales that only exist on this device (recorded while offline and never
  /// confirmed by Supabase) are removed straight from the local queue — the
  /// server row does not exist yet, so a server delete would be a silent no-op
  /// and the sale would reappear after the next reload.
  Future<void> deleteTransaction(String id) async {
    final store = offlineStore;
    if (store != null) {
      final local = await store.getById(id);
      if (local != null) {
        await store.removeSynced(id);
        return;
      }
    }
    await _client.from('transactions').delete().eq('id', id);
  }

  /// Permanently removes a customer and every one of their sales at this shop.
  Future<void> deleteCustomer(ShopCustomer customer) async {
    for (final transaction in customer.transactions) {
      await deleteTransaction(transaction.id);
    }
  }

  /// Loads every sale the logged-in customer owes, across all shops.
  Future<List<MyTransaction>> fetchMyTransactions() async {
    final rows = await _client
        .from('transactions')
        .select('*, shops(shop_name)')
        .order('created_at', ascending: false);
    return (rows as List)
        .map((row) => MyTransaction.fromRow(row as Map<String, dynamic>))
        .toList();
  }

  /// Builds an `ilike` pattern for a phone search term, or null if the term
  /// cannot be treated as a phone number (so name-only queries still work).
  String? _phoneSearchPattern(String trimmed) {
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7) return null;
    final normalized = AuthService.normalizePhone(trimmed);
    if (normalized.isEmpty) return null;
    return '%$normalized%';
  }

  String _customerKey(TransactionRecord record) {
    if (record.customerPhone.isNotEmpty) {
      return 'phone:${AuthService.normalizePhone(record.customerPhone)}';
    }
    if (record.customerId != null) return 'profile:${record.customerId}';
    return 'txn:${record.id}';
  }

  String _paymentKey(PaymentRecord record) {
    if (record.customerPhone.isNotEmpty) {
      return 'phone:${AuthService.normalizePhone(record.customerPhone)}';
    }
    if (record.customerId != null) return 'profile:${record.customerId}';
    return 'pay:${record.id}';
  }

  String _formatDateOnly(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}

/// A lightweight search result for a customer.
///
/// Deliberately minimal: search only downloads name + phone + match count,
/// and a tap then loads the full customer via
/// [TransactionService.fetchCustomerByPhone].
class CustomerMatch {
  const CustomerMatch({
    required this.name,
    required this.phone,
    required this.matchedSales,
  });

  final String name;
  final String phone;
  final int matchedSales;
}

/// Aggregates search hits for one customer while grouping.
class _CustomerBucket {
  String name = '';
  String phone = '';
  int matchedSales = 0;
}
