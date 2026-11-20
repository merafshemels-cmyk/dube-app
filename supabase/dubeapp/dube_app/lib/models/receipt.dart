import 'local_payment.dart';
import 'local_transaction.dart';

/// What kind of event a [DigitalReceipt] documents.
enum ReceiptKind { credit, payment }

/// One product line on a [DigitalReceipt].
///
/// A Dube credit sale always has exactly one line (product, quantity, unit
/// price), but the receipt keeps the line list so more lines can be added
/// without changing the layout.
class ReceiptLine {
  const ReceiptLine({
    required this.product,
    required this.quantity,
    required this.unitPrice,
    required this.total,
  });

  final String product;
  final double quantity;
  final double unitPrice;
  final double total;
}

/// A digital receipt for a single credit sale or payment.
///
/// This is a pure view model: it is built from an existing `TransactionRecord`
/// / `PaymentRecord` (or the customer-facing `MyTransaction` / `MyPayment`)
/// plus the customer's balance, and never touches the network. The same
/// [DigitalReceipt] is rendered for a record that is still waiting to reach
/// Supabase — the [syncStatus] drives the "Pending synchronization" banner.
class DigitalReceipt {
  const DigitalReceipt({
    required this.kind,
    required this.shopName,
    required this.customerName,
    required this.customerPhone,
    required this.dateTime,
    required this.lines,
    required this.total,
    required this.outstandingBalance,
    this.paymentAmount,
    this.paymentMethod,
    this.reference,
    this.remainingBalance,
    this.syncStatus = SyncStatus.synced,
  });

  final ReceiptKind kind;

  final String shopName;

  /// The customer the receipt was issued to. Empty means "no customer recorded"
  /// and the UI omits the row.
  final String customerName;

  /// Shown on the receipt when the phone was recorded ("when appropriate").
  final String customerPhone;

  final DateTime dateTime;

  /// One or more product lines (see [ReceiptLine]).
  final List<ReceiptLine> lines;

  /// Grand total of [lines].
  final double total;

  /// The customer's outstanding balance at the moment the receipt was opened.
  final double outstandingBalance;

  /// Payment-only fields ([kind] == [ReceiptKind.payment]).
  final double? paymentAmount;
  final PaymentMethod? paymentMethod;

  /// A stable reference for the record (its id).
  final String? reference;

  /// The customer's balance after this payment.
  final double? remainingBalance;

  /// Queue state of the underlying record. Offline receipts keep
  /// [SyncStatus.pendingSync] until the sync service confirms them.
  final SyncStatus syncStatus;

  bool get isCredit => kind == ReceiptKind.credit;
  bool get isPayment => kind == ReceiptKind.payment;

  bool get isSynced => syncStatus == SyncStatus.synced;
  bool get isPending => !isSynced;

  bool get showCustomerPhone => customerPhone.trim().isNotEmpty;

  /// Builds a credit-sale receipt from a transaction's data.
  factory DigitalReceipt.fromTransaction({
    required String shopName,
    required String customerName,
    required String customerPhone,
    required DateTime dateTime,
    required String productName,
    required double quantity,
    required double unitPrice,
    required double total,
    required double outstandingBalance,
    String? reference,
    SyncStatus syncStatus = SyncStatus.synced,
  }) {
    return DigitalReceipt(
      kind: ReceiptKind.credit,
      shopName: shopName,
      customerName: customerName.trim(),
      customerPhone: customerPhone.trim(),
      dateTime: dateTime,
      lines: [
        ReceiptLine(
          product: productName,
          quantity: quantity,
          unitPrice: unitPrice,
          total: total,
        ),
      ],
      total: total,
      outstandingBalance: outstandingBalance,
      reference: reference,
      syncStatus: syncStatus,
    );
  }

  /// Builds a payment receipt from a payment's data.
  factory DigitalReceipt.fromPayment({
    required String shopName,
    required String customerName,
    required String customerPhone,
    required DateTime dateTime,
    required double paymentAmount,
    required PaymentMethod paymentMethod,
    required double outstandingBalance,
    required double remainingBalance,
    String? reference,
    SyncStatus syncStatus = SyncStatus.synced,
  }) {
    return DigitalReceipt(
      kind: ReceiptKind.payment,
      shopName: shopName,
      customerName: customerName.trim(),
      customerPhone: customerPhone.trim(),
      dateTime: dateTime,
      lines: const [],
      total: paymentAmount,
      outstandingBalance: outstandingBalance,
      paymentAmount: paymentAmount,
      paymentMethod: paymentMethod,
      reference: reference,
      remainingBalance: remainingBalance,
      syncStatus: syncStatus,
    );
  }

