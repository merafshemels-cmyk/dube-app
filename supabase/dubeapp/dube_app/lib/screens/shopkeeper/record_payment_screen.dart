import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/dube_locale.dart';
import '../../models/local_payment.dart';
import '../../models/receipt.dart';
import '../../scope/dube_scope.dart';
import '../../services/transaction_service.dart';
import '../../theme/dube_formats.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_widgets.dart';
import '../receipt_screen.dart';

/// Records a customer payment (offline-first via the service) and shows a
/// digital receipt.
class RecordPaymentScreen extends StatefulWidget {
  const RecordPaymentScreen({
    super.key,
    required this.shop,
    this.preselectName,
    this.preselectPhone,
    this.customerId,
  });

  final ShopAccount shop;
  final String? preselectName;
  final String? preselectPhone;
  final String? customerId;

  @override
  State<RecordPaymentScreen> createState() => _RecordPaymentScreenState();
}

class _RecordPaymentScreenState extends State<RecordPaymentScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.preselectName ?? '');
  late final _phone = TextEditingController(text: widget.preselectPhone ?? '');
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  String? _customerId;
  PaymentMethod _method = PaymentMethod.cash;
  bool _submitting = false;
  double _outstandingBefore = 0;
  Timer? _lookupTimer;

  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _customerId = widget.customerId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _loadOutstanding();
  }

  @override
  void dispose() {
    _lookupTimer?.cancel();
    _name.dispose();
    _phone.dispose();
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _loadOutstanding() async {
    if (widget.preselectPhone == null || widget.preselectPhone!.isEmpty) return;
    try {
      final customer = await DubeScope.of(context)
          .transactionService
          .fetchCustomer(widget.shop.id, widget.preselectPhone!);
      if (customer == null) return;
      if (!mounted) return;
      setState(() => _outstandingBefore = customer.outstandingBalance);
    } catch (_) {}
  }

  /// Fills the phone (and linked customer) from an existing customer record so
  /// the shopkeeper only has to type the name and the amount.
  Future<void> _lookupPhoneForName(String value) async {
    final name = value.trim();
    if (widget.preselectPhone != null && widget.preselectPhone!.isNotEmpty) {
      return;
    }
    if (name.isEmpty) return;

    if (!mounted) return;
    final service = DubeScope.of(context).transactionService;
    try {
      final customers = await service.fetchCustomers(widget.shop.id);
      if (!mounted) return;
      final lower = name.toLowerCase();
      final exact = customers
          .where((c) => c.name.trim().toLowerCase() == lower)
          .toList();
      final matches = exact.isNotEmpty
          ? exact
          : customers
              .where((c) => c.name.trim().toLowerCase().contains(lower))
              .toList();
      // Only auto-fill when the name identifies one customer unambiguously.
      if (matches.length != 1) return;
      final customer = matches.first;
      final withId = customer.transactions
          .where((t) => t.customerId != null)
          .toList();
      setState(() {
        _phone.text = customer.phone;
        _customerId = withId.isEmpty ? null : withId.first.customerId;
        _outstandingBefore = customer.outstandingBalance;
      });
    } catch (_) {
      // Offline or lookup failed: the payment is still recorded by name.
    }
  }

  Future<void> _pickCustomer() async {
    final scope = DubeScope.of(context);
    final s = DubeLocaleScope.stringsOf(context);
    final customers = await scope.transactionService
        .fetchCustomers(widget.shop.id);
    if (!mounted) return;
    final picked = await showModalBottomSheet<ShopCustomer>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheet) => Material(
        color: DubeColors.surface,
        borderRadius: const BorderRadius.vertical(
            top: Radius.circular(DubeTheme.radiusLg)),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(DubeSpace.s16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(s.tr('chooseCustomer'), style: Theme.of(sheet).textTheme.titleLarge),
                const SizedBox(height: DubeSpace.s12),
                if (customers.isEmpty)
                  DubeEmptyState(
                    icon: Icons.search_off_rounded,
                    title: s.tr('noCustomersYet'),
                    message: s.tr('recordFirstCredit'),
                  )
                else
                  Flexible(
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: customers.length,
                      itemBuilder: (context, index) {
                        final c = customers[index];
                        return ListTile(
                          leading: DubeAvatar(name: c.name, size: 40),
                          title: Text(
                            c.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            c.phone.isEmpty
                                ? s.tr('noPhone')
                                : DubeFormat.phone(c.phone),
                          ),
                          trailing: Text(
                            DubeFormat.money(c.outstandingBalance),
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: c.outstandingBalance > 0
                                  ? DubeColors.orangeDeep
                                  : DubeColors.greenDeep,
                            ),
                          ),
                          onTap: () => Navigator.pop(sheet, c),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (picked == null) return;
    final txnWithId = picked.transactions.where((t) => t.customerId != null);
    setState(() {
      _name.text = picked.name;
      _phone.text = picked.phone;
      _customerId = txnWithId.isNotEmpty ? txnWithId.first.customerId : null;
      _outstandingBefore = picked.outstandingBalance;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final s = DubeLocaleScope.stringsOf(context);
    final amount = double.tryParse(_amount.text.replaceAll(',', '')) ?? 0;
    setState(() => _submitting = true);
    try {
      final record =
          await DubeScope.of(context).transactionService.recordPayment(
                shopId: widget.shop.id,
                customerName: _name.text,
                customerPhone: _phone.text,
                amount: amount,
                paymentMethod: _method,
                customerId: _customerId,
                notes: _notes.text,
              );
      if (!mounted) return;
      final remaining =
          amount >= _outstandingBefore ? 0.0 : _outstandingBefore - amount;
      final receipt = DigitalReceipt.fromPayment(
        shopName: widget.shop.name,
        customerName: _name.text,
        customerPhone: '',
        dateTime: DateTime.now(),
        paymentAmount: amount,
        paymentMethod: _method,
        outstandingBalance: _outstandingBefore,
        remainingBalance: remaining,
        reference: record.id,
        syncStatus: record.syncStatus,
      );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => _PaymentSuccessScreen(
            shop: widget.shop,
            receipt: receipt,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.tr('couldntRecordPayment'))),
      );
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return Scaffold(
      backgroundColor: DubeColors.canvas,
      appBar: AppBar(title: Text(s.tr('recordPaymentTitle'))),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(DubeSpace.s16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DubeCard(
                padding: const EdgeInsets.all(DubeSpace.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.tr('collectingFrom'), style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: DubeSpace.s12),
                    Row(
                      children: [
                        DubeAvatar(name: _name.text.isEmpty ? '?' : _name.text, size: 46),
                        const SizedBox(width: DubeSpace.s12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _name.text.isEmpty ? s.tr('noCustomerSelected') : _name.text,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: _pickCustomer,
                          child: Text(s.tr('choose')),
                        ),
                      ],
                    ),
                    if (_outstandingBefore > 0) ...[
                      const SizedBox(height: DubeSpace.s10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(s.tr('openBalance'), style: Theme.of(context).textTheme.bodyMedium),
                          Text(
                            DubeFormat.money(_outstandingBefore),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: DubeColors.navy,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: DubeSpace.s16),
              DubeTextField(
                controller: _name,
                label: s.tr('customerName'),
                prefixIcon: Icons.person_outline_rounded,
                onChanged: (value) {
                  _lookupTimer?.cancel();
                  _lookupTimer = Timer(
                    const Duration(milliseconds: 350),
                    () => _lookupPhoneForName(value),
                  );
                },
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? s.tr('errEnterCustomerName')
                    : null,
              ),
              const SizedBox(height: DubeSpace.s12),
              ListenableBuilder(
                listenable: _amount,
                builder: (context, _) {
                  final amount =
                      double.tryParse(_amount.text.replaceAll(',', '')) ?? 0;
                  return DubeTextField(
                    controller: _amount,
                    label: s.tr('amountEtb'),
                    prefixIcon: Icons.payments_outlined,
                    keyboardType: TextInputType.number,
                    suffix: amount > 0
                        ? Padding(
                            padding:
                                const EdgeInsets.symmetric(horizontal: DubeSpace.s10),
                            child: Center(
                              child: DubeStatusChip(
                                label: _method == PaymentMethod.cash
                                    ? s.tr('cash')
                                    : s.tr('other'),
                                status: DubeStatus.success,
                              ),
                            ),
                          )
                        : null,
                    validator: (v) =>
                        (double.tryParse((v ?? '').replaceAll(',', '')) ?? 0) <=
                                0
                            ? s.tr('errEnterAmount')
                            : null,
                  );
                },
              ),
              const SizedBox(height: DubeSpace.s12),
              SegmentedButton<PaymentMethod>(
                segments: [
                  ButtonSegment(
                    value: PaymentMethod.cash,
                    label: Text(s.tr('cash')),
                    icon: const Icon(Icons.payments_outlined),
                  ),
                  ButtonSegment(
                    value: PaymentMethod.other,
                    label: Text(s.tr('other')),
                    icon: const Icon(Icons.more_horiz_rounded),
                  ),
                ],
                selected: {_method},
                onSelectionChanged: (selection) =>
                    setState(() => _method = selection.first),
                showSelectedIcon: false,
                style: SegmentedButton.styleFrom(
                  foregroundColor: DubeColors.ink,
                  selectedForegroundColor: DubeColors.blue,
                  selectedBackgroundColor: DubeColors.blueTint,
                  side: const BorderSide(color: DubeColors.outline),
                ),
              ),
              const SizedBox(height: DubeSpace.s12),
              DubeTextField(
                controller: _notes,
                label: s.tr('notesOptional'),
                prefixIcon: Icons.notes_rounded,
                maxLines: 2,
              ),
              const SizedBox(height: DubeSpace.s24),
              DubePrimaryButton(
                label: s.tr('recordPaymentTitle'),
                icon: Icons.check_circle_outline,
                onPressed: _submitting ? null : _submit,
                loading: _submitting,
              ),
              const SizedBox(height: DubeSpace.s12),
              Text(
                s.tr('paymentFooter'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentSuccessScreen extends StatelessWidget {
  const _PaymentSuccessScreen({required this.shop, required this.receipt});

  final ShopAccount shop;
  final DigitalReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return Scaffold(
      backgroundColor: DubeColors.canvas,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(DubeSpace.s20),
          child: Column(
            children: [
              const Spacer(),
              Container(
                width: 96,
                height: 96,
                decoration: const BoxDecoration(
                  color: DubeColors.greenTint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_rounded,
                    size: 52, color: DubeColors.green),
              ),
              const SizedBox(height: DubeSpace.s20),
              Text(s.tr('paymentRecorded'),
                  style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: DubeSpace.s8),
              Text(
                s
                    .tr('paymentFrom')
                    .replaceAll('{amount}', DubeFormat.money(receipt.paymentAmount ?? 0))
                    .replaceAll('{customer}', receipt.customerName),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: DubeColors.inkSoft,
                    ),
              ),
              const SizedBox(height: DubeSpace.s32),
              DubePrimaryButton(
                label: s.tr('viewReceipt'),
                icon: Icons.receipt_long_outlined,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ReceiptScreen(
                      receipt: receipt,
                      translate: s.tr,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: DubeSpace.s12),
              DubeSecondaryButton(
                label: s.tr('done'),
                onPressed: () => Navigator.of(context).pop(true),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
      ),
    );
  }
}