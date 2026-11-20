import 'package:flutter/material.dart';

import '../../scope/dube_scope.dart';
import '../../services/auth_service.dart';
import '../../services/transaction_service.dart';
import '../../theme/dube_formats.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_customer_rows.dart';
import '../../widgets/dube_widgets.dart';

/// Customer's payment records across all shops, newest first.
class PaymentHistoryScreen extends StatefulWidget {
  const PaymentHistoryScreen({super.key, required this.user});

  final AppUser user;

  @override
  State<PaymentHistoryScreen> createState() => _PaymentHistoryScreenState();
}

class _PaymentHistoryScreenState extends State<PaymentHistoryScreen> {
  List<MyPayment> _payments = const [];
  bool _loading = true;
  bool _failed = false;

  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final list = await DubeScope.of(context)
          .transactionService
          .fetchMyPayments();
      if (!mounted) return;
      setState(() {
        _payments = list;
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

  @override
  Widget build(BuildContext context) {
    final sorted = _payments.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final totalPaid = sorted.fold(0.0, (sum, p) => sum + p.amount);
    return Scaffold(
      backgroundColor: DubeColors.canvas,
      appBar: AppBar(title: const Text('Payment history')),
      body: SafeArea(
        top: false,
        child: _loading
            ? const DubeLoadingState(message: 'Loading payments…')
            : _failed
                ? DubeErrorState(
                    message: "We couldn't load your payment history.",
                    onRetry: _load,
                  )
                : sorted.isEmpty
                    ? const DubeEmptyState(
                        icon: Icons.payments_outlined,
                        title: 'No payments yet',
                        message:
                            'Payments you make at the shop will appear here.',
                      )
                    : ListView(
                        padding: const EdgeInsets.all(DubeSpace.s16),
                        children: [
                          DubeBalanceCard(
                            title: 'Total paid to shops',
                            amount: DubeFormat.money(totalPaid),
                            subtitle:
                                '${sorted.length} payment${sorted.length == 1 ? '' : 's'} recorded',
                          ),
                          const SizedBox(height: DubeSpace.s20),
                          ...sorted.map(
                              (p) => CustomerPaymentRow(payment: p)),
                        ],
                      ),
      ),
    );
  }
}