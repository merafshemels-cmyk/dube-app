import 'package:flutter/material.dart';

import '../../scope/dube_scope.dart';
import '../../services/auth_service.dart';
import '../../services/transaction_service.dart';
import '../../theme/dube_formats.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_customer_rows.dart';
import '../../widgets/dube_widgets.dart';
import 'payment_history_screen.dart';
import 'payment_info_screen.dart';

/// Per-shop summary for the customer dashboard. The customer only ever sees
/// records linked to their own profile (RLS), so summing here is safe.
class _ShopSummary {
  _ShopSummary(this.name);
  final String name;
  double outstanding = 0;
  int pendingCount = 0;
  int paidCount = 0;
}

/// Customer home tab: aggregate outstanding across all shops, per-shop cards,
/// quick actions.
class CustomerDashboardScreen extends StatefulWidget {
  const CustomerDashboardScreen({super.key, required this.user});

  final AppUser user;

  @override
  State<CustomerDashboardScreen> createState() =>
      _CustomerDashboardScreenState();
}

class _CustomerDashboardScreenState extends State<CustomerDashboardScreen> {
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
    final service = DubeScope.of(context).transactionService;
    try {
      final transactions = await service.fetchMyTransactions();
      if (!mounted) return;
      setState(() {
        _transactions = transactions;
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

  double get _totalOutstanding =>
      _transactions.where((t) => !t.isPaid).fold(0.0, (sum, t) => sum + t.totalPrice);

  int get _unpaidCount => _transactions.where((t) => !t.isPaid).length;

  List<_ShopSummary> get _shops {
    final map = <String, _ShopSummary>{};
    for (final t in _transactions) {
      final key = t.shopName.isEmpty ? 'My shop' : t.shopName;
      final summary = map.putIfAbsent(key, () => _ShopSummary(key));
      if (t.isPaid) {
        summary.paidCount += 1;
      } else {
        summary.outstanding += t.totalPrice;
        summary.pendingCount += 1;
      }
    }
    final sorted = map.values.toList()
      ..sort((a, b) => b.outstanding.compareTo(a.outstanding));
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DubeColors.canvas,
      body: SafeArea(
        top: false,
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: EdgeInsets.zero,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              _Hero(
                user: widget.user,
                outstanding: _totalOutstanding,
                unpaidCount: _unpaidCount,
              ),
              Padding(
                padding: const EdgeInsets.all(DubeSpace.s16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        DubeSectionHeader(title: 'Your shops',
                            padding: EdgeInsets.zero),
                        const Spacer(),
                        Text(
                          'Updated ${DubeFormat.time(DateTime.now())}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    const SizedBox(height: DubeSpace.s12),
                    if (_loading)
                      const DubeLoadingState(
                          compact: true, message: 'Loading your balances…')
                    else if (_failed)
                      DubeErrorState(
                        message: "We couldn't refresh your balances.",
                        onRetry: _load,
                      )
                    else if (_shops.isEmpty)
                      const DubeEmptyState(
                        icon: Icons.store_outlined,
                        title: 'No balances yet',
                        message:
                            'When a shop gives you credit and records it, it '
                            'will show up here.',
                      )
                    else
                      ..._shops.map(
                        (s) => _ShopCard(summary: s, onTap: _openShop),
                      ),
                    const SizedBox(height: DubeSpace.s24),
                    DubeSectionHeader(title: 'Need help?', padding: EdgeInsets.zero),
                    const SizedBox(height: DubeSpace.s12),
                    Row(
                      children: [
                        Expanded(
                          child: DubeQuickAction(
                            icon: Icons.help_outline_rounded,
                            label: 'How to pay',
                            accent: DubeColors.blue,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                  builder: (_) =>
                                      const PaymentInfoScreen()),
                            ),
                          ),
                        ),
                        const SizedBox(width: DubeSpace.s12),
                        Expanded(
                          child: DubeQuickAction(
                            icon: Icons.payments_outlined,
                            label: 'Payment history',
                            accent: DubeColors.green,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(builder: (_) =>
                                  PaymentHistoryScreen(user: widget.user)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openShop(_ShopSummary shop) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ShopDetailScreen(
          shopName: shop.name,
          transactions: _transactions
              .where((t) => (t.shopName.isEmpty ? 'My shop' : t.shopName) == shop.name)
              .toList(),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.user,
    required this.outstanding,
    required this.unpaidCount,
  });

  final AppUser user;
  final double outstanding;
  final int unpaidCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: DubeTheme.heroGradient,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(DubeTheme.radiusLg),
          bottomRight: Radius.circular(DubeTheme.radiusLg),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(
          DubeSpace.s20, DubeSpace.s24, DubeSpace.s20, DubeSpace.s28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hello, ${user.fullName.split(' ').first}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: DubeSpace.s4),
          Text(
            'Today · ${DubeFormat.relativeDate(DateTime.now())}',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: Colors.white.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: DubeSpace.s24),
          DubeBalanceCard(
            amount: DubeFormat.money(outstanding),
            title: 'Total outstanding',
            subtitle: unpaidCount == 0
                ? 'No unpaid balances'
                : '$unpaidCount unpaid sale${unpaidCount == 1 ? '' : 's'}',
          ),
        ],
      ),
    );
  }
}

class _ShopCard extends StatelessWidget {
  const _ShopCard({required this.summary, required this.onTap});

  final _ShopSummary summary;
  final ValueChanged<_ShopSummary> onTap;

  @override
  Widget build(BuildContext context) {
    final hasBalance = summary.outstanding > 0;
    return DubeCard(
      margin: const EdgeInsets.only(bottom: DubeSpace.s12),
      child: InkWell(
        borderRadius: BorderRadius.circular(DubeTheme.radiusMd),
        onTap: () => onTap(summary),
        child: Padding(
          padding: const EdgeInsets.all(DubeSpace.s16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: DubeColors.blueTint,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.storefront_outlined,
                    size: 22, color: DubeColors.blue),
              ),
              const SizedBox(width: DubeSpace.s14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: DubeColors.navy,
                      ),
                    ),
                    const SizedBox(height: DubeSpace.s2),
                    Text(
                      '${summary.pendingCount} unpaid · ${summary.paidCount} paid',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: DubeSpace.s8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    DubeFormat.money(summary.outstanding),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: DubeColors.navy,
                    ),
                  ),
                  const SizedBox(height: DubeSpace.s4),
                  DubeStatusChip(
                    label: hasBalance ? 'Due' : 'Settled',
                    status: hasBalance
                        ? DubeStatus.warning
                        : DubeStatus.neutral,
                  ),
                ],
              ),
              const SizedBox(width: DubeSpace.s4),
              const Icon(Icons.chevron_right_rounded,
                  color: DubeColors.inkFaint),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShopDetailScreen extends StatelessWidget {
  const _ShopDetailScreen({
    required this.shopName,
    required this.transactions,
  });

  final String shopName;
  final List<MyTransaction> transactions;

  @override
  Widget build(BuildContext context) {
    final outstanding = transactions
        .where((t) => !t.isPaid)
        .fold(0.0, (sum, t) => sum + t.totalPrice);
    final sorted = transactions.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return Scaffold(
      backgroundColor: DubeColors.canvas,
      appBar: AppBar(title: Text(shopName)),
      body: ListView(
        padding: const EdgeInsets.all(DubeSpace.s16),
        children: [
          DubeBalanceCard(
            title: 'Outstanding at $shopName',
            amount: DubeFormat.money(outstanding),
            subtitle:
                '${transactions.length} total record${transactions.length == 1 ? '' : 's'}',
          ),
          const SizedBox(height: DubeSpace.s20),
          DubeSectionHeader(title: 'Sale history', padding: EdgeInsets.zero),
          const SizedBox(height: DubeSpace.s8),
          if (transactions.isEmpty)
            const DubeEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No records',
              message: 'Nothing to show for this shop yet.',
            )
          else
            ...sorted.map((t) => CustomerLedgerRow(transaction: t)),
          const SizedBox(height: DubeSpace.s16),
        ],
      ),
    );
  }
}