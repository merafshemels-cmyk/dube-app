import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/ledger.dart';
import '../models/local_payment.dart';
import '../models/local_transaction.dart';
import '../models/shop_metrics.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/sync_service.dart';
import '../services/session_cache.dart';
import '../services/transaction_service.dart';
import 'shop_reports_screen.dart';
import '../widgets/dube_skeleton.dart';

typedef AddSaleCallback = Future<TransactionRecord> Function(
  String name,
  String phone,
  String product,
  double quantity,
  double unitPrice,
  DateTime? dueDate,
  String? notes,
);

typedef ReceivePaymentCallback = Future<PaymentRecord> Function(
  String name,
  String phone,
  double amount,
  PaymentMethod method,
  String? notes,
);

typedef EditTransactionCallback = Future<TransactionRecord> Function(
  String product,
  double quantity,
  double unitPrice,
  DateTime? dueDate,
  String? notes,
);

/// Shared formatters for the shop-owner screens.
String _formatMoney(double amount) {
  return '\$${amount.toStringAsFixed(2)}';
}

String _formatDate(DateTime date) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

String _formatDateTime(DateTime date) {
  final hh = date.hour.toString().padLeft(2, '0');
  final mm = date.minute.toString().padLeft(2, '0');
  return '${_formatDate(date)} · $hh:$mm';
}

String _displayPhone(String phone) {
  return phone.isEmpty ? '' : AuthService.formatPhoneForDisplay(phone);
}

String _formatQuantity(double quantity) {
  return quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString();
}

class CreditDashboard extends StatefulWidget {
  const CreditDashboard({
    super.key,
    required this.user,
    required this.translate,
    required this.transactionService,
    required this.notificationService,
    required this.syncService,
  });

  final AppUser user;
  final String Function(String) translate;
  final TransactionService transactionService;
  final NotificationService notificationService;
  final SyncService syncService;

  @override
  State<CreditDashboard> createState() => _CreditDashboardState();
}

class _CreditDashboardState extends State<CreditDashboard> {
  ShopAccount? _shop;
  List<ShopCustomer> _customers = [];
  bool _isLoading = true;
  bool _hasShop = true;
  StreamSubscription<SyncEvent>? _syncSubscription;

  String _localize(String key, String fallback,
      [Map<String, String> args = const {}]) {
    var value = widget.translate(key);
    if (value == key) value = fallback;
    args.forEach((k, v) {
      value = value.replaceAll('{$k}', v);
    });
    return value;
  }

  List<TransactionRecord> get _entries => [
        for (final customer in _customers)
          for (final transaction in customer.transactions) transaction,
      ];

  int get _totalCustomers => _customers.length;

  double get _totalOutstanding => _customers.fold(
        0.0,
        (sum, customer) => sum + customer.outstandingBalance,
      );

  /// Local-only sales currently on the device, shown both as the banner count
  /// and as the retryable rows in the list.
  int get _pendingCount =>
      _entries.where((transaction) => transaction.isLocalOnly).length;

