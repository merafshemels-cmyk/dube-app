import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/dube_locale.dart';
import '../../scope/dube_scope.dart';
import '../../services/transaction_service.dart';
import '../../theme/dube_formats.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_skeleton.dart';
import '../../widgets/dube_widgets.dart';
import 'customer_details_screen.dart';
import 'give_credit_screen.dart';

/// Shopkeeper's customer register: searchable list grouped by phone, with the
/// outstanding balance shown on every row.
class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key, required this.shop});

  final ShopAccount shop;

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  bool _loading = true;
  String? _error;
  List<ShopCustomer> _customers = const [];
  String _query = '';

  bool _initialized = false;
  StreamSubscription<void>? _dataSubscription;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _dataSubscription = DubeScope.of(context).transactionService.updates
        .listen((_) => _load(quiet: true), onError: (_) {});
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _dataSubscription?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final service = DubeScope.of(context).transactionService;

    try {
      final customers = await service.fetchCustomers(widget.shop.id);
      if (!mounted) return;
      setState(() {
        _customers = customers;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'couldntLoadCustomers';
      });
    }
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = value.trim().toLowerCase());
    });
  }

  List<ShopCustomer> get _filtered {
    if (_query.isEmpty) return _customers;
    return _customers.where((c) {
      final name = c.name.toLowerCase();
      final phone = c.phone.toLowerCase();
      return name.contains(_query) || phone.contains(_query);
    }).toList();
  }

  Future<void> _openGiveCredit() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GiveCreditScreen(shop: widget.shop),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openCustomer(ShopCustomer customer) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            CustomerDetailsScreen(customer: customer, shop: widget.shop),
      ),
    );
    if (changed == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    return Scaffold(
      backgroundColor: DubeColors.canvas,
      appBar: AppBar(title: Text(s.tr('customersTitle'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openGiveCredit,
        backgroundColor: DubeColors.blue,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_card_rounded),
        label: Text(
          s.tr('giveCredit'),
          style: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              DubeSpace.s16, DubeSpace.s8, DubeSpace.s16, DubeSpace.s12,
            ),
            child: DubeSearchField(
              controller: _search,
              hint: s.tr('searchCustomers'),
              onChanged: _onQueryChanged,
            ),
          ),
          Expanded(child: _body()),
        ],
      ),
    );
  }

  Widget _body() {
    final s = DubeLocaleScope.stringsOf(context);
    if (_loading) return const CustomerListSkeleton();
    if (_error != null) {
      return DubeErrorState(message: s.tr(_error!), onRetry: _load);
    }
    final customers = _filtered;
    final faces = <String>{};
    final deduped = <ShopCustomer>[];
    for (final c in customers) {
      final key = c.phone.isNotEmpty ? c.phone : c.name.toLowerCase();
      if (faces.add(key)) deduped.add(c);
    }

    if (deduped.isEmpty) {
      if (_query.isNotEmpty) {
        return DubeEmptyState(
          icon: Icons.search_off_rounded,
          title: s.tr('noMatches'),
          message: s
              .tr('noMatchesQuery')
              .replaceAll('{query}', _query),
        );
      }
      return DubeEmptyState(
        icon: Icons.people_outline_rounded,
        title: s.tr('noCustomersYet'),
        message: s.tr('noCustomersMessage'),
        actionLabel: s.tr('giveCredit'),
        onAction: _openGiveCredit,
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(
          DubeSpace.s16, DubeSpace.s4, DubeSpace.s16, DubeSpace.s48,
        ),
        itemCount: deduped.length,
        itemBuilder: (context, index) {
          final customer = deduped[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: DubeSpace.s10),
            child: DubeCustomerTile(
              name: customer.name,
              phone: customer.phone.isEmpty
                  ? s.tr('noPhone')
                  : DubeFormat.phone(customer.phone),
              balance: customer.outstandingBalance,
              onTap: () => _openCustomer(customer),
              trailing: DubeSyncTag(
                localOnly: customer.transactions
                        .any((t) => t.isLocalOnly) ||
                    customer.payments.any((p) => p.isLocalOnly),
              ),
            ),
          );
        },
      ),
    );
  }
}