  /// Convenience builder from the customer-facing transaction model.
  factory DigitalReceipt.fromMyTransaction(
    dynamic transaction, {
    required double outstandingBalance,
  }) {
    return DigitalReceipt.fromTransaction(
      shopName: transaction.shopName,
      customerName: transaction.customerName,
      customerPhone: transaction.customerPhone,
      dateTime: transaction.createdAt,
      productName: transaction.productName,
      quantity: transaction.quantity,
      unitPrice: transaction.unitPrice,
      total: transaction.totalPrice,
      outstandingBalance: outstandingBalance,
      reference: transaction.id,
      syncStatus: transaction.syncStatus,
    );
  }

  /// Convenience builder from the customer-facing payment model.
  factory DigitalReceipt.fromMyPayment(
    dynamic payment, {
    required double outstandingBalance,
    required double remainingBalance,
  }) {
    return DigitalReceipt.fromPayment(
      shopName: payment.shopName,
      customerName: payment.customerName,
      customerPhone: payment.customerPhone,
      dateTime: payment.createdAt,
      paymentAmount: payment.amount,
      paymentMethod: payment.paymentMethod,
      outstandingBalance: outstandingBalance,
      remainingBalance: remainingBalance,
      reference: payment.id,
      syncStatus: payment.syncStatus,
    );
  }

  /// Convenience builder from the owner-facing transaction model.
  factory DigitalReceipt.fromTransactionRecord(
    dynamic transaction, {
    required double outstandingBalance,
  }) {
    return DigitalReceipt.fromTransaction(
      shopName: '',
      customerName: transaction.customerName,
      customerPhone: transaction.customerPhone,
      dateTime: transaction.createdAt,
      productName: transaction.productName,
      quantity: transaction.quantity,
      unitPrice: transaction.unitPrice,
      total: transaction.totalPrice,
      outstandingBalance: outstandingBalance,
      reference: transaction.id,
      syncStatus: transaction.syncStatus,
    );
  }

  /// Convenience builder from the owner-facing payment model.
  factory DigitalReceipt.fromPaymentRecord(
    dynamic payment, {
    required double outstandingBalance,
    required double remainingBalance,
  }) {
    return DigitalReceipt.fromPayment(
      shopName: '',
      customerName: payment.customerName,
      customerPhone: payment.customerPhone,
      dateTime: payment.createdAt,
      paymentAmount: payment.amount,
      paymentMethod: payment.paymentMethod,
      outstandingBalance: outstandingBalance,
      remainingBalance: remainingBalance,
      reference: payment.id,
      syncStatus: payment.syncStatus,
    );
  }

  /// A plain-text rendering used for sharing and exporting the receipt.
  String toText({
    required String appName,
    required String creditLabel,
    required String paymentLabel,
    required String phoneLabel,
    required String dateText,
    required String qtyLabel,
    required String unitPriceLabel,
    required String totalLabel,
    required String outstandingLabel,
    required String paymentMethodLabel,
    required String referenceLabel,
    required String remainingLabel,
    required String cashLabel,
    required String otherLabel,
    required String Function(double) money,
  }) {
    final buffer = StringBuffer()
      ..writeln(appName)
      ..writeln(shopName)
      ..writeln('${isCredit ? creditLabel : paymentLabel} · $dateText');
    if (customerName.isNotEmpty) buffer.writeln(customerName);
    if (showCustomerPhone) {
      buffer.writeln('$phoneLabel $customerPhone');
    }
    if (lines.isNotEmpty) {
      buffer.writeln('---');
      for (final line in lines) {
        buffer.writeln('${line.product}  '
            '$qtyLabel ${line.quantity} × '
            '$unitPriceLabel ${money(line.unitPrice)}  '
            '$totalLabel ${money(line.total)}');
      }
      buffer.writeln('---');
      buffer.writeln('$totalLabel ${money(total)}');
    }
    if (isPayment) {
      buffer.writeln('$paymentMethodLabel '
          '${paymentMethod == PaymentMethod.cash ? cashLabel : otherLabel}');
      if (paymentAmount != null) {
        buffer.writeln('$totalLabel ${money(paymentAmount!)}');
      }
      if (remainingBalance != null) {
        buffer.writeln('$remainingLabel ${money(remainingBalance!)}');
      }
    }
    buffer.writeln('$outstandingLabel ${money(outstandingBalance)}');
    if (reference != null && reference!.isNotEmpty) {
      buffer.writeln('$referenceLabel $reference');
    }
    return buffer.toString();
  }
}
