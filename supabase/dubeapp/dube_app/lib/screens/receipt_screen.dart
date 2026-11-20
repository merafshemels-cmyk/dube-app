import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../models/local_payment.dart';
import '../models/receipt.dart';
import '../services/auth_service.dart';
import '../theme/dube_formats.dart';

/// A full-screen digital receipt for a single credit sale or payment.
///
/// The receipt is a pure view of a [DigitalReceipt]: it renders the DUBE
/// brand header, the customer/shop details, the product lines, and the
/// balance figures, plus Share / Copy actions. Offline records (still waiting
/// to reach Supabase) show a "Pending synchronization" banner.
class ReceiptScreen extends StatelessWidget {
  const ReceiptScreen({
    super.key,
    required this.receipt,
    required this.translate,
  });

  final DigitalReceipt receipt;
  final String Function(String) translate;

  String _localize(String key, String fallback) {
    final value = translate(key);
    return value == key ? fallback : value;
  }

  String _formatMoney(double amount) {
    return '\$${amount.toStringAsFixed(2)}';
  }

  String _formatDateTime(DateTime date) => DubeFormat.dateTime(date);

  String _formatQuantity(double quantity) {
    return quantity == quantity.roundToDouble()
        ? quantity.toInt().toString()
        : quantity.toString();
  }

  String get _shareText {
    return receipt.toText(
      appName: _localize('appName', 'DUBE'),
      creditLabel: _localize('credit', 'Credit'),
      paymentLabel: _localize('payment', 'Payment'),
      phoneLabel: _localize('phoneNumber', 'Phone'),
      dateText: _formatDateTime(receipt.dateTime),
      qtyLabel: _localize('qtyLabel', 'Qty'),
      unitPriceLabel: _localize('unitPrice', 'Unit price'),
      totalLabel: _localize('totalPrice', 'Total'),
      outstandingLabel: _localize('outstanding', 'Outstanding'),
      paymentMethodLabel: _localize('paymentMethodLabel', 'Payment method'),
      referenceLabel: _localize('reference', 'Reference'),
      remainingLabel: _localize('remainingBalance', 'Remaining balance'),
      cashLabel: _localize('cash', 'Cash'),
      otherLabel: _localize('other', 'Other'),
      money: _formatMoney,
    );
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: _shareText));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(_localize('receiptCopied', 'Receipt copied'))),
      );
  }

  Future<void> _share(BuildContext context) async {
    try {
      await SharePlus.instance.share(ShareParams(text: _shareText));
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _localize(
                'receiptShareFailed',
                'Could not share the receipt. Try again.',
              ),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(_localize('receipt', 'Receipt')),
        actions: [
          IconButton(
            tooltip: _localize('copyReceipt', 'Copy receipt'),
            onPressed: () => _copy(context),
            icon: const Icon(Icons.copy_outlined),
          ),
          IconButton(
            tooltip: _localize('shareReceipt', 'Share receipt'),
            onPressed: () => _share(context),
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (receipt.isPending) ...[
            _buildPendingBanner(),
            const SizedBox(height: 12),
          ],
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: scheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(scheme),
                  const Divider(height: 28),
                  if (receipt.shopName.isNotEmpty)
                    _buildRow(
                      _localize('shopName', 'Shop'),
                      receipt.shopName,
                    ),
                  if (receipt.customerName.isNotEmpty)
                    _buildRow(
                      _localize('customerName', 'Customer name'),
                      receipt.customerName,
                    ),
                  if (receipt.showCustomerPhone)
                    _buildRow(
                      _localize('phoneNumber', 'Phone'),
                      AuthService.formatPhoneForDisplay(
                        receipt.customerPhone,
                      ),
                    ),
                  _buildRow(
                    _localize('dateTime', 'Date/Time'),
                    _formatDateTime(receipt.dateTime),
                  ),
                  const SizedBox(height: 8),
                  if (receipt.isCredit && receipt.lines.isNotEmpty) ...[
                    const Divider(height: 24),
                    _buildLineItemsHeader(),
                    for (final line in receipt.lines) _buildLineItem(line),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          _localize('totalPrice', 'Total'),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _formatMoney(receipt.total),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (receipt.isPayment) ...[
                    const Divider(height: 24),
                    if (receipt.paymentAmount != null)
                      _buildRow(
                        _localize('paymentAmount', 'Payment amount'),
                        _formatMoney(receipt.paymentAmount!),
                      ),
                    _buildRow(
                      _localize('paymentMethodLabel', 'Payment method'),
                      _localize(
                        receipt.paymentMethod == PaymentMethod.cash
                            ? 'cash'
                            : 'other',
                        receipt.paymentMethod == PaymentMethod.cash
                            ? 'Cash'
                            : 'Other',
                      ),
                    ),
                    if (receipt.reference != null &&
                        receipt.reference!.isNotEmpty)
                      _buildRow(
                        _localize('reference', 'Reference'),
                        receipt.reference!,
                      ),
                    if (receipt.remainingBalance != null)
                      _buildRow(
                        _localize('remainingBalance', 'Remaining balance'),
                        _formatMoney(receipt.remainingBalance!),
                        valueColor: Colors.green.shade700,
                      ),
                  ],
                  const Divider(height: 24),
                  _buildRow(
                    _localize('transactionType', 'Transaction type'),
                    _localize(
                      receipt.isCredit ? 'credit' : 'payment',
                      receipt.isCredit ? 'Credit' : 'Payment',
                    ),
                  ),
                  _buildRow(
                    _localize('outstanding', 'Outstanding balance'),
                    _formatMoney(receipt.outstandingBalance),
                    valueColor: Colors.indigo.shade800,
                    emphasized: true,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.amber.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_upload_outlined, color: Colors.amber.shade900),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _localize('pendingSynchronization', 'Pending synchronization'),
              style: TextStyle(
                color: Colors.amber.shade900,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Center(
          child: Text(
            'DUBE',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              letterSpacing: 4,
              color: scheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(
            _localize('receipt', 'Receipt'),
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
        ),
      ],
    );
  }

  Widget _buildLineItemsHeader() {
    final style = TextStyle(
      color: Colors.grey.shade600,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(_localize('productName', 'Product'), style: style),
          ),
          Expanded(
            child: Text(
              _localize('qtyLabel', 'Qty'),
              textAlign: TextAlign.end,
              style: style,
            ),
          ),
          Expanded(
            child: Text(
              _localize('unitPrice', 'Unit'),
              textAlign: TextAlign.end,
              style: style,
            ),
          ),
          Expanded(
            child: Text(
              _localize('totalPrice', 'Total'),
              textAlign: TextAlign.end,
              style: style,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLineItem(ReceiptLine line) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              line.product,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
          Expanded(
            child: Text(
              _formatQuantity(line.quantity),
              textAlign: TextAlign.end,
            ),
          ),
          Expanded(
            child: Text(
              _formatMoney(line.unitPrice),
              textAlign: TextAlign.end,
            ),
          ),
          Expanded(
            child: Text(
              _formatMoney(line.total),
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(
    String label,
    String value, {
    Color? valueColor,
    bool emphasized = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: TextStyle(color: Colors.grey.shade600),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontWeight: emphasized ? FontWeight.bold : FontWeight.w600,
                fontSize: emphasized ? 16 : null,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
