import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/balance.dart';
import '../models/ledger.dart';
import '../models/local_payment.dart';
import '../models/local_transaction.dart';
import '../models/receipt.dart';
import '../services/auth_service.dart';
import '../services/transaction_service.dart';
import '../widgets/dube_skeleton.dart';
import 'receipt_screen.dart';

/// The customer's view: every credit sale and payment across all shops, kept
/// in sync in realtime so a new sale (or a payment) appears immediately.
/// The balance is the ledger: total credit sales minus total payments.
class MyCreditsScreen extends StatefulWidget {
  const MyCreditsScreen({
    super.key,
    required this.user,
    required this.translate,
    required this.transactionService,
    this.realtimeUpdates,
  });

  final AppUser user;
  final String Function(String) translate;
  final TransactionService transactionService;

  /// Optional stream that drives the same reload the realtime subscription
  /// would trigger. Production builds leave it null (the screen subscribes to
  /// Supabase realtime itself); widget tests inject it to simulate a new
  /// credit or payment arriving from the server.
  final Stream<void>? realtimeUpdates;

  @override
  State<MyCreditsScreen> createState() => _MyCreditsScreenState();
}

class _MyCreditsScreenState extends State<MyCreditsScreen> {
  List<MyTransaction> _transactions = [];
  List<MyPayment> _payments = [];
  bool _isLoading = true;
  RealtimeChannel? _channel;
  StreamSubscription<void>? _realtimeSub;

  String _localize(String key, String fallback,
      [Map<String, String> args = const {}]) {
    var value = widget.translate(key);
    if (value == key) value = fallback;
    args.forEach((k, v) {
      value = value.replaceAll('{$k}', v);
    });
    return value;
  }

  @override
  void initState() {
    super.initState();
    _load();
    _subscribe();
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    _realtimeSub?.cancel();
    super.dispose();
  }

