import 'package:flutter/material.dart';

import '../../l10n/dube_locale.dart';
import '../../scope/dube_scope.dart';
import '../../services/transaction_service.dart';
import '../../theme/dube_formats.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_widgets.dart';

/// Records a credit sale for a customer (offline-first via the service).
class GiveCreditScreen extends StatefulWidget {
  const GiveCreditScreen({
    super.key,
    required this.shop,
    this.preselectName,
    this.preselectPhone,
  });

  final ShopAccount shop;
  final String? preselectName;
  final String? preselectPhone;

  @override
  State<GiveCreditScreen> createState() => _GiveCreditScreenState();
}

class _GiveCreditScreenState extends State<GiveCreditScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.preselectName ?? '');
  late final _phone = TextEditingController(text: widget.preselectPhone ?? '');
  final _product = TextEditingController();
  final _quantity = TextEditingController(text: '1');
  final _price = TextEditingController();
  final _due = TextEditingController();
  final _notes = TextEditingController();
  DateTime? _dueDate;
  bool _submitting = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _product.dispose();
    _quantity.dispose();
    _price.dispose();
    _due.dispose();
    _notes.dispose();
    super.dispose();
  }

  double get _total {
    final qty = double.tryParse(_quantity.text.replaceAll(',', '')) ?? 0;
    final price = double.tryParse(_price.text.replaceAll(',', '')) ?? 0;
    return qty * price;
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 730)),
      helpText: DubeLocaleScope.stringsOf(context).tr('dueDate'),
    );
    if (picked == null) return;
    setState(() {
      _dueDate = picked;
      _due.text = DubeFormat.date(picked);
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final s = DubeLocaleScope.stringsOf(context);
    setState(() => _submitting = true);
    try {
      final record =
          await DubeScope.of(context).transactionService.recordCreditSale(
                shopId: widget.shop.id,
                customerName: _name.text,
                customerPhone: _phone.text,
                productName: _product.text,
                quantity: double.tryParse(_quantity.text.replaceAll(',', '')) ?? 1,
                unitPrice: double.tryParse(_price.text.replaceAll(',', '')) ?? 0,
                dueDate: _dueDate,
                notes: _notes.text,
              );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            record.isLocalOnly
                ? s.tr('savedLocally')
                : s.tr('creditRecordedFor').replaceAll('{name}', _name.text.trim()),
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(s.tr('couldntRecordCredit'))),
      );
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return Scaffold(
      backgroundColor: DubeColors.canvas,
      appBar: AppBar(title: Text(s.tr('giveCreditTitle'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([_quantity, _price]),
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(DubeSpace.s16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DubeBalanceCard(
                    title: s.tr('saleTotal'),
                    amount: DubeFormat.money(_total),
                    subtitle: s.tr('autoCalculated'),
                  ),
                  const SizedBox(height: DubeSpace.s16),
                  DubeTextField(
                    controller: _name,
                    label: s.tr('customerName'),
                    prefixIcon: Icons.person_outline_rounded,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? s.tr('errEnterCustomerName')
                        : null,
                  ),
                  const SizedBox(height: DubeSpace.s12),
                  DubeTextField(
                    controller: _phone,
                    label: s.tr('customerPhone'),
                    hint: s.tr('phoneHint'),
                    prefixIcon: Icons.phone_rounded,
                    keyboardType: TextInputType.phone,
                  ),
                  const SizedBox(height: DubeSpace.s12),
                  DubeTextField(
                    controller: _product,
                    label: s.tr('product'),
                    prefixIcon: Icons.inventory_2_outlined,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? s.tr('errWhatDidTheyBuy')
                        : null,
                  ),
                  const SizedBox(height: DubeSpace.s12),
                  Row(
                    children: [
                      Expanded(
                        child: DubeTextField(
                          controller: _quantity,
                          label: s.tr('quantity'),
                          keyboardType: TextInputType.number,
                          validator: (v) =>
                              (double.tryParse((v ?? '').replaceAll(',', '')) ??
                                      0) <=
                                  0
                                  ? s.tr('errQty')
                                  : null,
                        ),
                      ),
                      const SizedBox(width: DubeSpace.s12),
                      Expanded(
                        child: DubeTextField(
                          controller: _price,
                          label: s.tr('unitPriceEtb'),
                          keyboardType: TextInputType.number,
                          validator: (v) =>
                              (double.tryParse((v ?? '').replaceAll(',', '')) ??
                                      0) <=
                                  0
                                  ? s.tr('errPrice')
                                  : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: DubeSpace.s12),
                  DubeTextField(
                    controller: _due,
                    label: s.tr('dueDateOptional'),
                    prefixIcon: Icons.calendar_today_outlined,
                    readOnly: true,
                    suffix: InkWell(
                      onTap: _pickDueDate,
                      child: const Padding(
                        padding: EdgeInsets.all(DubeSpace.s12),
                        child: Icon(Icons.expand_more_rounded,
                            color: DubeColors.inkFaint),
                      ),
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
                    label: s.tr('recordCreditSale'),
                    icon: Icons.check_circle_outline,
                    onPressed: _submitting ? null : _submit,
                    loading: _submitting,
                  ),
                  const SizedBox(height: DubeSpace.s12),
                  Text(
                    s.tr('giveCreditFooter'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}