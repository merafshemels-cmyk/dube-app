/// Persistence states for a credit sale waiting to reach Supabase.
///
/// Values are stored in SQLite via [SyncStatus.dbValue].
enum SyncStatus {
  /// Saved on the device, waiting for a connection.
  pendingSync('pending_sync'),

  /// Upload in progress right now.
  syncing('syncing'),

  /// Confirmed inserted by Supabase.
  synced('synced'),

  /// The upload failed; will be retried with exponential backoff.
  syncFailed('sync_failed');

  const SyncStatus(this.dbValue);

  final String dbValue;

  static SyncStatus fromDbValue(String? value) {
    for (final status in SyncStatus.values) {
      if (status.dbValue == value) return status;
    }
    return SyncStatus.pendingSync;
  }
}

/// A credit sale persisted on the device before it reaches Supabase.
///
/// [localTransactionId] is a permanent UUID generated once when the sale is
/// recorded. It doubles as the idempotency key sent to the `upsert_transaction`
/// RPC, so a retry after a lost response can never create a duplicate.
class LocalTransaction {
  const LocalTransaction({
    required this.localTransactionId,
    required this.shopId,
    required this.customerName,
    required this.customerPhone,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
    required this.createdAt,
    required this.syncStatus,
    required this.retryCount,
    this.customerId,
    this.dueDate,
    this.notes,
    this.lastSyncError,
    this.serverId,
  });

  final String localTransactionId;
  final String shopId;

  /// The linked Supabase profile id, when the phone matches a registered
  /// customer. Null until the server links it (or the customer registers).
  final String? customerId;
  final String customerName;
  final String customerPhone;
  final String productName;
  final double quantity;
  final double unitPrice;
  final double totalPrice;
  final DateTime createdAt;
  final DateTime? dueDate;
  final String? notes;
  final SyncStatus syncStatus;
  final int retryCount;
  final String? lastSyncError;

  /// The Supabase `transactions.id` once the server confirms the insert.
  final String? serverId;

  bool get isSynced => syncStatus == SyncStatus.synced;

  LocalTransaction copyWith({
    SyncStatus? syncStatus,
    int? retryCount,
    String? lastSyncError,
    String? serverId,
  }) {
    return LocalTransaction(
      localTransactionId: localTransactionId,
      shopId: shopId,
      customerId: customerId,
      customerName: customerName,
      customerPhone: customerPhone,
      productName: productName,
      quantity: quantity,
      unitPrice: unitPrice,
      totalPrice: totalPrice,
      createdAt: createdAt,
      dueDate: dueDate,
      notes: notes,
      syncStatus: syncStatus ?? this.syncStatus,
      retryCount: retryCount ?? this.retryCount,
      lastSyncError: lastSyncError ?? this.lastSyncError,
      serverId: serverId ?? this.serverId,
    );
  }

  static String formatDateOnly(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  Map<String, Object?> toDbMap() {
    return {
      'local_transaction_id': localTransactionId,
      'shop_id': shopId,
      'customer_id': customerId,
      'customer_name': customerName,
      'customer_phone': customerPhone,
      'product_name': productName,
      'quantity': quantity,
      'unit_price': unitPrice,
      'total_price': totalPrice,
      'created_at': createdAt.toUtc().toIso8601String(),
      'due_date': dueDate == null ? null : formatDateOnly(dueDate!),
      'notes': notes,
      'sync_status': syncStatus.dbValue,
      'retry_count': retryCount,
      'last_sync_error': lastSyncError,
      'server_id': serverId,
    };
  }

  factory LocalTransaction.fromDbMap(Map<String, Object?> map) {
    return LocalTransaction(
      localTransactionId: map['local_transaction_id'] as String,
      shopId: map['shop_id'] as String,
      customerId: map['customer_id'] as String?,
      customerName: (map['customer_name'] as String? ?? '').trim(),
      customerPhone: (map['customer_phone'] as String? ?? '').trim(),
      productName: (map['product_name'] as String? ?? '').trim(),
      quantity: (map['quantity'] as num).toDouble(),
      unitPrice: (map['unit_price'] as num).toDouble(),
      totalPrice: (map['total_price'] as num).toDouble(),
      createdAt: DateTime.parse(map['created_at'] as String),
      dueDate: map['due_date'] == null
          ? null
          : DateTime.parse(map['due_date'] as String),
      notes: map['notes'] as String?,
      syncStatus: SyncStatus.fromDbValue(map['sync_status'] as String?),
      retryCount: (map['retry_count'] as num?)?.toInt() ?? 0,
      lastSyncError: map['last_sync_error'] as String?,
      serverId: map['server_id'] as String?,
    );
  }
}
