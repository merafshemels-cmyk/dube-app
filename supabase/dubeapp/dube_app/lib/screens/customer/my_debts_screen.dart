import 'package:flutter/material.dart';

import '../../scope/dube_scope.dart';
import '../../services/auth_service.dart';
import '../../services/transaction_service.dart';
import '../../theme/dube_formats.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_customer_rows.dart';
import '../../widgets/dube_widgets.dart';

/// Customer's unpaid credit sales across all shops.
class MyDebtsScreen extends StatefulWidget {
  const MyDebtsScreen({super.key, required this.user});

  final AppUser user;

  @override
  State<MyDebtsScreen> createState() => _MyDebtsScreenState();
}

class _MyDebtsScreenState extends State<MyDebtsScreen> {
  List<MyTransaction> _transactions = const [];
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
          .fetchMyTransactions();
      if (!mounted) return;
      setState(() {
        _transactions = list;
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

  List<MyTransaction> get _unpaid =>
      _transactions.where((t) => !t.isPaid).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  double get _totalOutstanding =>
      _unpaid.fold(0.0, (sum, t) => sum + t.totalPrice);

  @override
  Widget build(BuildContext context) {
    final unpaid = _unpaid;
    return Scaffold(
      backgroundColor: DubeColors.canvas,
      appBar: AppBar(title: const Text('My debts')),
      body: SafeArea(
        top: false,
        child: _loading
            ? const DubeLoadingState(message: 'Loading your debts…')
            : _failed
                ? DubeErrorState(
                    message: "We couldn't load your debts.",
                    onRetry: _load,
                  )
                : unpaid.isEmpty
                    ? const DubeEmptyState(
                        icon: Icons.celebration_outlined,
                        title: "You're all caught up!",
                        message:
                            'No unpaid sales right now. Check back after '
                            'your next visit.',
                      )
                    : ListView(
                        padding: const EdgeInsets.all(DubeSpace.s16),
                        children: [
                          DubeBalanceCard(
                            title: 'Total outstanding',
                            amount: DubeFormat.money(_totalOutstanding),
                            subtitle:
                                '${unpaid.length} unpaid sale${unpaid.length == 1 ? '' : 's'} across '
                                '${unpaid.map((t) => t.shopName).toSet().length} shop${unpaid.map((t) => t.shopName).toSet().length == 1 ? '' : 's'}',
                          ),
                          const SizedBox(height: DubeSpace.s20),
                          ...unpaid.map(
                              (t) => CustomerLedgerRow(transaction: t)),
                        ],
                      ),
      ),
    );
  }
}