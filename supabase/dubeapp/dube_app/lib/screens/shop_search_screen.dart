import 'dart:async';

import 'package:flutter/material.dart';

import '../services/notification_service.dart';
import '../services/sync_service.dart';
import '../services/transaction_service.dart';
import 'credit_dashboard.dart';

/// Server-side search across a shop's customers, products, and transactions.
///
/// Every query is scoped to the owner's [ShopAccount.id] (also enforced by
/// RLS), and only matching rows are downloaded — never the whole shop — so the
/// screen stays responsive even on shops with very large datasets. Typing is
/// debounced (see [debounceDuration]) so a burst of keystrokes produces a
/// single network request, and stale responses are discarded.
class ShopSearchScreen extends StatefulWidget {
  const ShopSearchScreen({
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

  /// Delay after the last keystroke before a search is issued.
  static const debounceDuration = Duration(milliseconds: 350);

  @override
  State<ShopSearchScreen> createState() => _ShopSearchScreenState();
}

enum _SearchTab { customers, products, transactions }

class _ShopSearchScreenState extends State<ShopSearchScreen> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  ShopAccount? _shop;
  _SearchTab _tab = _SearchTab.customers;
  bool _isLoading = false;
  bool _hasSearched = false;
  bool _failed = false;
  int _requestSeq = 0;

  List<CustomerMatch> _customers = const [];
  List<String> _products = const [];
  List<TransactionRecord> _transactions = const [];

  DateTime? _dateFrom;
  DateTime? _dateTo;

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
    _loadShop();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadShop() async {
    try {
      final shop = await widget.transactionService.fetchShop(widget.userId);
      if (mounted) _shop = shop;
    } catch (_) {
      // Search simply won't run without the shop; the UI shows a hint.
    }
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _hasSearched = false;
        _isLoading = false;
        _failed = false;
        _customers = const [];
        _products = const [];
        _transactions = const [];
      });
      return;
    }
    _debounce = Timer(ShopSearchScreen.debounceDuration, () {
      _runSearch(trimmed);
    });
  }

  void _clear() {
    _controller.clear();
    _onQueryChanged('');
  }

  Future<void> _runSearch(String query) async {
    final shop = _shop;
    if (shop == null) {
      await _loadShop();
      if (!mounted) return;
      if (_shop == null) return;
    }
    final seq = ++_requestSeq;
    setState(() {
      _isLoading = true;
      _failed = false;
    });
    try {
      final shopId = _shop!.id;
      final results = await Future.wait([
        widget.transactionService.searchCustomers(shopId, query),
        widget.transactionService.searchProducts(shopId, query),
        widget.transactionService.searchTransactions(
          shopId,
          query,
          dateFrom: _dateFrom,
          dateTo: _dateTo,
        ),
      ]);
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _customers = results[0] as List<CustomerMatch>;
        _products = results[1] as List<String>;
        _transactions = results[2] as List<TransactionRecord>;
        _isLoading = false;
        _hasSearched = true;
      });
    } catch (_) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _isLoading = false;
        _failed = true;
        _hasSearched = true;
      });
    }
  }

  Future<void> _pickFromDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateFrom ?? now.subtract(const Duration(days: 7)),
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    if (picked == null) return;
    setState(() => _dateFrom = picked);
    _reSearch();
  }

  Future<void> _pickToDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateTo ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    if (picked == null) return;
    setState(() => _dateTo = picked);
    _reSearch();
  }

  void _reSearch() {
    final query = _controller.text.trim();
    if (query.isEmpty) return;
    _debounce?.cancel();
    _debounce = Timer(ShopSearchScreen.debounceDuration, () {
      _runSearch(query);
    });
  }

  Future<void> _openCustomer(CustomerMatch match) async {
    final shop = _shop;
    if (shop == null || match.phone.isEmpty) return;
    try {
      final customer =
          await widget.transactionService.fetchCustomerByPhone(shop.id, match.phone);
      if (!mounted) return;
      if (customer == null) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                _localize('customerNotFound', 'Customer not found.'),
              ),
            ),
          );
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CustomerDetailScreen(
            shop: shop,
            customer: customer,
            translate: widget.translate,
            transactionService: widget.transactionService,
            notificationService: widget.notificationService,
            syncService: widget.syncService,
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              _localize('customerNotFound', 'Customer not found.'),
            ),
          ),
        );
    }
  }

  String _formatMoney(double amount) => '\$${amount.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_localize('search', 'Search')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              onSubmitted: (value) {
                _debounce?.cancel();
                final trimmed = value.trim();
                if (trimmed.isNotEmpty) _runSearch(trimmed);
              },
              onChanged: _onQueryChanged,
              decoration: InputDecoration(
                hintText: _localize(
                  'searchCustomersHint',
                  'Search customers, products, or sales',
                ),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: _localize('clear', 'Clear'),
                        onPressed: _clear,
                      ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SegmentedButton<_SearchTab>(
              segments: [
                ButtonSegment(
                  value: _SearchTab.customers,
                  icon: const Icon(Icons.people_outline),
                  label: Text(_localize('customers', 'Customers')),
                ),
                ButtonSegment(
                  value: _SearchTab.products,
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: Text(_localize('products', 'Products')),
                ),
                ButtonSegment(
                  value: _SearchTab.transactions,
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text(_localize('transactions', 'Transactions')),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (selection) =>
                  setState(() => _tab = selection.first),
            ),
          ),
          if (_tab == _SearchTab.transactions)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: _pickFromDate,
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text(
                      _dateFrom == null
                          ? _localize('fromDate', 'From')
                          : _formatDateOnly(_dateFrom!),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: _pickToDate,
                    icon: const Icon(Icons.calendar_today_outlined, size: 16),
                    label: Text(
                      _dateTo == null
                          ? _localize('toDate', 'To')
                          : _formatDateOnly(_dateTo!),
                    ),
                  ),
                  if (_dateFrom != null || _dateTo != null)
                    IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      tooltip: _localize('clearDate', 'Clear dates'),
                      onPressed: () {
                        setState(() {
                          _dateFrom = null;
                          _dateTo = null;
                        });
                        _reSearch();
                      },
                    ),
                  const Spacer(),
                  Text(
                    _localize('results', 'Results'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          if (_isLoading) const LinearProgressIndicator(minHeight: 2),
          Expanded(child: _buildResults()),
        ],
      ),
    );
  }

  String _formatDateOnly(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  Widget _buildResults() {
    if (!_hasSearched && !_isLoading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search, size: 48, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(
                _localize(
                  'searchCustomersHint',
                  'Search customers, products, or sales',
                ),
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      );
    }
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_localize('searchFailed', 'Search failed. Try again.')),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => _reSearch(),
                child: Text(_localize('retry', 'Retry')),
              ),
            ],
          ),
        ),
      );
    }
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final list = switch (_tab) {
      _SearchTab.customers => _buildCustomerList(),
      _SearchTab.products => _buildProductList(),
      _SearchTab.transactions => _buildTransactionList(),
    };
    if (list == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            _localize('noSearchResults', 'No results found'),
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ),
      );
    }
    return list;
  }

  Widget? _buildCustomerList() {
    if (_customers.isEmpty) return null;
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: _customers.length,
      itemBuilder: (context, index) {
        final match = _customers[index];
        return ListTile(
          leading: CircleAvatar(
            child: Text(
              match.name.isNotEmpty ? match.name[0].toUpperCase() : '?',
            ),
          ),
          title: Text(match.name),
          subtitle: Text(
            _localize(
              'matchedSales',
              '{count} matching sales',
              {'count': '${match.matchedSales}'},
            ),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _openCustomer(match),
        );
      },
    );
  }

  Widget? _buildProductList() {
    if (_products.isEmpty) return null;
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: _products.length,
      itemBuilder: (context, index) {
        final product = _products[index];
        return ListTile(
          leading: const Icon(Icons.inventory_2_outlined),
          title: Text(product),
          onTap: () {
            _controller.text = product;
            _controller.selection =
                TextSelection.collapsed(offset: product.length);
            _onQueryChanged(product);
          },
        );
      },
    );
  }

  Widget? _buildTransactionList() {
    if (_transactions.isEmpty) return null;
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: _transactions.length,
      itemBuilder: (context, index) {
        final txn = _transactions[index];
        return ListTile(
          leading: CircleAvatar(
            child: Text(
              txn.customerName.isNotEmpty
                  ? txn.customerName[0].toUpperCase()
                  : '?',
            ),
          ),
          title: Text(txn.customerName),
          subtitle: Text(
            '${txn.productName} · ${_formatDateOnly(txn.createdAt)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Text(
            _formatMoney(txn.totalPrice),
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        );
      },
    );
  }
}