  /// Dashboard figures computed from the same centralized formulas the reports
  /// use, so the two screens can never disagree.
  ShopMetrics get _metrics {
    final customers = _customers;
    final transactions = _entries;
    return computeShopMetrics(
      transactions: transactions,
      payments: [
        for (final customer in customers) ...customer.payments,
      ],
      customers: customers,
      now: DateTime.now(),
      recentLimit: 5,
    );
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _retryAll() async {
    if (!widget.syncService.isOnline) {
      _showSnack(_localize(
        'offlineRetryMessage',
        'You are offline. Reconnect to sync pending sales.',
      ));
      return;
    }
    final result = await widget.syncService.retryAll();
    if (!mounted) return;
    if (result.status == SyncRetryStatus.success) {
      _showSnack(_localize('syncedMessage', 'All sales synced'));
    } else if (result.status == SyncRetryStatus.failed) {
      _showSnack(_localize(
        'syncFailedMessage',
        'Some sales could not be synced. Please try again.',
      ));
    }
  }

  Future<void> _retryTransaction(TransactionRecord entry) async {
    if (!widget.syncService.isOnline) {
      _showSnack(_localize(
        'offlineRetryMessage',
        'You are offline. Reconnect to sync pending sales.',
      ));
      return;
    }
    final result = await widget.syncService.retryTransaction(entry.id);
    if (!mounted) return;
    if (result.status == SyncRetryStatus.success) {
      _showSnack(_localize('syncedMessage', 'Sale synced'));
    } else if (result.status == SyncRetryStatus.failed) {
      _showSnack(_localize(
        'syncFailedMessage',
        'Could not sync this sale. Please try again.',
      ));
    }
  }

  @override
  void initState() {
    super.initState();
    _listenToSync();
    _load();
  }

  @override
  void dispose() {
    _syncSubscription?.cancel();
    super.dispose();
  }

  /// Keeps the dashboard live while sales move through the queue (queued,
  /// syncing, confirmed, or failed) without flashing a loading spinner.
  void _listenToSync() {
    _syncSubscription = widget.syncService.events.listen((event) {
      if (event.kind == SyncEventKind.queued ||
          event.kind == SyncEventKind.syncing ||
          event.kind == SyncEventKind.synced ||
          event.kind == SyncEventKind.syncFailed ||
          event.kind == SyncEventKind.connectivityChanged) {
        _refresh();
      }
    });
  }

  Future<void> _refresh() async {
    if (_shop == null || !mounted) return;
    try {
      final customers =
          await widget.transactionService.fetchCustomers(_shop!.id);
      if (!mounted) return;
      setState(() => _customers = customers);
    } catch (_) {
      // A failed refresh must never disturb the current list.
    }
  }

  Future<void> _load() async {
    final sw = Stopwatch()..start();
    debugPrint('[DUBE_STARTUP] CreditDashboard load start');
    // Show any cached snapshot immediately so the dashboard never sits on a
    // loading spinner when the device is offline (or on a slow connection).
    try {
      final cacheSw = Stopwatch()..start();
      final cachedShopData =
          await SessionCache().read(SessionCache.shopKey(widget.user.id));
      debugPrint('[DUBE_STARTUP] CreditDashboard cached shop read: ${cacheSw.elapsedMilliseconds}ms');
      if (cachedShopData != null && cachedShopData['id'] is String) {
        final cachedShop = ShopAccount(
          id: cachedShopData['id'] as String,
          name: (cachedShopData['name'] as String? ?? '').trim(),
        );
        if (mounted) {
          setState(() {
            _shop = cachedShop;
            _hasShop = true;
            _isLoading = false;
          });
        }
            final cachedCustSw = Stopwatch()..start();
            final cachedCustomers =
                await widget.transactionService.cachedCustomers(cachedShop.id);
            debugPrint('[DUBE_STARTUP] CreditDashboard cached customers: ${cachedCustSw.elapsedMilliseconds}ms');
            if (cachedCustomers != null && mounted) {
              setState(() => _customers = cachedCustomers);
            }
      }
    } catch (_) {
      // Best effort: fall through to the normal network load.
    }

    try {
      final fetchShopSw = Stopwatch()..start();
      final shop = await widget.transactionService.fetchShop(widget.user.id);
      debugPrint('[DUBE_STARTUP] CreditDashboard fetchShop: ${fetchShopSw.elapsedMilliseconds}ms');
      if (shop == null) {
        if (!mounted) return;
        setState(() {
          _shop = null;
          _hasShop = false;
          _isLoading = false;
        });
        return;
      }
      final fetchCustSw = Stopwatch()..start();
      final customers = await widget.transactionService.fetchCustomers(shop.id);
      debugPrint('[DUBE_STARTUP] CreditDashboard fetchCustomers: ${fetchCustSw.elapsedMilliseconds}ms');
      if (!mounted) return;
      setState(() {
        _shop = shop;
        widget.syncService.shopName = shop.name;
        _customers = customers;
        _isLoading = false;
        _hasShop = true;
      });
    } catch (e) {
      debugPrint('[DUBE_STARTUP] CreditDashboard load error: ${e.runtimeType}');
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(_localize(
              'errorGeneric', 'Something went wrong. Please try again.')),
        ));
    }
    debugPrint('[DUBE_STARTUP] CreditDashboard load done: ${sw.elapsedMilliseconds}ms');
  }

  Future<void> _openAddSale() async {
    if (_shop == null) return;
    final saved = await showModalBottomSheet<TransactionRecord>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddSaleSheet(
        translate: widget.translate,
        onSubmit: (name, phone, product, quantity, unitPrice, dueDate, notes) {
          return widget.transactionService.recordCreditSale(
            shopId: _shop!.id,
            customerName: name,
            customerPhone: phone,
            productName: product,
            quantity: quantity,
            unitPrice: unitPrice,
            dueDate: dueDate,
            notes: notes,
          );
        },
      ),
    );
    if (saved != null && mounted) {
      await _refresh();
    }
  }

  Future<void> _openCustomers() async {
    if (_shop == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CustomersScreen(
          shop: _shop!,
          translate: widget.translate,
          transactionService: widget.transactionService,
          notificationService: widget.notificationService,
          syncService: widget.syncService,
        ),
      ),
    );
    if (mounted) _load();
  }

  void _openEntry(TransactionRecord entry) {
    if (_shop == null) return;
    ShopCustomer? customer;
    for (final c in _customers) {
      if (c.transactions.any((t) => t.id == entry.id)) {
        customer = c;
        break;
      }
    }
    if (customer == null) return;
    final matchedCustomer = customer;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CustomerDetailScreen(
          shop: _shop!,
          customer: matchedCustomer,
          translate: widget.translate,
          transactionService: widget.transactionService,
          notificationService: widget.notificationService,
          syncService: widget.syncService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const DashboardSkeleton();
    }

    if (!_hasShop) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.storefront_outlined,
                  size: 56, color: Colors.grey),
              const SizedBox(height: 14),
              Text(
                _localize('noShop', 'No shop linked to this account'),
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              Text(
                _localize(
                    'noShopSubtitle',
                    'Register a new account as a Shopper to create a shop, '
                    'or contact support.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade700),
              ),
            ],
          ),
        ),
      );
    }

    final metrics = _metrics;
    final metricGrid = Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildMetricCard(
                _localize('customers', 'Customers'),
                _totalCustomers.toString(),
                Icons.person,
                onTap: _openCustomers,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricCard(
                _localize('todayCredit', 'Today\'s credit'),
                _formatMoney(metrics.todayCredit),
                Icons.add_card,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _buildMetricCard(
                _localize('todayPayments', 'Today\'s payments'),
                _formatMoney(metrics.todayPayments),
                Icons.payments,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricCard(
                _localize('customersOwing', 'Customers owing'),
                metrics.customersOwing.toString(),
                Icons.person_off_outlined,
                onTap: _openCustomers,
              ),
            ),
          ],
        ),
      ],
    );

    final entriesHeader = Text(
          _localize('recentSales', 'Recent sales'),
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    );
    final entries =
        _entries.isEmpty ? _buildEmptyState() : _buildEntryList();

    final recentPayments = metrics.recentPayments;
    final recentPaymentsHeader = Text(
      _localize('recentPayments', 'Recent payments'),
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    );
    final recentPaymentsSection = recentPayments.isEmpty
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              _localize('noPayments', 'No payments received yet'),
              style: TextStyle(color: Colors.grey.shade600),
            ),
          )
        : Column(
            children: [
              for (final payment in recentPayments)
                _buildPaymentTile(payment),
            ],
          );

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddSale,
        tooltip: _localize('addCustomerCredit', 'Add a credit sale'),
        backgroundColor: const Color(0xFF1E7EDD),
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 700;
          final padding = EdgeInsets.symmetric(
            horizontal: isWide ? 24 : 16,
            vertical: isWide ? 24 : 18,
          );
          final column = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              metricGrid,
              const SizedBox(height: 12),
              Center(
                child: OutlinedButton.icon(
                  onPressed: _openReports,
                  icon: const Icon(Icons.bar_chart),
                  label: Text(_localize('viewReports', 'View reports')),
                ),
              ),
              const SizedBox(height: 16),
              _buildTotalStatCard(),
              if (_pendingCount > 0) ...[
                const SizedBox(height: 16),
                _buildPendingSyncBanner(),
              ],
              const SizedBox(height: 20),
              entriesHeader,
              const SizedBox(height: 10),
              entries,
              const SizedBox(height: 20),
              recentPaymentsHeader,
              const SizedBox(height: 10),
              recentPaymentsSection,
            ],
          );

          return SingleChildScrollView(
            padding: padding,
            child: isWide
                ? Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1100),
                      child: column,
                    ),
                  )
                : column,
          );
        },
      ),
    );
  }

  Widget _buildMetricCard(String label, String value, IconData icon,
      {VoidCallback? onTap}) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Colors.indigo.shade100,
                child: Icon(icon, color: Colors.indigo.shade700),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 8),
                const Icon(Icons.chevron_right, color: Colors.indigo, size: 20),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTotalStatCard() {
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
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.payments_outlined,
                color: Colors.white, size: 30),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _localize('totalCustomersOwe', 'Total customers owe'),
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 6),
                Text(
                  _formatMoney(_totalOutstanding),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 30,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _localize('customersCountSub', '{count} customers',
                      {'count': _totalCustomers.toString()}),
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openReports() {
    final shop = _shop;
    if (shop == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ShopReportsScreen(
          transactionService: widget.transactionService,
          shop: shop,
          translate: widget.translate,
        ),
      ),
    );
  }

  Widget _buildPaymentTile(PaymentRecord payment) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 1,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.green.shade100,
          child: Icon(Icons.payments, color: Colors.green.shade700),
        ),
        title: Text(
          payment.customerName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          _localize('paymentFor', 'Payment · {date}',
              {'date': _formatDate(payment.createdAt)}),
        ),
        trailing: Text(
          _formatMoney(payment.amount),
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.green,
          ),
        ),
      ),
    );
  }

  Widget _buildPendingSyncBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_upload_outlined, color: Colors.orange.shade800),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _localize('waitingToSync', '{count} waiting to sync',
                  {'count': _pendingCount.toString()}),
              style: TextStyle(color: Colors.orange.shade900, fontSize: 13),
            ),
          ),
          TextButton(
            onPressed: _retryAll,
            child: Text(_localize('retryAll', 'Retry all')),
          ),
        ],
      ),
    );
  }

  Widget _buildEntryList() {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _entries.length,
      itemBuilder: (context, index) {
        final entry = _entries[index];
        return _SaleTile(
          transaction: entry,
          onTap: () => _openEntry(entry),
          onRetry: entry.isLocalOnly ? () => _retryTransaction(entry) : null,
          localize: _localize,
        );
      },
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 18),
      decoration: BoxDecoration(
        color: Colors.indigo.shade50,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 52,
            color: Colors.indigo.shade400,
          ),
          const SizedBox(height: 14),
          Text(
            _localize('noSales', 'No sales recorded yet'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            _localize(
              'noSalesSubtitle',
              'Record the first credit sale and it will appear here.',
            ),
            style: TextStyle(color: Colors.grey.shade700),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// A single sale shown in lists (dashboard, search results).
class _SaleTile extends StatelessWidget {
  const _SaleTile({
    required this.transaction,
    required this.onTap,
    required this.localize,
    this.onRetry,
  });

  final TransactionRecord transaction;
  final VoidCallback onTap;
  final String Function(String, String) localize;

  /// Manual retry for device-only sales; null hides the retry button.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Colors.indigo.shade100,
                child: Text(
                  transaction.customerName.isNotEmpty
                      ? transaction.customerName[0].toUpperCase()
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
                            transaction.customerName,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (transaction.isLocalOnly) ...[
                          const SizedBox(width: 8),
                          _SyncStatusChip(
                            status: transaction.syncStatus,
                            localize: localize,
                          ),
                          if (onRetry != null) ...[
                            const SizedBox(width: 4),
                            IconButton(
                              onPressed: onRetry,
                              tooltip: localize('retrySync', 'Retry sync'),
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: Icon(
                                Icons.sync,
                                size: 18,
                                color: Colors.indigo.shade700,
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                    if (transaction.customerPhone.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _displayPhone(transaction.customerPhone),
                        style: TextStyle(
                          color: Colors.indigo.shade700,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    if (transaction.productName.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        transaction.productName,
                        style: TextStyle(color: Colors.grey.shade700),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          localize(
                            'addedOn',
                            'Added {date}',
                          ).replaceAll(
                              '{date}', _formatDate(transaction.createdAt)),
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                        Text(
                          _formatMoney(transaction.totalPrice),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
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
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Live sync-state badge shown on device-only sales.
class _SyncStatusChip extends StatelessWidget {
  const _SyncStatusChip({
    required this.status,
    required this.localize,
  });

  final SyncStatus status;
  final String Function(String, String) localize;

  @override
  Widget build(BuildContext context) {
    final (String key, String fallback, IconData icon, Color color) =
        switch (status) {
      SyncStatus.synced => (
          'syncStatusSynced',
          'Synced',
          Icons.check_circle,
          Colors.green.shade700,
        ),
      SyncStatus.pendingSync => (
          'syncStatusPending',
          'Waiting for internet',
          Icons.cloud_off_outlined,
          Colors.orange.shade800,
        ),
      SyncStatus.syncing => (
          'syncStatusSyncing',
          'Syncing...',
          Icons.sync,
          Colors.indigo.shade700,
        ),
      SyncStatus.syncFailed => (
          'syncStatusFailed',
          'Failed',
          Icons.error_outline,
          Colors.red.shade700,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status == SyncStatus.syncing)
            const SizedBox(
              width: 11,
              height: 11,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            localize(key, fallback),
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({
    super.key,
    required this.shop,
    required this.translate,
    required this.transactionService,
    required this.notificationService,
    required this.syncService,
  });

  final ShopAccount shop;
  final String Function(String) translate;
  final TransactionService transactionService;
  final NotificationService notificationService;
  final SyncService syncService;

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  List<ShopCustomer> _customers = [];
  bool _isLoading = true;
  final Set<String> _deleteArmed = {};

  void _toggleDeleteArmed(ShopCustomer customer) {
    setState(() {
      if (!_deleteArmed.remove(customer.key)) {
        _deleteArmed.add(customer.key);
      }
    });
  }

  String _localize(String key, String fallback,
      [Map<String, String> args = const {}]) {
    var value = widget.translate(key);
    if (value == key) value = fallback;
    args.forEach((k, v) {
      value = value.replaceAll('{$k}', v);
    });
    return value;
  }

  /// Sum of every credit sale across all customers, aggregated from the same
  /// centralized balance used per customer, so "Total Credit" always means
  /// total credit sales everywhere in the app.
  double get _totalCreditSales => _customers.fold(
        0.0,
        (sum, customer) => sum + customer.balance.totalCreditSales,
      );

  int get _dueThisMonth {
    final now = DateTime.now();
    return _customers
        .expand((customer) => customer.transactions)
        .where(
          (t) =>
              !t.isPaid &&
              t.dueDate != null &&
              t.dueDate!.year == now.year &&
              t.dueDate!.month == now.month,
        )
        .length;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final customers =
          await widget.transactionService.fetchCustomers(widget.shop.id);
      if (!mounted) return;
      setState(() {
        _customers = customers;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _openAddSale() async {
    final saved = await showModalBottomSheet<TransactionRecord>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddSaleSheet(
        translate: widget.translate,
        onSubmit: (name, phone, product, quantity, unitPrice, dueDate, notes) {
          return widget.transactionService.recordCreditSale(
            shopId: widget.shop.id,
            customerName: name,
            customerPhone: phone,
            productName: product,
            quantity: quantity,
            unitPrice: unitPrice,
            dueDate: dueDate,
            notes: notes,
          );
        },
      ),
    );
    if (saved != null && mounted) {
      await _load();
    }
  }

  Future<void> _openCustomer(ShopCustomer customer) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CustomerDetailScreen(
          shop: widget.shop,
          customer: customer,
          translate: widget.translate,
          transactionService: widget.transactionService,
          notificationService: widget.notificationService,
          syncService: widget.syncService,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _deleteCustomer(ShopCustomer customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_localize('deleteCustomer', 'Delete customer')),
        content: Text(_localize(
          'deleteCustomerConfirm',
          'Delete this customer and all their credit sales? '
          'This cannot be undone.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_localize('cancel', 'Cancel')),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Colors.red.shade700,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_localize('delete', 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.transactionService.deleteCustomer(customer);
      if (!mounted) return;
      setState(() {
        _deleteArmed.remove(customer.key);
      });
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(_localize('customerDeleted', 'Customer deleted'))),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(_localize('deleteFailed', 'Could not delete'))),
        );
    }
  }

  Widget _statCard(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.indigo.shade50,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: Colors.indigo.shade100,
            child: Icon(icon, color: Colors.indigo.shade700, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(color: Colors.indigo.shade700, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _customerCard(ShopCustomer customer) {
    final deleteArmed = _deleteArmed.contains(customer.key);
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => _openCustomer(customer),
        onLongPress: () => _toggleDeleteArmed(customer),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: Colors.indigo.shade100,
                child: Text(
                  customer.name.isNotEmpty ? customer.name[0].toUpperCase() : '?',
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
                            customer.name,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        if (!customer.hasAccount) _buildUnlinkedChip(),
                      ],
                    ),
                    if (customer.phone.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _displayPhone(customer.phone),
                        style: TextStyle(
                          color: Colors.indigo.shade700,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _localize('salesCount', '{count} sales',
                              {'count': customer.transactionCount.toString()}),
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                        Text(
                          _formatMoney(customer.outstandingBalance),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: customer.outstandingBalance > 0
                                ? Colors.indigo.shade900
                                : Colors.green.shade700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (deleteArmed)
                IconButton(
                  onPressed: () => _deleteCustomer(customer),
                  tooltip: _localize('deleteCustomer', 'Delete customer'),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.delete_outline, color: Colors.red.shade400),
                )
              else
                const Icon(Icons.chevron_right, color: Colors.indigo, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUnlinkedChip() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        _localize('unlinked', 'Unregistered'),
        style: TextStyle(
          color: Colors.orange.shade800,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_localize('customersTitle', 'Customers')),
        centerTitle: false,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _statCard(
                        _localize('customers', 'Customers'),
                        _customers.length.toString(),
                        Icons.person,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _statCard(
                        _localize('totalCredit', 'Total Credit'),
                        _formatMoney(_totalCreditSales),
                        Icons.payments,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _statCard(
                  _localize('dueThisMonth', 'Due this month'),
                  _dueThisMonth.toString(),
                  Icons.event_available,
                ),
                const SizedBox(height: 16),
                if (_customers.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Text(
            _localize('noSales', 'No sales recorded yet'),
                        style: TextStyle(color: Colors.grey.shade700),
                      ),
                    ),
                  )
                else
                  ..._customers.map(_customerCard),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddSale,
        tooltip: _localize('addCustomerCredit', 'Add a credit sale'),
        backgroundColor: const Color(0xFF1E7EDD),
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class AddSaleSheet extends StatefulWidget {
  const AddSaleSheet({
    super.key,
    required this.translate,
    required this.onSubmit,
    this.initialName,
    this.initialPhone,
  });

  final String Function(String) translate;
  final AddSaleCallback onSubmit;
  final String? initialName;
  final String? initialPhone;

  @override
  State<AddSaleSheet> createState() => _AddSaleSheetState();
}

class _AddSaleSheetState extends State<AddSaleSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController =
      TextEditingController(text: widget.initialName ?? '');
  late final _phoneController =
      TextEditingController(text: widget.initialPhone ?? '');
  final _productController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _unitPriceController = TextEditingController();
  final _notesController = TextEditingController();
  DateTime? _selectedDate;
  bool _isSaving = false;
  String? _errorText;

  String _localize(String key, String fallback) {
    final value = widget.translate(key);
    return value == key ? fallback : value;
  }

  double get _quantity => double.tryParse(_quantityController.text.trim()) ?? 0;
  double get _unitPrice =>
      double.tryParse(_unitPriceController.text.trim()) ?? 0;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _productController.dispose();
    _quantityController.dispose();
    _unitPriceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365)),
      helpText: _localize('selectDueDate', 'Select due date'),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      await widget.onSubmit(
        _nameController.text.trim(),
        _phoneController.text.trim(),
        _productController.text.trim(),
        _quantity,
        _unitPrice,
        _selectedDate,
        _notesController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorText = _localize(
            'saveFailed', 'Could not save the sale. Please try again.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final total = _quantity * _unitPrice;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _localize('addCustomerCredit', 'Add a credit sale'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _nameController,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: _localize('customerName', 'Customer name'),
                    prefixIcon: const Icon(Icons.person),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return _localize(
                          'customerNameRequired', 'Enter a customer name');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: _localize('phoneNumber', 'Phone number'),
                    prefixIcon: const Icon(Icons.phone),
                  ),
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.isEmpty) {
                      return _localize('phoneRequired', 'Enter a phone number');
                    }
                    if (!RegExp(r'^\+?\d{7,15}$').hasMatch(trimmed)) {
                      return _localize(
                          'invalidPhone', 'Enter a valid phone number');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _productController,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: _localize('productName', 'Product'),
                    hintText: _localize('itemHint', 'e.g. Sugar, Flour'),
                    prefixIcon: const Icon(Icons.shopping_bag_outlined),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return _localize('itemRequired', 'Enter the product');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _quantityController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: _localize('quantity', 'Quantity'),
                          prefixIcon: const Icon(Icons.numbers),
                        ),
                        validator: (value) {
                          final quantity = double.tryParse(value?.trim() ?? '');
                          if (quantity == null || quantity <= 0) {
                            return _localize(
                                'invalidQuantity', 'Enter a valid quantity');
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _unitPriceController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: _localize('unitPrice', 'Unit price'),
                          prefixIcon: const Icon(Icons.attach_money),
                        ),
                        validator: (value) {
                          final price = double.tryParse(value?.trim() ?? '');
                          if (price == null || price < 0) {
                            return _localize(
                                'invalidAmount', 'Enter a valid price');
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: _selectDate,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _localize('dueDate', 'Due date (optional)'),
                              style: TextStyle(color: Colors.grey.shade700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _selectedDate == null
                                  ? _localize('none', 'None')
                                  : _formatDate(_selectedDate!),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        Icon(Icons.calendar_month,
                            color: Colors.indigo.shade700),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: _localize('notes', 'Notes (optional)'),
                    prefixIcon: const Icon(Icons.notes),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.indigo.shade50,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _localize('totalPrice', 'Total'),
                        style: TextStyle(
                          color: Colors.indigo.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        _formatMoney(total),
                        style: TextStyle(
                          color: Colors.indigo.shade900,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_errorText != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _errorText!,
                    style: TextStyle(color: Colors.red.shade700),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _submit,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_box_outlined),
                  label: Text(_localize('addCredit', 'Add sale')),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CustomerDetailScreen extends StatefulWidget {
  const CustomerDetailScreen({
    super.key,
    required this.shop,
    required this.customer,
    required this.translate,
    required this.transactionService,
    required this.notificationService,
    required this.syncService,
  });

  final ShopAccount shop;
  final ShopCustomer customer;
  final String Function(String) translate;
  final TransactionService transactionService;
  final NotificationService notificationService;
  final SyncService syncService;

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  late ShopCustomer _customer = widget.customer;
  StreamSubscription<SyncEvent>? _syncSubscription;
  LedgerFilter _filter = LedgerFilter.all;

  /// Every sale and payment for this customer, merged into one chronological
  /// timeline (newest first) so the owner sees the full ledger at a glance.
  List<LedgerEntry<TransactionRecord, PaymentRecord>> get _historyEntries =>
      buildLedger(
        credits: _customer.transactions,
        payments: _customer.payments,
        creditDate: (t) => t.createdAt,
        creditAmount: (t) => t.totalPrice,
        paymentDate: (p) => p.createdAt,
        paymentAmount: (p) => p.amount,
        newestFirst: true,
      );

  List<LedgerEntry<TransactionRecord, PaymentRecord>>
      get _visibleHistoryEntries => filterLedger(_historyEntries, _filter);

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
    _syncSubscription = widget.syncService.events.listen((event) {
      if (event.kind == SyncEventKind.queued ||
          event.kind == SyncEventKind.syncing ||
          event.kind == SyncEventKind.synced ||
          event.kind == SyncEventKind.syncFailed) {
        _reload();
      }
    });
  }

  @override
  void dispose() {
    _syncSubscription?.cancel();
    super.dispose();
  }

  Future<void> _callNumber(String phoneNumber) async {
    final uri = Uri(
        scheme: 'tel', path: phoneNumber.replaceAll(' ', ''));
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  /// Re-fetches this customer. Returns false when they no longer exist at the
  /// shop (every sale and payment was deleted), so callers can leave the
  /// screen instead of showing a stale ledger.
  Future<bool> _reload() async {
    final updated = await widget.transactionService
        .fetchCustomer(widget.shop.id, _customer.phone);
    if (updated != null) {
      if (mounted) setState(() => _customer = updated);
      return true;
    }
    return false;
  }

  Future<void> _retryTransaction(TransactionRecord transaction) async {
    if (!widget.syncService.isOnline) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(_localize(
            'offlineRetryMessage',
            'You are offline. Reconnect to sync pending sales.',
          )),
        ));
      return;
    }
    final result = await widget.syncService.retryTransaction(transaction.id);
    if (!mounted) return;
    if (result.status == SyncRetryStatus.success) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(_localize('syncedMessage', 'Sale synced'))),
        );
    } else if (result.status == SyncRetryStatus.failed) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(_localize(
            'syncFailedMessage',
            'Could not sync this sale. Please try again.',
          )),
        ));
    }
  }

  Future<void> _openAddSale() async {
    final saved = await showModalBottomSheet<TransactionRecord>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddSaleSheet(
        translate: widget.translate,
        initialName: _customer.name,
        initialPhone: _customer.phone,
        onSubmit: (name, phone, product, quantity, unitPrice, dueDate, notes) {
          return widget.transactionService.recordCreditSale(
            shopId: widget.shop.id,
            customerName: name,
            customerPhone: phone,
            productName: product,
            quantity: quantity,
            unitPrice: unitPrice,
            dueDate: dueDate,
            notes: notes,
          );
        },
      ),
    );
    if (saved != null && mounted) {
      await _reload();
    }
  }

  Future<void> _openReceivePayment() async {
    final saved = await showModalBottomSheet<PaymentRecord>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ReceivePaymentSheet(
        translate: widget.translate,
        initialName: _customer.name,
        initialPhone: _customer.phone,
        outstandingBalance: _customer.outstandingBalance,
        onSubmit: (name, phone, amount, method, notes) {
          return widget.transactionService.recordPayment(
            shopId: widget.shop.id,
            customerName: name,
            customerPhone: phone,
            amount: amount,
            paymentMethod: method,
            customerId: _customerProfileId,
            notes: notes,
          );
        },
      ),
    );
    if (saved != null && mounted) {
      await _reload();
    }
  }

  /// The Supabase profile id linked to this customer, when they are registered.
  String? get _customerProfileId {
    for (final t in _customer.transactions) {
      if (t.customerId != null) return t.customerId;
    }
    for (final p in _customer.payments) {
      if (p.customerId != null) return p.customerId;
    }
    return null;
  }

  Future<void> _retryPayment(PaymentRecord payment) async {
    if (!widget.syncService.isOnline) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(_localize(
            'offlineRetryMessage',
            'You are offline. Reconnect to sync pending payments.',
          )),
        ));
      return;
    }
    final result = await widget.syncService.retryPayment(payment.id);
    if (!mounted) return;
    if (result.status == SyncRetryStatus.success) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(_localize('paymentSynced', 'Payment synced'))),
        );
    } else if (result.status == SyncRetryStatus.failed) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(_localize(
            'paymentSyncFailed',
            'Could not sync this payment. Please try again.',
          )),
        ));
    }
  }

  Future<void> _openEdit(TransactionRecord transaction) async {
    final saved = await showModalBottomSheet<TransactionRecord>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EditTransactionSheet(
        translate: widget.translate,
        transaction: transaction,
        onSubmit: (product, quantity, unitPrice, dueDate, notes) {
          return widget.transactionService.updateTransaction(
            id: transaction.id,
            productName: product,
            quantity: quantity,
            unitPrice: unitPrice,
            dueDate: dueDate,
            notes: notes,
          );
        },
      ),
    );
    if (saved != null && mounted) {
      await _reload();
    }
  }

  Future<void> _setPaid(TransactionRecord transaction, bool isPaid) async {
    try {
      await widget.transactionService
          .setTransactionPaid(transaction.id, isPaid: isPaid);
      if (isPaid && transaction.customerId != null) {
        widget.notificationService.notifyPaymentReceived(
          customerId: transaction.customerId!,
          shopName: widget.shop.name,
          amount: transaction.totalPrice,
        );
      }
      if (!mounted) return;
      await _reload();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(_localize('saveFailed', 'Could not save'))),
        );
    }
  }

  Future<void> _deleteTransaction(TransactionRecord transaction) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_localize('deleteSale', 'Delete sale')),
        content: Text(_localize(
          'deleteSaleConfirm',
          'Delete this sale permanently? This cannot be undone.',
        )),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_localize('cancel', 'Cancel')),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Colors.red.shade700,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_localize('delete', 'Delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.transactionService.deleteTransaction(transaction.id);
      if (!mounted) return;
      final stillExists = await _reload();
      if (!stillExists && mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(_localize('deleteFailed', 'Could not delete'))),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_localize('customerDetails', 'Customer details')),
        centerTitle: false,
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.extended(
            onPressed: _openReceivePayment,
            tooltip: _localize('receivePayment', 'Receive payment'),
            backgroundColor: Colors.green.shade700,
            foregroundColor: Colors.white,
            icon: const Icon(Icons.payments_outlined),
            label: Text(_localize('receivePayment', 'Receive payment')),
          ),
          const SizedBox(height: 12),
          FloatingActionButton(
            onPressed: _openAddSale,
            tooltip: _localize('addCredit', 'Add sale'),
            backgroundColor: const Color(0xFF1E7EDD),
            foregroundColor: Colors.white,
            child: const Icon(Icons.add),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF0F4C81), Color(0xFF1E7EDD)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const CircleAvatar(
                      radius: 26,
                      backgroundColor: Colors.white24,
                      child: Icon(Icons.person, color: Colors.white),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _customer.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (_customer.phone.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            InkWell(
                              onTap: () => _callNumber(_customer.phone),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.call_outlined,
                                    size: 16,
                                    color: Colors.white70,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    _displayPhone(_customer.phone),
                                    style: const TextStyle(
                                        color: Colors.white70),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!_customer.hasAccount) _buildUnlinkedBadge(),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _StatColumn(
                        label: _localize('totalCredit', 'Total Credit'),
                        value: _formatMoney(_customer.totalSales),
                        valueColor: Colors.white,
                      ),
                    ),
                    Expanded(
                      child: _StatColumn(
                        label: _localize('totalPayments', 'Total payments'),
                        value: _formatMoney(_customer.totalPaid),
                        valueColor: Colors.green.shade300,
                        alignEnd: true,
                      ),
                    ),
                    Expanded(
                      child: _StatColumn(
                        label: _localize('outstanding', 'Outstanding'),
                        value: _formatMoney(_customer.outstandingBalance),
                        valueColor: Colors.amber.shade300,
                        alignEnd: true,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            _localize('history', 'History'),
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: _buildFilterChips(),
          ),
          const SizedBox(height: 12),
          if (_visibleHistoryEntries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Center(
                child: Text(
                  _emptyHistoryText,
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ),
            )
          else
            ..._visibleHistoryEntries.map((entry) {
              return entry.isPayment
                  ? _buildPaymentCard(entry.payment!)
                  : _buildTransactionCard(entry.credit!);
            }),
        ],
      ),
    );
  }

  Widget _buildFilterChips() {
    return SegmentedButton<LedgerFilter>(
      segments: [
        ButtonSegment(
          value: LedgerFilter.all,
          label: Text(_localize('filterAll', 'All')),
        ),
        ButtonSegment(
          value: LedgerFilter.credit,
          label: Text(_localize('filterCredit', 'Credit')),
        ),
        ButtonSegment(
          value: LedgerFilter.payment,
          label: Text(_localize('filterPayments', 'Payments')),
        ),
      ],
      selected: {_filter},
      onSelectionChanged: (selection) {
        setState(() => _filter = selection.first);
      },
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
    );
  }

  String get _emptyHistoryText {
    switch (_filter) {
      case LedgerFilter.all:
        return _localize('noHistory', 'No entries yet');
      case LedgerFilter.credit:
        return _localize('noCredits', 'No sales for this customer yet');
      case LedgerFilter.payment:
        return _localize('noPayments', 'No payments recorded yet');
    }
  }

  Widget _buildUnlinkedBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white24,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        _localize('unlinked', 'Unregistered'),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildTransactionCard(TransactionRecord transaction) {
    final isOverdue = transaction.dueDate != null &&
        !transaction.isPaid &&
        transaction.dueDate!.isBefore(DateTime.now());
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _formatMoney(transaction.totalPrice),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: transaction.isPaid
                              ? Colors.green.shade700
                              : (isOverdue
                                  ? Colors.red.shade700
                                  : Colors.indigo.shade900),
                          decoration: transaction.isPaid
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if (transaction.isLocalOnly) ...[
                        const SizedBox(height: 6),
                        _SyncStatusChip(
                          status: transaction.syncStatus,
                          localize: _localize,
                        ),
                      ],
                    ],
                  ),
                ),
                Row(
                  children: [
                    if (transaction.isLocalOnly)
                      IconButton(
                        onPressed: () => _retryTransaction(transaction),
                        tooltip: _localize('retrySync', 'Retry sync'),
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.sync,
                          color: Colors.indigo.shade700,
                        ),
                      ),
                    IconButton(
                      onPressed: transaction.isLocalOnly
                          ? null
                          : () => _openEdit(transaction),
                      tooltip: _localize('edit', 'Edit'),
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      onPressed: transaction.isLocalOnly
                          ? null
                          : () => _setPaid(transaction, !transaction.isPaid),
                      tooltip: _localize(
                        transaction.isPaid ? 'markUnpaid' : 'markAsPaid',
                        transaction.isPaid ? 'Mark unpaid' : 'Mark as paid',
                      ),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        transaction.isPaid
                            ? Icons.undo
                            : Icons.check_circle_outline,
                        color: transaction.isPaid
                            ? Colors.orange.shade800
                            : Colors.green.shade700,
                      ),
                    ),
                    IconButton(
                      onPressed: () => _deleteTransaction(transaction),
                      tooltip: _localize('deleteSale', 'Delete sale'),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.delete_outline,
                        color: Colors.red.shade400,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            if (transaction.productName.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.shopping_bag_outlined,
                    size: 16,
                    color: Colors.indigo.shade600,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      transaction.productName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Text(
              _localize('saleLine', '{qty} x {price}', {
                'qty': _formatQuantity(transaction.quantity),
                'price': _formatMoney(transaction.unitPrice),
              }),
              style: TextStyle(color: Colors.grey.shade700),
            ),
            if (transaction.dueDate != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.event,
                    size: 16,
                    color: isOverdue
                        ? Colors.red.shade700
                        : Colors.grey.shade600,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _localize('dueDate', 'Due date'),
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _formatDate(transaction.dueDate!),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ],
            if (transaction.notes != null && transaction.notes!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                transaction.notes!,
                style: TextStyle(
                    color: Colors.grey.shade700, fontStyle: FontStyle.italic),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.schedule,
                  size: 16,
                  color: Colors.grey.shade600,
                ),
                const SizedBox(width: 6),
                Text(
                  _localize('addedOn', 'Added on {date}',
                      {'date': _formatDateTime(transaction.createdAt)}),
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentCard(PaymentRecord payment) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.green.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _formatMoney(payment.amount),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: Colors.green.shade700,
                        ),
                      ),
                      if (payment.isLocalOnly) ...[
                        const SizedBox(height: 6),
                        _SyncStatusChip(
                          status: payment.syncStatus,
                          localize: _localize,
                        ),
                      ],
                    ],
                  ),
                ),
                if (payment.isLocalOnly)
                  IconButton(
                    onPressed: () => _retryPayment(payment),
                    tooltip: _localize('retrySync', 'Retry sync'),
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.sync, color: Colors.indigo.shade700),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  payment.paymentMethod == PaymentMethod.cash
                      ? Icons.payments_outlined
                      : Icons.swap_horiz,
                  size: 16,
                  color: Colors.green.shade800,
                ),
                const SizedBox(width: 6),
                Text(
                  _localize(
                    payment.paymentMethod == PaymentMethod.cash
                        ? 'cash'
                        : 'other',
                    payment.paymentMethod == PaymentMethod.cash
                        ? 'Cash'
                        : 'Other',
                  ),
                  style: TextStyle(
                    color: Colors.green.shade800,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  Icons.schedule,
                  size: 16,
                  color: Colors.grey.shade600,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _formatDateTime(payment.createdAt),
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                ),
              ],
            ),
            if (payment.notes != null && payment.notes!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                payment.notes!,
                style: TextStyle(
                  color: Colors.grey.shade700,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A single stat shown in the customer header (total credit, total payments,
/// outstanding).
class _StatColumn extends StatelessWidget {
  const _StatColumn({
    required this.label,
    required this.value,
    this.valueColor,
    this.alignEnd = false,
  });

  final String label;
  final String value;
  final Color? valueColor;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70),
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: valueColor ?? Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class EditTransactionSheet extends StatefulWidget {
  const EditTransactionSheet({
    super.key,
    required this.translate,
    required this.transaction,
    required this.onSubmit,
  });

  final String Function(String) translate;
  final TransactionRecord transaction;
  final EditTransactionCallback onSubmit;

  @override
  State<EditTransactionSheet> createState() => _EditTransactionSheetState();
}

class _EditTransactionSheetState extends State<EditTransactionSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _productController =
      TextEditingController(text: widget.transaction.productName);
  late final _quantityController =
      TextEditingController(text: _formatQuantity(widget.transaction.quantity));
  late final _unitPriceController =
      TextEditingController(text: widget.transaction.unitPrice.toString());
  late final _notesController =
      TextEditingController(text: widget.transaction.notes ?? '');
  late DateTime? _selectedDate = widget.transaction.dueDate;
  bool _isSaving = false;
  String? _errorText;

  String _localize(String key, String fallback) {
    final value = widget.translate(key);
    return value == key ? fallback : value;
  }

  double get _quantity => double.tryParse(_quantityController.text.trim()) ?? 0;
  double get _unitPrice =>
      double.tryParse(_unitPriceController.text.trim()) ?? 0;

  @override
  void dispose() {
    _productController.dispose();
    _quantityController.dispose();
    _unitPriceController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365)),
      helpText: _localize('selectDueDate', 'Select due date'),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSaving = true;
      _errorText = null;
    });
    try {
      await widget.onSubmit(
        _productController.text.trim(),
        _quantity,
        _unitPrice,
        _selectedDate,
        _notesController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorText = _localize(
            'saveFailed', 'Could not save the sale. Please try again.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final total = _quantity * _unitPrice;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _localize('editTransaction', 'Edit sale'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _productController,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: _localize('productName', 'Product'),
                    prefixIcon: const Icon(Icons.shopping_bag_outlined),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return _localize('itemRequired', 'Enter the product');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _quantityController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: _localize('quantity', 'Quantity'),
                          prefixIcon: const Icon(Icons.numbers),
                        ),
                        validator: (value) {
                          final quantity = double.tryParse(value?.trim() ?? '');
                          if (quantity == null || quantity <= 0) {
                            return _localize(
                                'invalidQuantity', 'Enter a valid quantity');
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _unitPriceController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.next,
                        decoration: InputDecoration(
                          labelText: _localize('unitPrice', 'Unit price'),
                          prefixIcon: const Icon(Icons.attach_money),
                        ),
                        validator: (value) {
                          final price = double.tryParse(value?.trim() ?? '');
                          if (price == null || price < 0) {
                            return _localize(
                                'invalidAmount', 'Enter a valid price');
                          }
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: _selectDate,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _localize('dueDate', 'Due date (optional)'),
                              style: TextStyle(color: Colors.grey.shade700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _selectedDate == null
                                  ? _localize('none', 'None')
                                  : _formatDate(_selectedDate!),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        Icon(Icons.calendar_month,
                            color: Colors.indigo.shade700),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: _localize('notes', 'Notes (optional)'),
                    prefixIcon: const Icon(Icons.notes),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.indigo.shade50,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _localize('totalPrice', 'Total'),
                        style: TextStyle(
                          color: Colors.indigo.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        _formatMoney(total),
                        style: TextStyle(
                          color: Colors.indigo.shade900,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_errorText != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _errorText!,
                    style: TextStyle(color: Colors.red.shade700),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _submit,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(_localize('save', 'Save')),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CustomerSearchScreen extends StatefulWidget {
  const CustomerSearchScreen({
    super.key,
    required this.transactionService,
    required this.userId,
    required this.translate,
    required this.notificationService,
    required this.syncService,
  });

  final TransactionService transactionService;
  final String userId;
  final String Function(String) translate;
  final NotificationService notificationService;
  final SyncService syncService;

  @override
  State<CustomerSearchScreen> createState() => _CustomerSearchScreenState();
}

class _CustomerSearchScreenState extends State<CustomerSearchScreen> {
  List<ShopCustomer> _customers = [];
  ShopAccount? _shop;
  bool _isLoading = true;
  String _query = '';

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
  }

  Future<void> _load() async {
    try {
      final shop =
          await widget.transactionService.fetchShop(widget.userId);
      if (shop == null) {
        if (mounted) setState(() => _isLoading = false);
        return;
      }
      final customers =
          await widget.transactionService.fetchCustomers(shop.id);
      if (mounted) {
        setState(() {
          _shop = shop;
          _customers = customers;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<ShopCustomer> get _results {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _customers;
    return _customers
        .where(
          (customer) =>
              customer.name.toLowerCase().contains(query) ||
              AuthService.normalizePhone(customer.phone).contains(query),
        )
        .toList();
  }

  void _openCustomer(ShopCustomer customer) {
    if (_shop == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CustomerDetailScreen(
          shop: _shop!,
          customer: customer,
          translate: widget.translate,
          transactionService: widget.transactionService,
          notificationService: widget.notificationService,
          syncService: widget.syncService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: TextField(
          autofocus: true,
          onChanged: (value) => setState(() => _query = value),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: _localize(
                'searchHint', 'Search customers by name or phone'),
            border: InputBorder.none,
            icon: const Icon(Icons.search),
          ),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : results.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.person_search_outlined,
                          size: 56,
                          color: Colors.indigo.shade400,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          _query.trim().isEmpty
                              ? _localize(
                                  'noSales', 'No sales recorded yet')
                              : _localize(
                                  'noResults', 'No customers found'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    final customer = results[index];
                    return Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 2,
                      margin: const EdgeInsets.only(bottom: 12),
                      child: InkWell(
                        onTap: () => _openCustomer(customer),
                        borderRadius: BorderRadius.circular(16),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: Colors.indigo.shade100,
                                child: Text(
                                  customer.name.isNotEmpty
                                      ? customer.name[0].toUpperCase()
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
                                    Text(
                                      customer.name,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    if (customer.phone.isNotEmpty) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        _displayPhone(customer.phone),
                                        style: TextStyle(
                                          color: Colors.indigo.shade700,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          _localize(
                                              'salesCount', '{count} sales',
                                              {
                                                'count': customer
                                                    .transactionCount
                                                    .toString()
                                              }),
                                          style: TextStyle(
                                            color: Colors.grey.shade700,
                                          ),
                                        ),
                        Text(
                          _formatMoney(customer.outstandingBalance),
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: Colors.indigo.shade900,
                          ),
                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.chevron_right,
                                  color: Colors.indigo, size: 20),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

/// Bottom sheet for recording a payment against a customer's balance.
class ReceivePaymentSheet extends StatefulWidget {
  const ReceivePaymentSheet({
    super.key,
    required this.translate,
    required this.onSubmit,
    required this.outstandingBalance,
    this.initialName,
    this.initialPhone,
  });

  final String Function(String) translate;
  final ReceivePaymentCallback onSubmit;
  final double outstandingBalance;
  final String? initialName;
  final String? initialPhone;

  @override
  State<ReceivePaymentSheet> createState() => _ReceivePaymentSheetState();
}

class _ReceivePaymentSheetState extends State<ReceivePaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController =
      TextEditingController(text: widget.initialName ?? '');
  late final _phoneController =
      TextEditingController(text: widget.initialPhone ?? '');
  final _amountController = TextEditingController();
  final _notesController = TextEditingController();
  PaymentMethod _method = PaymentMethod.cash;
  bool _isSaving = false;
  String? _errorText;

  String _localize(String key, String fallback) {
    final value = widget.translate(key);
    return value == key ? fallback : value;
  }

  double get _amount => double.tryParse(_amountController.text.trim()) ?? 0;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      await widget.onSubmit(
        _nameController.text.trim(),
        _phoneController.text.trim(),
        _amount,
        _method,
        _notesController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorText =
            _localize('saveFailed', 'Could not record the payment. Try again.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _localize('receivePayment', 'Receive payment'),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Icon(
                      Icons.payments_outlined,
                      color: Colors.green.shade700,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _localize('outstanding', 'Outstanding'),
                        style: TextStyle(
                          color: Colors.green.shade800,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        _formatMoney(widget.outstandingBalance),
                        style: TextStyle(
                          color: Colors.green.shade900,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _nameController,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: _localize('customerName', 'Customer name'),
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return _localize(
                          'enterName', 'Enter the customer name');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _phoneController,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: _localize('phone', 'Phone number'),
                    prefixIcon: const Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _amountController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: _localize('paymentAmount', 'Amount'),
                    prefixIcon: const Icon(Icons.attach_money),
                  ),
                  validator: (value) {
                    final amount = double.tryParse(value?.trim() ?? '');
                    if (amount == null || amount <= 0) {
                      return _localize(
                          'invalidAmount', 'Enter a valid amount');
                    }
                    if (amount > widget.outstandingBalance) {
                      return _localize(
                        'paymentExceedsOutstanding',
                        'Payment cannot exceed the outstanding balance',
                      );
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _methodChip(
                        PaymentMethod.cash,
                        _localize('cash', 'Cash'),
                        Icons.payments_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _methodChip(
                        PaymentMethod.other,
                        _localize('other', 'Other'),
                        Icons.swap_horiz,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: _localize('notes', 'Notes (optional)'),
                    prefixIcon: const Icon(Icons.notes),
                  ),
                ),
                if (_errorText != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _errorText!,
                    style: TextStyle(color: Colors.red.shade700),
                    textAlign: TextAlign.center,
                  ),
                ],
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: _isSaving ? null : _submit,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_circle_outline),
                  label: Text(_localize('recordPayment', 'Record payment')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green.shade700,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _methodChip(
    PaymentMethod method,
    String label,
    IconData icon,
  ) {
    final selected = _method == method;
    return InkWell(
      onTap: () => setState(() => _method = method),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? Colors.green.shade100 : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? Colors.green.shade700 : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 20,
              color: selected ? Colors.green.shade800 : Colors.grey.shade700,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: selected ? Colors.green.shade900 : Colors.grey.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
