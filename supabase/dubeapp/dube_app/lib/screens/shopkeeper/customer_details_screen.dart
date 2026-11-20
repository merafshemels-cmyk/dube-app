import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/dube_locale.dart';
import '../../models/customer_statement.dart';
import '../../models/ledger.dart';
import '../../scope/dube_scope.dart';
import '../../services/auth_service.dart';
import '../../services/transaction_service.dart';
import '../../theme/dube_formats.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_widgets.dart';
import 'give_credit_screen.dart';
import 'record_payment_screen.dart';

/// Full customer record for the shop owner: balance, stats and ledger, with
/// quick actions to give more credit, record a payment, or edit a sale.
class CustomerDetailsScreen extends StatefulWidget {
  const CustomerDetailsScreen({
    super.key,
    required this.customer,
    required this.shop,
  });

  final ShopCustomer customer;
  final ShopAccount shop;

  @override
  State<CustomerDetailsScreen> createState() => _CustomerDetailsScreenState();
}

class _CustomerDetailsScreenState extends State<CustomerDetailsScreen> {
  late ShopCustomer _customer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _customer = widget.customer;
  }

  Future<bool> _reload() async {
    if (_customer.phone.isEmpty) return true;
    try {
      final fresh = await DubeScope.of(context)
          .transactionService
          .fetchCustomer(widget.shop.id, _customer.phone);
      if (fresh == null) return false;
      if (mounted) setState(() => _customer = fresh);
    } catch (_) {}
    return true;
  }

  Future<void> _openGiveCredit() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GiveCreditScreen(
          shop: widget.shop,
          preselectName: _customer.name,
          preselectPhone: _customer.phone,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openRecordPayment() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecordPaymentScreen(
          shop: widget.shop,
          preselectName: _customer.name,
          preselectPhone: _customer.phone,
          customerId: _customer.hasAccount
              ? _customer.transactions
                  .where((t) => t.customerId != null)
                  .map((t) => t.customerId)
                  .firstOrNull
              : null,
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openSendStatement() async {
    final kind = await showModalBottomSheet<StatementKind>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => const _SendStatementSheet(),
    );
    if (kind == null || !mounted) return;
    await _sendStatement(kind);
  }

  Future<void> _sendStatement(StatementKind kind) async {
    final s = DubeLocaleScope.stringsOf(context);
    final recipient = CustomerStatementBuilder.recipientFor(_customer.phone);
    if (recipient == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(s.tr('noValidPhone')),
        ));
      return;
    }

    final statement = const CustomerStatementBuilder().build(
      kind: kind,
      shopName: widget.shop.name,
      customer: _customer,
      generatedAt: DateTime.now(),
    );
    final uri = CustomerStatementBuilder.smsUri(recipient, statement.text);

    final send = await showDialog<bool>(
      context: context,
      builder: (context) => _StatementReviewDialog(
        statement: statement,
        onSend: () => Navigator.of(context).pop(true),
      ),
    );
    if (send != true || !mounted) return;

    if (!await canLaunchUrl(uri)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(s.tr('couldntOpenMessaging')),
        ));
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<void> _confirmDelete() async {
    final s = DubeLocaleScope.stringsOf(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.tr('deleteCustomerTitle')),
        content: Text(s.tr('deleteCustomerBody')),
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

    setState(() => _busy = true);
    try {
      await DubeScope.of(context)
          .transactionService
          .deleteCustomer(_customer);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.tr('couldntDeleteCustomer'))),
      );
    }
  }

  Future<void> _confirmClearCredit() async {
    final s = DubeLocaleScope.stringsOf(context);
    final unpaid =
        _customer.transactions.where((t) => !t.isPaid).toList();
    if (unpaid.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.tr('noOpenCredit')),
        ),
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(s.tr('clearCreditTitle')),
        content: Text(
          s
              .tr('clearCreditBody')
              .replaceAll('{count}', '${unpaid.length}')
              .replaceAll('{name}', _customer.name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.tr('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style:
                TextButton.styleFrom(foregroundColor: DubeColors.greenDeep),
            child: Text(s.tr('clearCredit')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    var cleared = 0;
    var failed = 0;
    try {
      final service = DubeScope.of(context).transactionService;
      for (final txn in unpaid) {
        try {
          await service.setTransactionPaid(txn.id, isPaid: true);
          cleared++;
        } catch (e) {
          failed++;
          debugPrint('DUBE_CLEAR_ERR: ${txn.id} err=$e');
        }
      }
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(failed == 0
              ? s.tr('creditCleared').replaceAll('{count}', '$cleared')
              : s
                  .tr('couldntClearSome')
                  .replaceAll('{failed}', '$failed')
                  .replaceAll('{cleared}', '$cleared')),
        ),
      );
      _reload();
    } catch (e) {
      debugPrint('DUBE_CLEAR_ERR: unexpected $e');
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.tr('couldntClearCredit'))),
      );
    }
  }

  void _showTransactionMenu(TransactionRecord txn) {
    final s = DubeLocaleScope.stringsOf(context);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => _TransactionActionsSheet(
        txn: txn,
        onMarkPaid: () async {
          final messenger = ScaffoldMessenger.of(context);
          await DubeScope.of(context)
              .transactionService
              .setTransactionPaid(txn.id, isPaid: !txn.isPaid);
          if (context.mounted) Navigator.pop(context);
          if (mounted) {
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  txn.isPaid
                      ? s.tr('markedAsUnpaid')
                      : s.tr('markedAsPaid'),
                ),
              ),
            );
            _reload();
          }
        },
        onEdit: () => _editTransaction(context, txn),
        onDelete: () async {
          await DubeScope.of(context)
              .transactionService
              .deleteTransaction(txn.id);
          if (context.mounted) Navigator.pop(context);
          if (mounted) {
            final stillExists = await _reload();
            if (!stillExists && mounted) {
              Navigator.of(this.context).pop(true);
            }
          }
        },
      ),
    );
  }

  Future<void> _editTransaction(BuildContext outer, TransactionRecord txn) async {
    final service = DubeScope.of(context).transactionService;
    final productController = TextEditingController(text: txn.productName);
    final qtyController =
        TextEditingController(text: DubeFormat.number(txn.quantity));
    final priceController =
        TextEditingController(text: DubeFormat.number(txn.unitPrice));

    final saved = await showModalBottomSheet<bool>(
      context: outer,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheet) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheet).viewInsets.bottom,
        ),
        child: _EditFieldsSheet(
          product: productController,
          quantity: qtyController,
          price: priceController,
        ),
      ),
    );
    if (saved != true) return;

    final quantity = double.tryParse(qtyController.text.replaceAll(',', '')) ?? 0;
    final unitPrice =
        double.tryParse(priceController.text.replaceAll(',', '')) ?? 0;
    try {
      await service.updateTransaction(
            id: txn.id,
            productName: productController.text,
            quantity: quantity,
            unitPrice: unitPrice,
            dueDate: txn.dueDate,
            notes: txn.notes,
          );
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(DubeLocaleScope.stringsOf(context).tr('couldntUpdateSale'))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    final balance = _customer.balance;
    final ledger = buildLedger(
      credits: _customer.transactions,
      payments: _customer.payments,
      creditDate: (t) => t.createdAt,
      creditAmount: (t) => t.totalPrice,
      paymentDate: (p) => p.createdAt,
      paymentAmount: (p) => p.amount,
      newestFirst: true,
    );

    return Scaffold(
      backgroundColor: DubeColors.canvas,
      appBar: AppBar(
        title: Text(s.tr('customerTitle')),
        actions: [
          IconButton(
            onPressed: _busy ? null : _confirmClearCredit,
            tooltip: s.tr('clearCredit'),
            icon: const Icon(Icons.auto_fix_high, color: DubeColors.blue),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.all(DubeSpace.s16),
          children: [
            _header(context),
            const SizedBox(height: DubeSpace.s16),
            DubeBalanceCard(
              title: s.tr('outstandingBalance'),
              amount: DubeFormat.money(balance.outstanding),
              subtitle: balance.hasOutstanding
                  ? s.tr('openBalanceToCollect')
                  : s.tr('noOpenBalance'),
              tiles: [
                DubeStatTile(
                  value: DubeFormat.money(balance.totalCreditSales)
                      .replaceFirst('ETB ', ''),
                  label: s.tr('totalSales'),
                ),
                DubeStatTile(
                  value: DubeFormat.money(balance.totalPayments)
                      .replaceFirst('ETB ', ''),
                  label: s.tr('totalPaid'),
                ),
              ],
            ),
            const SizedBox(height: DubeSpace.s16),
            Row(
              children: [
                Expanded(
                  child: DubePrimaryButton(
                    label: s.tr('giveCredit'),
                    icon: Icons.add_card_rounded,
                    onPressed: _openGiveCredit,
                  ),
                ),
                const SizedBox(width: DubeSpace.s12),
                Expanded(
                  child: DubeSecondaryButton(
                    label: s.tr('recordPaymentTitle'),
                    icon: Icons.payments_outlined,
                    onPressed: _openRecordPayment,
                  ),
                ),
              ],
            ),
            const SizedBox(height: DubeSpace.s8),
            Row(
              children: [
                Expanded(
                  child: DubeSecondaryButton(
                    label: s.tr('sendToCustomer'),
                    icon: Icons.send_outlined,
                    onPressed: _openSendStatement,
                  ),
                ),
              ],
            ),
            const SizedBox(height: DubeSpace.s8),
            Row(
              children: [
                Expanded(child: _miniStat(s.tr('sales'), '${_customer.transactionCount}')),
                const SizedBox(width: DubeSpace.s12),
                Expanded(
                  child: _miniStat(s.tr('payments'), '${_customer.paymentCount}'),
                ),
              ],
            ),
            const SizedBox(height: DubeSpace.s20),
            DubeSectionHeader(title: s.tr('ledger')),
            const SizedBox(height: DubeSpace.s8),
            if (ledger.isEmpty)
              DubeEmptyState(
                icon: Icons.receipt_long_outlined,
                title: s.tr('noRecordsYet'),
                message: s.tr('noRecordsMessage'),
              )
            else
              for (final entry in ledger) _ledgerRow(context, entry),
            const SizedBox(height: DubeSpace.s24),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    final customer = _customer;
    return DubeCard(
      padding: const EdgeInsets.all(DubeSpace.s16),
      child: Row(
        children: [
          DubeAvatar(name: customer.name, size: 56),
          const SizedBox(width: DubeSpace.s16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(customer.name, style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: DubeSpace.s4),
                Text(
                  customer.phone.isEmpty
                      ? s.tr('noPhone')
                      : DubeFormat.phone(customer.phone),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: DubeColors.inkSoft,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(width: DubeSpace.s4),
          IconButton(
            onPressed: _busy ? null : _confirmDelete,
            tooltip: s.tr('deleteCustomerTooltip'),
            icon: const Icon(Icons.person_off_outlined,
                color: DubeColors.red),
          ),
        ],
      ),
    );
  }

  Widget _ledgerRow(BuildContext context, LedgerEntry<TransactionRecord, PaymentRecord> entry) {
    final s = DubeLocaleScope.stringsOf(context);
    final isPayment = entry.isPayment;
    final txn = entry.credit;
    final pay = entry.payment;
    final method = (pay?.paymentMethod.name ?? 'cash') == 'cash'
        ? s.tr('cash')
        : s.tr('other');
    final title = isPayment ? s.tr('paymentReceived') : txn?.productName ?? s.tr('creditSale');
    final subtitle = isPayment
        ? '${method.toUpperCase()} · ${DubeFormat.dateTime(entry.createdAt)}'
        : '${txn?.quantity} × ${DubeFormat.money(txn?.unitPrice ?? 0)} · ${DubeFormat.date(entry.createdAt)}';
    final iconColor = isPayment ? DubeColors.green : DubeColors.blue;
    final amount = entry.amount;
    final balanceAfter = entry.balance;

    return Padding(
      padding: const EdgeInsets.only(bottom: DubeSpace.s10),
      child: DubeCard(
        padding: const EdgeInsets.all(DubeSpace.s14),
        onTap: isPayment ? null : () => _showTransactionMenu(entry.credit!),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(DubeSpace.s12),
              ),
              child: Icon(
                isPayment ? Icons.savings_outlined : Icons.credit_card_outlined,
                size: 20,
                color: iconColor,
              ),
            ),
            const SizedBox(width: DubeSpace.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      DubeSyncTag(localOnly: (txn?.isLocalOnly ?? false) || (pay?.isLocalOnly ?? false)),
                    ],
                  ),
                  const SizedBox(height: DubeSpace.s2),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(width: DubeSpace.s8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${isPayment ? '+' : ''}${DubeFormat.money(amount)}',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isPayment ? DubeColors.greenDeep : DubeColors.navy,
                  ),
                ),
                const SizedBox(height: DubeSpace.s2),
                Text(
                  s.tr('balanceShort').replaceAll(
                      '{amount}',
                      DubeFormat.money(balanceAfter).replaceFirst('ETB ', '')),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniStat(String label, String value, {Color? accent}) {
    return DubeMiniStat(label: label, value: value, accent: accent);
  }
}

class _TransactionActionsSheet extends StatelessWidget {
  const _TransactionActionsSheet({
    required this.txn,
    required this.onMarkPaid,
    required this.onEdit,
    required this.onDelete,
  });

  final TransactionRecord txn;
  final VoidCallback onMarkPaid;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return SafeArea(
      child: Material(
        color: DubeColors.surface,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(DubeTheme.radiusLg)),
        child: Padding(
          padding: const EdgeInsets.all(DubeSpace.s16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: DubeColors.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: DubeSpace.s16),
              Text(
                txn.productName,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: DubeSpace.s4),
              Text(
                DubeFormat.money(txn.totalPrice),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: DubeColors.navy,
                ),
              ),
              const SizedBox(height: DubeSpace.s20),
              ListTile(
                leading: const Icon(Icons.check_circle_outline,
                    color: DubeColors.green),
                title: Text(txn.isPaid ? s.tr('markAsUnpaid') : s.tr('markAsPaid')),
                subtitle: Text(
                  txn.isPaid ? s.tr('markUnpaidSub') : s.tr('markPaidSub'),
                ),
                onTap: onMarkPaid,
              ),
              ListTile(
                leading: const Icon(Icons.edit_outlined, color: DubeColors.blue),
                title: Text(s.tr('editSale')),
                subtitle: Text(s.tr('editSaleSub')),
                onTap: onEdit,
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: DubeColors.red),
                title: Text(s.tr('deleteSale')),
                subtitle: Text(s.tr('deleteSaleSub')),
                onTap: onDelete,
              ),
              const SizedBox(height: DubeSpace.s8),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditFieldsSheet extends StatefulWidget {
  const _EditFieldsSheet({
    required this.product,
    required this.quantity,
    required this.price,
  });

  final TextEditingController product;
  final TextEditingController quantity;
  final TextEditingController price;

  @override
  State<_EditFieldsSheet> createState() => _EditFieldsSheetState();
}

class _EditFieldsSheetState extends State<_EditFieldsSheet> {
  final _formKey = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return Material(
      color: DubeColors.surface,
      borderRadius:
          const BorderRadius.vertical(top: Radius.circular(DubeTheme.radiusLg)),
      child: Padding(
        padding: const EdgeInsets.all(DubeSpace.s20),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.tr('editSale'), style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: DubeSpace.s16),
                DubeTextField(
                  controller: widget.product,
                  label: s.tr('product'),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? s.tr('errEnterProductName')
                      : null,
                ),
                const SizedBox(height: DubeSpace.s12),
                Row(
                  children: [
                    Expanded(
                      child: DubeTextField(
                        controller: widget.quantity,
                        label: s.tr('quantity'),
                        keyboardType: TextInputType.number,
                        validator: (v) => (double.tryParse(
                                    (v ?? '').replaceAll(',', '')) ??
                                0) <=
                            0
                            ? s.tr('errEnterQuantity')
                            : null,
                      ),
                    ),
                    const SizedBox(width: DubeSpace.s12),
                    Expanded(
                      child: DubeTextField(
                        controller: widget.price,
                        label: s.tr('unitPriceEtb'),
                        keyboardType: TextInputType.number,
                        validator: (v) => (double.tryParse(
                                    (v ?? '').replaceAll(',', '')) ??
                                0) <=
                            0
                            ? s.tr('errEnterPrice')
                            : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: DubeSpace.s16),
                DubePrimaryButton(
                  label: s.tr('saveChanges'),
                  onPressed: () {
                    if (_formKey.currentState!.validate()) {
                      Navigator.pop(context, true);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet offering the two statement kinds the shopkeeper can send.
class _SendStatementSheet extends StatelessWidget {
  const _SendStatementSheet();

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return SafeArea(
      child: Material(
        color: DubeColors.surface,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(DubeTheme.radiusLg)),
        child: Padding(
          padding: const EdgeInsets.all(DubeSpace.s16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: DubeColors.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: DubeSpace.s16),
              Text(
                s.tr('sendToCustomer'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: DubeSpace.s8),
              ListTile(
                leading:
                    const Icon(Icons.summarize_outlined, color: DubeColors.blue),
                title: Text(s.tr('balanceSummary')),
                subtitle: Text(s.tr('balanceSummarySub')),
                onTap: () =>
                    Navigator.of(context).pop(StatementKind.balanceSummary),
              ),
              ListTile(
                leading:
                    const Icon(Icons.receipt_long_outlined, color: DubeColors.blue),
                title: Text(s.tr('fullStatement')),
                subtitle: Text(s.tr('fullStatementSub')),
                onTap: () =>
                    Navigator.of(context).pop(StatementKind.fullStatement),
              ),
              const SizedBox(height: DubeSpace.s8),
            ],
          ),
        ),
      ),
    );
  }
}

/// Review dialog between choosing a statement and opening the SMS composer.
///
/// Always shows the full message so the shopkeeper can check it before
/// sending, and warns when the message spans more than one SMS segment.
class _StatementReviewDialog extends StatelessWidget {
  const _StatementReviewDialog({
    required this.statement,
    required this.onSend,
  });

  final CustomerStatement statement;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text(s.tr('reviewStatement')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (statement.isLong) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: DubeSpace.s12,
                  vertical: DubeSpace.s10,
                ),
                decoration: BoxDecoration(
                  color: DubeColors.orangeTint,
                  borderRadius: BorderRadius.circular(DubeSpace.s10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        size: 18, color: DubeColors.orange),
                    const SizedBox(width: DubeSpace.s8),
                    Expanded(
                      child: Text(
                        s.tr('longSmsWarning'),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: DubeColors.orangeDeep,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: DubeSpace.s12),
            ],
            if (statement.hasRecipient) ...[
              Text(
                s.tr('toRecipient').replaceAll(
                    '{recipient}',
                    AuthService.formatPhoneForDisplay(statement.recipient)),
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: DubeColors.inkSoft),
              ),
              const SizedBox(height: DubeSpace.s8),
            ],
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 320),
              padding: const EdgeInsets.all(DubeSpace.s12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(DubeSpace.s10),
              ),
              child: SelectableText(statement.text),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(s.tr('cancel')),
        ),
        FilledButton(
          onPressed: onSend,
          child: Text(s.tr('sendViaSms')),
        ),
      ],
    );
  }
}