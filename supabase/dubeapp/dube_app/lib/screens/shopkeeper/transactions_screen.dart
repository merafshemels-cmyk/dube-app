import 'package:flutter/material.dart';

import '../../l10n/dube_locale.dart';
import '../../models/local_payment.dart';
import '../../models/local_transaction.dart';
import '../../scope/dube_scope.dart';
import '../../services/transaction_service.dart';
import '../../theme/dube_formats.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_skeleton.dart';
import '../../widgets/dube_widgets.dart';

enum _ListKind { all, credit, payments }

/// Combined credit-sale and payment ledger for a shop.
class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key, required this.shop});

  final ShopAccount shop;

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  final _search = TextEditingController();
  _ListKind _kind = _ListKind.all;
  String _query = '';
  List<ShopCustomer> _customers = [];
  List<PaymentRecord> _payments = [];
  List<LocalPayment> _localPayments = [];
  bool _loading = true;
  bool _failed = false;

  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final scope = DubeScope.of(context);
    try {
      final results = await Future.wait([
        scope.transactionService.fetchCustomers(widget.shop.id),
        scope.transactionService.fetchPayments(widget.shop.id),
        scope.offlineStore.getUnsyncedPaymentsForShop(widget.shop.id),
      ]);
      if (!mounted) return;
      setState(() {
        _customers = results[0] as List<ShopCustomer>;
        _payments = results[1] as List<PaymentRecord>;
        _localPayments = results[2] as List<LocalPayment>;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  List<TransactionRecord> get _transactions =>
      _customers.expand((c) => c.transactions).toList();

  int get _creditCount => _transactions.length;
  int get _paymentCount => _payments.length + _localPayments.length;

  bool get _filtering => _query.trim().isNotEmpty;
  String get _q => _query.trim().toLowerCase();

  List<TransactionRecord> get _visibleTransactions {
    var list = _transactions;
    if (_filtering) {
      list = list
          .where((t) =>
              t.productName.toLowerCase().contains(_q) ||
              t.customerName.toLowerCase().contains(_q))
          .toList();
    }
    list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  List<Object> get _visiblePayments {
    final all = <Object>[
      ..._payments,
      ..._localPayments,
    ];
    if (_filtering) {
      all.removeWhere((p) {
        final name = p is PaymentRecord
            ? p.customerName
            : (p as LocalPayment).customerName;
        return !name.toLowerCase().contains(_q);
      });
    }
    all.sort((a, b) {
      final ta = a is PaymentRecord ? a.createdAt : (a as LocalPayment).createdAt;
      final tb = b is PaymentRecord ? b.createdAt : (b as LocalPayment).createdAt;
      return tb.compareTo(ta);
    });
    return all;
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    final creditTab = _visibleTransactions;
    final paymentTab = _visiblePayments;
    return Scaffold(
      backgroundColor: DubeColors.canvas,
      appBar: AppBar(title: Text(s.tr('transactionsTitle'))),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  DubeSpace.s16, DubeSpace.s4, DubeSpace.s16, DubeSpace.s12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DubeSearchField(
                    controller: _search,
                    hint: s.tr('searchTransactions'),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  const SizedBox(height: DubeSpace.s12),
                  _Segmented(
                    kind: _kind,
                    creditCount: _creditCount,
                    paymentCount: _paymentCount,
                    onChanged: (k) => setState(() => _kind = k),
                  ),
                ],
              ),
            ),
            Expanded(child: _buildList(creditTab, paymentTab)),
          ],
        ),
      ),
    );
  }

  Widget _buildList(List<TransactionRecord> credits, List<Object> payments) {
    final s = DubeLocaleScope.stringsOf(context);
    if (_loading) return const TransactionListSkeleton();
    if (_failed) {
      return DubeErrorState(
        message: s.tr('couldntLoadTransactions'),
        onRetry: _reload,
      );
    }
    switch (_kind) {
      case _ListKind.credit:
        if (credits.isEmpty) {
          return _empty(
            _filtering
                ? Icons.search_off_rounded
                : Icons.shopping_bag_outlined,
            _filtering ? s.tr('noMatchingSales') : s.tr('noCreditSalesYet'),
            _filtering
                ? s.tr('tryDifferentSearch')
                : s.tr('giveCreditToStart'),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.only(
              bottom: DubeSpace.s24, left: DubeSpace.s16, right: DubeSpace.s16),
          itemCount: credits.length,
          itemBuilder: (context, index) =>
              _CreditRow(txn: credits[index], onDelete: () => _confirmDelete(credits[index])),
        );
      case _ListKind.payments:
        if (payments.isEmpty) {
          return _empty(
            _filtering
                ? Icons.search_off_rounded
                : Icons.payments_outlined,
            _filtering ? s.tr('noMatchingPayments') : s.tr('noPaymentsYet'),
            _filtering
                ? s.tr('tryDifferentSearch')
                : s.tr('paymentsAppearHere'),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.only(
              bottom: DubeSpace.s24, left: DubeSpace.s16, right: DubeSpace.s16),
          itemCount: payments.length,
          itemBuilder: (context, index) =>
              _PaymentRow(entry: payments[index]),
        );
      case _ListKind.all:
        if (credits.isEmpty && payments.isEmpty) {
          return _empty(
            Icons.receipt_long_outlined,
            s.tr('nothingHereYet'),
            s.tr('creditAndPaymentsAppear'),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.only(
              bottom: DubeSpace.s24, left: DubeSpace.s16, right: DubeSpace.s16),
          itemCount: credits.length + payments.length,
          itemBuilder: (context, index) {
            if (index < credits.length) {
              return _CreditRow(
                txn: credits[index],
                onDelete: () => _confirmDelete(credits[index]),
              );
            }
            return _PaymentRow(entry: payments[index - credits.length]);
          },
        );
    }
  }

  Future<void> _confirmDelete(TransactionRecord txn) async {
    final s = DubeLocaleScope.stringsOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.tr('deleteThisSale')),
        content: Text(
          s
              .tr('deleteSaleBody')
              .replaceAll('{product}', txn.productName)
              .replaceAll('{customer}', txn.customerName)
              .replaceAll('{amount}', DubeFormat.money(txn.totalPrice)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.tr('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: DubeColors.red),
            child: Text(s.tr('delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await DubeScope.of(context).transactionService.deleteTransaction(txn.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(s.tr('saleDeleted'))),
        );
      await _reload();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(s.tr('couldntDeleteSale'))),
        );
    }
  }

  Widget _empty(IconData icon, String title, String message) {
    final query = _q;
    final s = DubeLocaleScope.stringsOf(context);
    return DubeEmptyState(
      icon: icon,
      title: title,
      message: _filtering
          ? (query.isEmpty
              ? message
              : s.tr('noResultsFor').replaceAll('{query}', query))
          : message,
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({
    required this.kind,
    required this.creditCount,
    required this.paymentCount,
    required this.onChanged,
  });

  final _ListKind kind;
  final int creditCount;
  final int paymentCount;
  final ValueChanged<_ListKind> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: DubeColors.fill,
        borderRadius: BorderRadius.circular(DubeTheme.radiusFull),
      ),
      child: Row(
        children: [
          _pill(_ListKind.all, s.tr('allTab'), creditCount + paymentCount, flex: 2),
          _pill(_ListKind.credit, s.tr('credit'), creditCount, flex: 2),
          _pill(_ListKind.payments, s.tr('payments'), paymentCount, flex: 2),
        ],
      ),
    );
  }

  Widget _pill(_ListKind k, String label, int count, {required int flex}) {
    final selected = kind == k;
    return Expanded(
      flex: flex,
      child: Material(
        color: selected ? DubeColors.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(DubeTheme.radiusFull),
        child: InkWell(
          onTap: () => onChanged(k),
          borderRadius: BorderRadius.circular(DubeTheme.radiusFull),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: DubeSpace.s10),
            child: Text(
              '$label · $count',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? DubeColors.blue : DubeColors.inkSoft,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CreditRow extends StatelessWidget {
  const _CreditRow({required this.txn, this.onDelete});

  final TransactionRecord txn;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return DubeCard(
      margin: const EdgeInsets.only(bottom: DubeSpace.s10),
      padding: const EdgeInsets.symmetric(
          horizontal: DubeSpace.s14, vertical: DubeSpace.s12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: DubeColors.blueTint,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.shopping_bag_outlined,
                size: 20, color: DubeColors.blue),
          ),
          const SizedBox(width: DubeSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        txn.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: DubeColors.navy,
                        ),
                      ),
                    ),
                    const SizedBox(width: DubeSpace.s8),
                    if (txn.isLocalOnly) const DubeSyncTag(),
                  ],
                ),
                const SizedBox(height: DubeSpace.s4),
                Text(
                  '${txn.customerName} · ${s.relativeDate(txn.createdAt)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (onDelete != null)
            IconButton(
              onPressed: onDelete,
              tooltip: s.tr('deleteThisSaleTooltip'),
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.delete_outline,
                  size: 20, color: DubeColors.red.withValues(alpha: 0.85)),
            ),
          const SizedBox(width: DubeSpace.s4),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                DubeFormat.money(txn.totalPrice),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: DubeColors.navy,
                ),
              ),
              const SizedBox(height: DubeSpace.s4),
              DubeStatusChip(
                label: txn.isPaid ? s.tr('paid') : s.tr('unpaid'),
                status: txn.isPaid ? DubeStatus.success : DubeStatus.warning,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.entry});

  final Object entry;

  String get _name => entry is PaymentRecord
      ? (entry as PaymentRecord).customerName
      : (entry as LocalPayment).customerName;

  double get _amount => entry is PaymentRecord
      ? (entry as PaymentRecord).amount
      : (entry as LocalPayment).amount;

  DateTime get _when => entry is PaymentRecord
      ? (entry as PaymentRecord).createdAt
      : (entry as LocalPayment).createdAt;

  bool get _isLocal => entry is PaymentRecord
      ? (entry as PaymentRecord).isLocalOnly
      : (entry as LocalPayment).syncStatus != SyncStatus.synced;

  PaymentMethod get _method => entry is PaymentRecord
      ? (entry as PaymentRecord).paymentMethod
      : (entry as LocalPayment).paymentMethod;

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return DubeCard(
      margin: const EdgeInsets.only(bottom: DubeSpace.s10),
      padding: const EdgeInsets.symmetric(
          horizontal: DubeSpace.s14, vertical: DubeSpace.s12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: DubeColors.greenTint,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.payments_outlined,
                size: 20, color: DubeColors.green),
          ),
          const SizedBox(width: DubeSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: DubeColors.navy,
                        ),
                      ),
                    ),
                    const SizedBox(width: DubeSpace.s8),
                    if (_isLocal) const DubeSyncTag(),
                  ],
                ),
                const SizedBox(height: DubeSpace.s4),
                Text(
                  '${s.relativeDate(_when)} · '
                  '${_method == PaymentMethod.cash ? s.tr('cash') : s.tr('other')}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: DubeSpace.s8),
          Text(
            DubeFormat.money(_amount),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: DubeColors.greenDeep,
            ),
          ),
        ],
      ),
    );
  }
}