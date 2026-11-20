import 'local_transaction.dart' show SyncStatus;

/// How a customer settled (part of) their balance.
enum PaymentMethod {
  cash('cash'),
  other('other');

  const PaymentMethod(this.dbValue);

  final String dbValue;

  static PaymentMethod fromDbValue(String? value) {
    for (final method in PaymentMethod.values) {
      if (method.dbValue == value) return method;
    }
    return PaymentMethod.cash;
  }
}

/// A payment persisted on the device before it reaches Supabase.
///
/// [localPaymentId] is a permanent UUID generated once when the payment is
/// recorded. It doubles as the idempotency key sent to the `upsert_payment`
/// RPC, so a retry after a lost response can never double-record a payment.
///
/// A payment is a separate ledger entry: it never modifies or deletes the
/// original credit-sale transaction it settles.
class LocalPayment {
  const LocalPayment({
    required this.localPaymentId,
    required this.shopId,
    required this.customerName,
    required this.customerPhone,
    required this.amount,
    required this.paymentMethod,
    required this.createdAt,
    required this.syncStatus,
    required this.retryCount,
    this.customerId,
    this.notes,
    this.lastSyncError,
    this.serverId,
  });

  final String localPaymentId;
  final String shopId;

  /// The linked Supabase profile id, when the phone matches a registered
  /// customer. Null until the server links it (or the customer registers).
  final String? customerId;
  final String customerName;
  final String customerPhone;
  final double amount;
  final PaymentMethod paymentMethod;
  final DateTime createdAt;
  final String? notes;
  final SyncStatus syncStatus;
  final int retryCount;
  final String? lastSyncError;

  /// The Supabase `payments.id` once the server confirms the insert.
  final String? serverId;

  bool get isSynced => syncStatus == SyncStatus.synced;

  LocalPayment copyWith({
    SyncStatus? syncStatus,
    int? retryCount,
    String? lastSyncError,
    String? serverId,
  }) {
    return LocalPayment(
      localPaymentId: localPaymentId,
      shopId: shopId,
      customerId: customerId,
      customerName: customerName,
      customerPhone: customerPhone,
      amount: amount,
      paymentMethod: paymentMethod,
      createdAt: createdAt,
      notes: notes,
      syncStatus: syncStatus ?? this.syncStatus,
      retryCount: retryCount ?? this.retryCount,
      lastSyncError: lastSyncError ?? this.lastSyncError,
      serverId: serverId ?? this.serverId,
    );
  }

  Map<String, Object?> toDbMap() {
    return {
      'local_payment_id': localPaymentId,
      'shop_id': shopId,
      'customer_id': customerId,
      'customer_name': customerName,
      'customer_phone': customerPhone,
      'amount': amount,
      'payment_method': paymentMethod.dbValue,
      'created_at': createdAt.toUtc().toIso8601String(),
      'notes': notes,
      'sync_status': syncStatus.dbValue,
      'retry_count': retryCount,
      'last_sync_error': lastSyncError,
      'server_id': serverId,
    };
  }

  factory LocalPayment.fromDbMap(Map<String, Object?> map) {
    return LocalPayment(
      localPaymentId: map['local_payment_id'] as String,
      shopId: map['shop_id'] as String,
      customerId: map['customer_id'] as String?,
      customerName: (map['customer_name'] as String? ?? '').trim(),
      customerPhone: (map['customer_phone'] as String? ?? '').trim(),
      amount: (map['amount'] as num).toDouble(),
      paymentMethod:
          PaymentMethod.fromDbValue(map['payment_method'] as String?),
      createdAt: DateTime.parse(map['created_at'] as String),
      notes: map['notes'] as String?,
      syncStatus: SyncStatus.fromDbValue(map['sync_status'] as String?),
      retryCount: (map['retry_count'] as num?)?.toInt() ?? 0,
      lastSyncError: map['last_sync_error'] as String?,
      serverId: map['server_id'] as String?,
    );
  }
}