  void _subscribe() {
    final updates = widget.realtimeUpdates;
    if (updates != null) {
      _realtimeSub = updates.listen((_) => _load(notify: true));
      return;
    }
    _channel = Supabase.instance.client
        .channel('my-ledger-${widget.user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'transactions',
          callback: (payload) {
            if (!mounted) return;
            final newStatus = payload.newRecord['payment_status'];
            final isPayment = newStatus == PaymentStatus.paid.apiValue;
            _load(notify: true, isPayment: isPayment);
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'payments',
          callback: (payload) {
            if (!mounted) return;
            _load(notify: true, isPayment: true);
          },
        )
        .subscribe();
  }

  Future<void> _load({bool notify = false, bool isPayment = false}) async {
    try {
      final transactions =
          await widget.transactionService.fetchMyTransactions();
      final payments = await widget.transactionService.fetchMyPayments();
      if (!mounted) return;
      final previouslyUnpaid =
          _transactions.where((t) => !t.isPaid).map((t) => t.id).toSet();
      final previousCount = _payments.length;
      setState(() {
        _transactions = transactions;
        _payments = payments;
        _isLoading = false;
      });
      if (notify) {
        final freshlyPaid = transactions
            .where((t) => t.isPaid && previouslyUnpaid.contains(t.id))
            .toList();
        final newPayment = payments.length > previousCount;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                isPayment && (freshlyPaid.isNotEmpty || newPayment)
                    ? _localize('paymentReceived', 'Payment received: {store}',
                        {'store': freshlyPaid.isNotEmpty
                            ? freshlyPaid.first.shopName
                            : payments.isNotEmpty
                                ? payments.first.shopName
                                : ''})
                    : _localize('newCreditAdded', 'New credit from {store}',
                        {
                          'store': transactions.isNotEmpty
                              ? transactions.first.shopName
                              : ''
                        }),
              ),
            ),
          );
      }
    } catch (_) {
      if (mounted && _isLoading) setState(() => _isLoading = false);
    }
  }

  /// The customer's financial summary, computed by the single centralized
  /// balance formula. Records are confirmed server rows (customers never
  /// record offline), so this is always the authoritative balance.
  CustomerBalance get _summary => calculateBalance(
        credits: [
          for (final t in _transactions)
            BalanceItem(id: t.id, amount: t.totalPrice),
        ],
        payments: [
          for (final p in _payments)
            BalanceItem(id: p.id, amount: p.amount),
        ],
      );

  bool get _hasEntries => _transactions.isNotEmpty || _payments.isNotEmpty;

  /// The ledger the customer owes: every credit sale and payment across all
  /// shops, merged into one timeline (newest first) with the running balance
  /// after every line.
  List<LedgerEntry<MyTransaction, MyPayment>> get _entries => buildLedger(
        credits: _transactions,
        payments: _payments,
        creditDate: (t) => t.createdAt,
        creditAmount: (t) => t.totalPrice,
        paymentDate: (p) => p.createdAt,
        paymentAmount: (p) => p.amount,
        newestFirst: true,
      );

  String _formatMoney(double amount) {
    return '\$${amount.toStringAsFixed(2)}';
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  String _formatQuantity(double quantity) {
    return quantity == quantity.roundToDouble()
        ? quantity.toInt().toString()
        : quantity.toString();
  }

  void _openReceiptForTransaction(MyTransaction transaction) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReceiptScreen(
          receipt: DigitalReceipt.fromMyTransaction(
            transaction,
            outstandingBalance: _summary.outstanding,
          ),
          translate: widget.translate,
        ),
      ),
    );
  }

  void _openReceiptForPayment(MyPayment payment) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReceiptScreen(
          receipt: DigitalReceipt.fromMyPayment(
            payment,
            outstandingBalance: _summary.outstanding,
            remainingBalance: _summary.outstanding,
          ),
          translate: widget.translate,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const TransactionListSkeleton();
    }

    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (!_hasEntries) ...[
            const SizedBox(height: 120),
            Icon(
              Icons.receipt_long_outlined,
              size: 56,
              color: Colors.indigo.shade400,
            ),
            const SizedBox(height: 14),
            Center(
              child: Text(
                _localize(
                  'noCreditOrPaymentHistory',
                  'No credit or payment history yet.',
                ),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ] else ...[
            _buildSummaryCard(),
            const SizedBox(height: 20),
            Text(
              _localize('ledger', 'Ledger'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            for (final entry in _entries)
              entry.isPayment
                  ? _buildPaymentCard(entry.payment!, balance: entry.balance)
                  : _buildTransactionCard(entry.credit!,
                      balance: entry.balance),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F4C81), Color(0xFF1E7EDD)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.payments_outlined, color: Colors.white),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _localize('yourBalance', 'Your balance'),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatMoney(_summary.outstanding),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _localize('creditTotal', 'Credit'),
                style: const TextStyle(color: Colors.white70),
              ),
              Text(
                '+${_formatMoney(_summary.totalCreditSales)}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _localize('paidTotal', 'Paid'),
                style: const TextStyle(color: Colors.white70),
              ),
              Text(
                '-${_formatMoney(_summary.totalPayments)}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openDetails(MyTransaction transaction) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _buildDetailsSheet(transaction),
    );
  }

  Widget _buildDetailsSheet(MyTransaction transaction) {
    final scheme = Theme.of(context).colorScheme;
    final overdue = !transaction.isPaid &&
        transaction.dueDate != null &&
        transaction.dueDate!.isBefore(DateTime.now());

    Widget row(String label, String value, {Color? valueColor}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
              child: Text(
                label,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.end,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: valueColor,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: Colors.indigo.shade100,
                  child: Text(
                    transaction.shopName.isNotEmpty
                        ? transaction.shopName[0].toUpperCase()
                        : '?',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.indigo.shade700,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        transaction.shopName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _formatDate(transaction.createdAt),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                _buildStatusChip(transaction.isPaid),
              ],
            ),
            const Divider(height: 28),
            if (transaction.customerName.isNotEmpty)
              row(_localize('customerName', 'Customer name'),
                  transaction.customerName),
            if (transaction.customerPhone.isNotEmpty)
              row(_localize('phoneNumber', 'Phone number'),
                  AuthService.formatPhoneForDisplay(transaction.customerPhone)),
            if (transaction.productName.isNotEmpty)
              row(_localize('productName', 'Product'),
                  transaction.productName),
            row(_localize('quantity', 'Quantity'),
                _formatQuantity(transaction.quantity)),
            row(_localize('unitPrice', 'Unit price'),
                _formatMoney(transaction.unitPrice)),
            row(
              _localize('totalPrice', 'Total'),
              _formatMoney(transaction.totalPrice),
              valueColor: transaction.isPaid
                  ? Colors.green.shade700
                  : Colors.indigo.shade900,
            ),
            if (transaction.notes != null && transaction.notes!.isNotEmpty)
              row(_localize('notes', 'Notes (optional)'),
                  transaction.notes!),
            if (transaction.dueDate != null)
              row(
                _localize('dueOn', 'Due {date}',
                    {'date': _formatDate(transaction.dueDate!)}),
                overdue ? _localize('overdue', 'Overdue') : '',
                valueColor: overdue ? Colors.red.shade700 : null,
              ),
            if (transaction.paidAt != null)
              row(
                _localize('paymentReceived', 'Payment received: {store}',
                    {'store': transaction.shopName}),
                _formatDate(transaction.paidAt!),
                valueColor: Colors.green.shade700,
              ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.of(context).pop();
                  _openReceiptForTransaction(transaction);
                },
                icon: const Icon(Icons.receipt_long_outlined),
                label: Text(_localize('viewReceipt', 'View receipt')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionCard(MyTransaction transaction,
      {required double balance}) {
    final scheme = Theme.of(context).colorScheme;
    final overdue = !transaction.isPaid &&
        transaction.dueDate != null &&
        transaction.dueDate!.isBefore(DateTime.now());

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openDetails(transaction),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: Colors.indigo.shade100,
                    child: Text(
                      transaction.shopName.isNotEmpty
                          ? transaction.shopName[0].toUpperCase()
                          : '?',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.indigo.shade700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                transaction.shopName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            _buildSyncChip(transaction.syncStatus),
                            const SizedBox(width: 6),
                            _buildStatusChip(transaction.isPaid),
                          ],
                        ),
                        if (transaction.productName.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            transaction.productName,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Text(
                          _localize('saleLine', '{qty} x {price}', {
                            'qty': _formatQuantity(transaction.quantity),
                            'price': _formatMoney(transaction.unitPrice),
                          }),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                        if (transaction.dueDate != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(
                                Icons.event_outlined,
                                size: 15,
                                color: Colors.grey.shade600,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _localize('dueOn', 'Due {date}',
                                    {'date': _formatDate(transaction.dueDate!)}),
                                style: TextStyle(
                                  color: overdue
                                      ? Colors.red.shade700
                                      : Colors.grey.shade700,
                                  fontWeight: overdue
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _formatMoney(transaction.totalPrice),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: transaction.isPaid
                          ? Colors.green.shade700
                          : Colors.indigo.shade900,
                      decoration: transaction.isPaid
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                ],
              ),
              _buildBalanceLine(balance),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaymentCard(MyPayment payment, {required double balance}) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.green.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.green.shade100,
                  child: const Icon(
                    Icons.payments_outlined,
                    color: Colors.green,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              payment.shopName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          _buildSyncChip(payment.syncStatus),
                          const SizedBox(width: 6),
                          _buildPaymentChip(),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _localize(
                          payment.paymentMethod == PaymentMethod.cash
                              ? 'cash'
                              : 'other',
                          payment.paymentMethod == PaymentMethod.cash
                              ? 'Cash payment'
                              : 'Other payment',
                        ),
                        style: TextStyle(color: Colors.grey.shade700),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule,
                            size: 15,
                            color: Colors.grey.shade600,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _formatDate(payment.createdAt),
                            style: TextStyle(color: Colors.grey.shade700),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '-${_formatMoney(payment.amount)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.green.shade700,
                  ),
                ),
              ],
            ),
            _buildBalanceLine(balance),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _openReceiptForPayment(payment),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: Text(_localize('viewReceipt', 'View receipt')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The running balance after this ledger line, shown as a subtle footer so
  /// the customer always sees where they stand at every point in the ledger.
  Widget _buildBalanceLine(double balance) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            _localize('balance', 'Balance'),
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
          Text(
            _formatMoney(balance),
            style: const TextStyle(
              color: Colors.indigo,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSyncChip(SyncStatus status) {
    final synced = status == SyncStatus.synced;
    final color = synced ? Colors.blueGrey.shade600 : Colors.orange.shade800;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            synced
                ? Icons.cloud_done_outlined
                : Icons.cloud_upload_outlined,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            synced
                ? _localize('syncStatusSynced', 'Synced')
                : _localize('syncStatusPending', 'Waiting for internet'),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.green.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _localize('payment', 'Payment'),
        style: TextStyle(
          color: Colors.green.shade700,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }

  Widget _buildStatusChip(bool isPaid) {
    final color = isPaid ? Colors.green.shade700 : Colors.orange.shade800;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isPaid ? Icons.check_circle : Icons.hourglass_top,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            isPaid
                ? _localize('paid', 'Paid')
                : _localize('unpaid', 'Unpaid'),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
