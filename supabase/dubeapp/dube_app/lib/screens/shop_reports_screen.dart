import 'package:flutter/material.dart';

import '../models/shop_metrics.dart';
import '../services/transaction_service.dart';

/// Owner-facing shop reports: credit sales and payments aggregated by period
/// (today / last 7 days / this month).
///
/// All figures come from [computeShopReport], which uses the same centralized
/// balance formula as the dashboard and ledger, and includes pending offline
/// rows the owner has already recorded locally.
class ShopReportsScreen extends StatefulWidget {
  const ShopReportsScreen({
    super.key,
    required this.transactionService,
    required this.shop,
    required this.translate,
    this.now,
  });

  final TransactionService transactionService;
  final ShopAccount shop;
  final String Function(String) translate;

  /// Clock source for the report windows; defaults to now. Injectable so
  /// tests can pin a moment independent of the day the suite runs.
  final DateTime Function()? now;

  @override
  State<ShopReportsScreen> createState() => _ShopReportsScreenState();
}

class _ShopReportsScreenState extends State<ShopReportsScreen> {
  ReportPeriod _period = ReportPeriod.daily;
  List<TransactionRecord> _transactions = const [];
  List<PaymentRecord> _payments = const [];
  List<ShopCustomer> _customers = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final customers =
          await widget.transactionService.fetchCustomers(widget.shop.id);
      final payments =
          await widget.transactionService.fetchPayments(widget.shop.id);
      if (!mounted) return;
      setState(() {
        _customers = customers;
        _payments = payments;
        _transactions = [
          for (final customer in customers) ...customer.transactions,
        ];
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'couldNotLoadReports';
      });
    }
  }

  ShopReport get _report => computeShopReport(
        transactions: _transactions,
        payments: _payments,
        customers: _customers,
        period: _period,
        now: widget.now?.call() ?? DateTime.now(),
      );

  String _localize(String key, String fallback,
      [Map<String, String> args = const {}]) {
    var value = widget.translate(key);
    if (value == key) value = fallback;
    args.forEach((k, v) {
      value = value.replaceAll('{$k}', v);
    });
    return value;
  }

  String _money(double value) => '\$${value.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(_localize('reportsTitle', 'Reports'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_localize(_error!, 'Could not load reports.')),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _load,
                        child: Text(_localize('retry', 'Retry')),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      SegmentedButton<ReportPeriod>(
                        segments: [
                          ButtonSegment(
                            value: ReportPeriod.daily,
                            label: Text(_localize('today', 'Today')),
                          ),
                          ButtonSegment(
                            value: ReportPeriod.weekly,
                            label: Text(_localize('last7Days', 'Last 7 days')),
                          ),
                          ButtonSegment(
                            value: ReportPeriod.monthly,
                            label: Text(_localize('thisMonth', 'This month')),
                          ),
                        ],
                        selected: {_period},
                        onSelectionChanged: (selection) {
                          setState(() => _period = selection.first);
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _report.range.label,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _ReportCard(
                              label: _localize('creditSales', 'Credit sales'),
                              value: _money(_report.creditTotal),
                              sub: _localize(
                                'salesCount',
                                '{count} sales',
                                {'count': '${_report.creditCount}'},
                              ),
                              icon: Icons.storefront_outlined,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _ReportCard(
                              label: _localize('paymentsReceived', 'Payments'),
                              value: _money(_report.paymentTotal),
                              sub: _localize(
                                'paymentsCount',
                                '{count} payments',
                                {'count': '${_report.paymentCount}'},
                              ),
                              icon: Icons.payments_outlined,
                              color: Colors.green.shade700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _ReportCard(
                              label: _localize(
                                  'outstandingLabel', 'Outstanding credit'),
                              value: _money(_report.outstanding),
                              sub: _localize('allTime', 'All time'),
                              icon: Icons.account_balance_wallet_outlined,
                              color: Colors.teal.shade700,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _ReportCard(
                              label:
                                  _localize('customersOwing', 'Customers owing'),
                              value: '${_report.customersOwing}',
                              sub: _localize(
                                  'customersOwingSub',
                                  'with a balance'),
                              icon: Icons.people_outline,
                              color: Colors.orange.shade800,
                            ),
                          ),
                        ],
                      ),
                      if (_report.pendingCount > 0) ...[
                        const SizedBox(height: 12),
                        _PendingBanner(
                          message: _localize(
                            'pendingInPeriod',
                            '{count} entries in this period are still waiting '
                                'to sync.',
                            {'count': '${_report.pendingCount}'},
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.label,
    required this.value,
    required this.sub,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          Text(
            sub,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}

class _PendingBanner extends StatelessWidget {
  const _PendingBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_upload_outlined, color: Colors.orange.shade800),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: Colors.orange.shade900),
            ),
          ),
        ],
      ),
    );
  }
}
