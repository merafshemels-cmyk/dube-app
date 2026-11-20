import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Kinds of internal events the app can emit.
enum AppNotificationType {
  /// A shop owner recorded a new sale for a customer who has an account.
  transactionCreated,

  /// A shop owner marked a transaction as paid.
  paymentReceived,
}

/// A single internal notification event.
class AppNotificationEvent {
  const AppNotificationEvent({required this.type, required this.data});

  final AppNotificationType type;
  final Map<String, dynamic> data;
}

/// A persisted notification shown in the customer's in-app history.
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.shopName,
    required this.amount,
    required this.read,
    required this.createdAt,
    this.productName,
    this.transactionId,
  });

  final String id;
  final AppNotificationType type;
  final String shopName;
  final double amount;
  final String? productName;
  final String? transactionId;
  final bool read;
  final DateTime createdAt;

  factory AppNotification.fromRow(Map<String, dynamic> row) {
    return AppNotification(
      id: row['id'] as String,
      type: row['type'] == 'payment_received'
          ? AppNotificationType.paymentReceived
          : AppNotificationType.transactionCreated,
      shopName: row['shop_name'] as String? ?? '',
      amount: (row['amount'] as num? ?? 0).toDouble(),
      productName: row['product_name'] as String?,
      transactionId: row['transaction_id'] as String?,
      read: row['read'] as bool? ?? false,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    );
  }

  AppNotification copyWith({bool? read}) {
    return AppNotification(
      id: id,
      type: type,
      shopName: shopName,
      amount: amount,
      productName: productName,
      transactionId: transactionId,
      read: read ?? this.read,
      createdAt: createdAt,
    );
  }
}

/// Reusable notification service.
///
/// * Fans live events out over an in-memory [events] stream so screens can
///   react instantly to a new sale or payment.
/// * Persists/reads notification history from the `notifications` table (RLS
///   scopes rows to the signed-in customer).
class NotificationService {
  NotificationService(SupabaseClient client) : _client = client;

  final SupabaseClient _client;
  final StreamController<AppNotificationEvent> _controller =
      StreamController<AppNotificationEvent>.broadcast();

  Stream<AppNotificationEvent> get events => _controller.stream;

  /// The signed-in customer's notification history, newest first.
  Future<List<AppNotification>> fetchHistory({int limit = 100}) async {
    final rows = await _client
        .from('notifications')
        .select()
        .order('created_at', ascending: false)
        .limit(limit);
    return (rows as List)
        .map((row) => AppNotification.fromRow(row as Map<String, dynamic>))
        .toList();
  }

  /// Marks every unread notification of the signed-in user as read.
  Future<void> markAllRead() async {
    await _client.from('notifications').update({'read': true}).eq('read', false);
  }

  /// Marks a single notification as read.
  Future<void> markRead(String id) async {
    await _client.from('notifications').update({'read': true}).eq('id', id);
  }

  /// Fired right after a sale is recorded for a customer who already has an
  /// account ([customerId] is non-null).
  void notifyTransactionCreated({
    required String customerId,
    required String customerPhone,
    required String shopName,
    required String productName,
    required double totalPrice,
  }) {
    _controller.add(
      AppNotificationEvent(
        type: AppNotificationType.transactionCreated,
        data: {
          'customer_id': customerId,
          'customer_phone': customerPhone,
          'shop_name': shopName,
          'product_name': productName,
          'total_price': totalPrice,
        },
      ),
    );
  }

  /// Fired when a shop owner marks a transaction as paid.
  void notifyPaymentReceived({
    required String customerId,
    required String shopName,
    required double amount,
  }) {
    _controller.add(
      AppNotificationEvent(
        type: AppNotificationType.paymentReceived,
        data: {
          'customer_id': customerId,
          'shop_name': shopName,
          'amount': amount,
        },
      ),
    );
  }

  void dispose() {
    _controller.close();
  }
}
