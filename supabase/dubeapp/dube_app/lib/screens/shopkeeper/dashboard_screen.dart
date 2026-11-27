import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/dube_locale.dart';
import '../../l10n/dube_strings.dart';
import '../../models/shop_metrics.dart';
import '../../scope/dube_scope.dart';
import '../../services/sync_service.dart';
import '../../services/transaction_service.dart';
import '../../theme/dube_breakpoints.dart';
import '../../theme/dube_formats.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_desktop_header.dart';
import '../../widgets/dube_language_toggle.dart';
import '../../widgets/dube_widgets.dart';
import '../notifications_screen.dart';
import 'customer_details_screen.dart';
import 'customers_screen.dart';
import 'give_credit_screen.dart';
import 'record_payment_screen.dart';

/// Shopkeeper home: hero header with balance card and quick actions, then the
/// customers-owing and recent-activity feeds. Mirrors the reference phone.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.shop,
    this.layout,
    this.onOpenProfile,
    this.onOpenCustomersTab,
    this.onLogout,
  });

  final ShopAccount shop;

  /// Supplied by the shell so the dashboard and the navigation chrome always
  /// agree on the active mode. When omitted (for example in isolated tests)
  /// the mode is inferred from the available width.
  final DubeLayout? layout;

  /// Desktop-only shortcuts wired to the shell's existing routes.
  final VoidCallback? onOpenProfile;
  final VoidCallback? onOpenCustomersTab;
  final VoidCallback? onLogout;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<TransactionRecord> _transactions = const [];
  List<PaymentRecord> _payments = const [];
  List<ShopCustomer> _customers = const [];
  bool _loading = true;
  String? _error;
  bool _online = true;
  int _pendingCount = 0;
  bool _hideAmounts = false;
  Timer? _refreshTimer;
  StreamSubscription<SyncEvent>? _syncSubscription;
  StreamSubscription<dynamic>? _notificationSubscription;
  StreamSubscription<void>? _dataSubscription;

  String _amount(double value) =>
      _hideAmounts ? '•••••' : DubeFormat.money(value);

  String _amountPlain(double value) =>
      _hideAmounts ? '•••••' : DubeFormat.money(value).replaceFirst('ETB ', '');

  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) _load(quiet: true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final scope = DubeScope.of(context);
    _online = scope.syncService.isOnline;
    _listen(scope);
    _load();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _syncSubscription?.cancel();
    _notificationSubscription?.cancel();
    _dataSubscription?.cancel();
    super.dispose();
  }

  void _listen(DubeScope scope) {
    final sync = scope.syncService;
    _syncSubscription = sync.events.listen((event) {
      if (!mounted) return;
      if (event.kind == SyncEventKind.connectivityChanged) {
        setState(() => _online = sync.isOnline);
      }
      if (event.kind == SyncEventKind.queued ||
          event.kind == SyncEventKind.syncing ||
          event.kind == SyncEventKind.synced ||
          event.kind == SyncEventKind.syncFailed) {
        _load(quiet: true);
      }
    }, onError: (_) {});
    final notifications = scope.notificationService;
    _notificationSubscription =
        notifications.events.listen((_) => _load(quiet: true),
            onError: (_) {});
    // Background refreshes swap in fresh cached data without blocking paint.
    _dataSubscription = scope.transactionService.updates.listen((_) {
      if (mounted) _load(quiet: true);
    }, onError: (_) {});
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final scope = DubeScope.of(context);
    final service = scope.transactionService;

    try {
      final customers = await service.fetchCustomers(widget.shop.id);
      final payments = await service.fetchPayments(widget.shop.id);
      final pending =
          await scope.syncService.pendingCount();
      if (!mounted) return;
      setState(() {
        _customers = customers;
        _transactions = [
          for (final c in customers) ...c.transactions,
        ];
        _payments = payments;
        _pendingCount = pending;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!quiet) {
          _error = 'couldntLoadDashboard';
        }
      });
    }
  }

  Future<void> _openGiveCredit() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GiveCreditScreen(shop: widget.shop),
      ),
    );
    if (mounted) _load(quiet: true);
  }

  Future<void> _openRecordPayment() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RecordPaymentScreen(shop: widget.shop),
      ),
    );
    if (mounted) _load(quiet: true);
  }

  void _openNotifications() {
    final s = DubeLocaleScope.stringsOf(context);
    final scope = DubeScope.of(context);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(
          user: scope.user!,
          translate: s.tr,
          notificationService: scope.notificationService,
        ),
      ),
    );
  }

  void _openCustomers() {
    final callback = widget.onOpenCustomersTab;
    if (callback != null) {
      callback();
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CustomersScreen(shop: widget.shop),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final layout =
        widget.layout ?? dubeLayoutForWidth(MediaQuery.sizeOf(context).width);
    if (layout != DubeLayout.mobile) {
      return _buildWide(context, layout);
    }
    return _buildMobile(context);
  }

  /// Existing phone dashboard. Kept intentionally separate so mobile stays
  /// byte-for-byte the same experience it was before the responsive work.
  Widget _buildMobile(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    final metrics = _metrics();
    final owingCustomers =
        _customers.where((c) => c.outstandingBalance > 0.01).toList()
          ..sort((a, b) => b.outstandingBalance.compareTo(a.outstandingBalance));
    final activity = _activityFeed();

    return Container(
      color: DubeColors.canvas,
      child: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: _hero(context, metrics),
            ),
            if (!_online || _pendingCount > 0)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    DubeSpace.s16, DubeSpace.s12, DubeSpace.s16, 0,
                  ),
                  child: DubeOfflineBanner(
                    online: _online,
                    pendingCount: _pendingCount,
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  DubeSpace.s16, DubeSpace.s24, DubeSpace.s16, DubeSpace.s12,
                ),
                child: DubeSectionHeader(
                  title: s.tr('customersOwing'),
                  action: s.tr('viewAll'),
                  onAction: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => CustomersScreen(shop: widget.shop),
                    ),
                  ),
                ),
              ),
            ),
            ..._customerSlivers(owingCustomers),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  DubeSpace.s16, DubeSpace.s24, DubeSpace.s16, DubeSpace.s12,
                ),
                child: DubeSectionHeader(title: s.tr('recentActivity')),
              ),
            ),
            ..._activitySlivers(activity),
            const SliverToBoxAdapter(child: SizedBox(height: DubeSpace.s32)),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Tablet / desktop dashboard
  //
  // Uses exactly the same loaded data and metrics as the mobile view; only the
  // presentation changes. Everything is width-aware so the layout works from a
  // 1024px window up to large monitors without horizontal scrolling.
  // ---------------------------------------------------------------------------

  Widget _buildWide(BuildContext context, DubeLayout layout) {
    final s = DubeLocaleScope.stringsOf(context);
    final user = DubeScope.of(context).user;
    final metrics = _metrics();
    final owingCustomers =
        _customers.where((c) => c.outstandingBalance > 0.01).toList()
          ..sort((a, b) => b.outstandingBalance.compareTo(a.outstandingBalance));
    final activity = _activityFeed();

    return Container(
      color: DubeColors.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DubeDesktopHeader(
            userName: user?.fullName ?? '',
            shopName: widget.shop.name,
            onNotifications: _openNotifications,
            onProfile: widget.onOpenProfile ?? () {},
            onLogout: widget.onLogout ?? () {},
          ),
          // A single continuous navy band groups the header, figures and
          // actions. Everything below sits on the light canvas, which gives the
          // page a clear professional hierarchy instead of scattered dark cards.
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [DubeColors.navyCard, DubeColors.navyMid],
              ),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => _wideOverviewBand(
                context,
                constraints.maxWidth,
                s,
                layout,
                metrics,
              ),
            ),
          ),
          if (!_online || _pendingCount > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DubeSpace.s28, DubeSpace.s12, DubeSpace.s28, 0,
              ),
              child: DubeOfflineBanner(
                online: _online,
                pendingCount: _pendingCount,
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: LayoutBuilder(
                builder: (context, constraints) => _wideContent(
                  context,
                  constraints.maxWidth,
                  s,
                  layout,
                  owingCustomers,
                  activity,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _wideOverviewBand(
    BuildContext context,
    double width,
    DubeStrings s,
    DubeLayout layout,
    ShopMetrics metrics,
  ) {
    final pad = width >= 1280 ? DubeSpace.s32 : DubeSpace.s20;
    final maxContent = layout == DubeLayout.tablet ? 1040.0 : 1560.0;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxContent),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            pad, DubeSpace.s20, pad, DubeSpace.s24,
          ),
          child: _wideOverviewPanel(s, metrics, width),
        ),
      ),
    );
  }

  Widget _wideContent(
    BuildContext context,
    double width,
    DubeStrings s,
    DubeLayout layout,
    List<ShopCustomer> owingCustomers,
    List<_ActivityItem> activity,
  ) {
    final pad = width >= 1280 ? DubeSpace.s32 : DubeSpace.s20;
    final twoPane = width >= 1020;
    final maxContent = layout == DubeLayout.tablet ? 1040.0 : 1560.0;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxContent),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              pad, DubeSpace.s20, pad, DubeSpace.s40,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (twoPane)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: _wideCustomersCard(context, s, owingCustomers),
                      ),
                      const SizedBox(width: DubeSpace.s20),
                      Expanded(
                        flex: 2,
                        child: _wideActivityCard(context, s, activity),
                      ),
                    ],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _wideCustomersCard(context, s, owingCustomers),
                      const SizedBox(height: DubeSpace.s20),
                      _wideActivityCard(context, s, activity),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  BoxDecoration _wideCardDecoration() => BoxDecoration(
        color: DubeColors.surface,
        borderRadius: BorderRadius.circular(DubeTheme.radius),
        border: Border.all(color: DubeColors.outline),
        boxShadow: const [
          BoxShadow(
            color: DubeColors.shadow,
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      );

  /// Translucent navy panels keep the overview cards part of the navy band
  /// instead of stacking opaque dark blocks on top of one another.
  BoxDecoration _wideNavyGlassDecoration() => BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x17FFFFFF), Color(0x09FFFFFF)],
        ),
        borderRadius: BorderRadius.circular(DubeTheme.radius),
        border: Border.all(color: const Color(0x33FFFFFF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2E001A3D),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      );

  Widget _wideOverviewPanel(
    DubeStrings s,
    ShopMetrics metrics,
    double width,
  ) {
    // The APK dashboard leads with a single balance figure. The web dashboard
    // mirrors that: one prominent number, then the two actions people actually
    // need. Daily totals remain available on the Reports screen.
    final sideBySide = width >= 900;

    final hero = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Icon(
              Icons.account_balance_wallet_outlined,
              size: 18,
              color: Color(0xFFB9CCE8),
            ),
            const SizedBox(width: DubeSpace.s8),
            Text(
              s.tr('outstandingCredit'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFFB9CCE8),
              ),
            ),
          ],
        ),
        const SizedBox(height: DubeSpace.s8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            _amount(metrics.outstanding),
            maxLines: 1,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 36,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );

    final actions = sideBySide
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              _wideActionButton(
                icon: Icons.add_card_rounded,
                label: s.tr('giveCredit'),
                primary: true,
                onTap: _openGiveCredit,
              ),
              const SizedBox(height: DubeSpace.s10),
              _wideActionButton(
                icon: Icons.payments_outlined,
                label: s.tr('recordPayment'),
                primary: false,
                onTap: _openRecordPayment,
              ),
            ],
          )
        : Row(
            children: [
              Expanded(
                child: _wideActionButton(
                  icon: Icons.add_card_rounded,
                  label: s.tr('giveCredit'),
                  primary: true,
                  onTap: _openGiveCredit,
                ),
              ),
              const SizedBox(width: DubeSpace.s12),
              Expanded(
                child: _wideActionButton(
                  icon: Icons.payments_outlined,
                  label: s.tr('recordPayment'),
                  primary: false,
                  onTap: _openRecordPayment,
                ),
              ),
            ],
          );

    return Container(
      decoration: _wideNavyGlassDecoration(),
      padding: const EdgeInsets.fromLTRB(
        DubeSpace.s24, DubeSpace.s20, DubeSpace.s24, DubeSpace.s20,
      ),
      child: sideBySide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: hero),
                const SizedBox(width: DubeSpace.s24),
                actions,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                hero,
                const SizedBox(height: DubeSpace.s20),
                actions,
              ],
            ),
    );
  }

  Widget _wideActionButton({
    required IconData icon,
    required String label,
    required bool primary,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DubeSpace.s12),
        hoverColor: primary
            ? const Color(0x1A022659)
            : Colors.white.withValues(alpha: 0.10),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: DubeSpace.s16,
            vertical: DubeSpace.s10,
          ),
          decoration: BoxDecoration(
            color: primary ? Colors.white : const Color(0x1FFFFFFF),
            borderRadius: BorderRadius.circular(DubeSpace.s12),
            border: primary ? null : Border.all(color: const Color(0x4DFFFFFF)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: primary ? DubeColors.navy : Colors.white,
              ),
              const SizedBox(width: DubeSpace.s8),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: primary ? DubeColors.navy : Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _wideCustomersCard(
    BuildContext context,
    DubeStrings s,
    List<ShopCustomer> customers,
  ) {
    final shown = customers.take(6).toList();
    return Container(
      decoration: _wideCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              DubeSpace.s20, DubeSpace.s16, DubeSpace.s12, DubeSpace.s12,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s.tr('customersOwing'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: DubeSpace.s8),
                TextButton(
                  onPressed: _openCustomers,
                  child: Text(s.tr('viewAll')),
                ),
              ],
            ),
          ),
          if (_loading && customers.isEmpty)
            const Padding(
              padding: EdgeInsets.all(DubeSpace.s20),
              child: DubeLoadingState(compact: true),
            )
          else if (_error != null && customers.isEmpty)
            Padding(
              padding: const EdgeInsets.all(DubeSpace.s16),
              child: DubeErrorState(
                message: s.tr(_error!),
                onRetry: _load,
              ),
            )
          else if (customers.isEmpty)
            Padding(
              padding: const EdgeInsets.all(DubeSpace.s24),
              child: Column(
                children: [
                  const Icon(Icons.check_circle_outline,
                      size: 32, color: DubeColors.green),
                  const SizedBox(height: DubeSpace.s8),
                  Text(
                    s.tr('allSettled'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: DubeSpace.s4),
                  Text(
                    s.tr('noOutstanding'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: DubeColors.inkSoft,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            _wideTableHeader(s),
            for (final customer in shown)
              _wideCustomerRow(context, s, customer),
          ],
        ],
      ),
    );
  }

  static const TextStyle _tableHeaderStyle = TextStyle(
    fontFamily: 'Inter',
    fontSize: 11.5,
    fontWeight: FontWeight.w600,
    color: DubeColors.inkSoft,
  );

  Widget _wideTableHeader(DubeStrings s) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: DubeSpace.s20,
        vertical: DubeSpace.s10,
      ),
      decoration: const BoxDecoration(
        color: DubeColors.canvas,
        border: Border(
          top: BorderSide(color: DubeColors.outline),
          bottom: BorderSide(color: DubeColors.outline),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(s.tr('customerName'), style: _tableHeaderStyle),
          ),
          Expanded(
            flex: 3,
            child: Text(s.tr('phoneNumber'), style: _tableHeaderStyle),
          ),
          Expanded(
            flex: 2,
            child: Text(
              s.tr('outstandingBalance'),
              textAlign: TextAlign.right,
              style: _tableHeaderStyle,
            ),
          ),
          const SizedBox(width: 40),
        ],
      ),
    );
  }

  Widget _wideCustomerRow(
    BuildContext context,
    DubeStrings s,
    ShopCustomer customer,
  ) {
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => CustomerDetailsScreen(
            customer: customer,
            shop: widget.shop,
          ),
        ),
      ),
      hoverColor: DubeColors.fill,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: DubeSpace.s20,
          vertical: DubeSpace.s12,
        ),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: DubeColors.outline)),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: Row(
                children: [
                  DubeAvatar(name: customer.name, size: 32),
                  const SizedBox(width: DubeSpace.s10),
                  Expanded(
                    child: Text(
                      customer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: DubeColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                customer.phone.isEmpty
                    ? s.tr('noPhone')
                    : DubeFormat.phone(customer.phone),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12.5,
                  color: DubeColors.inkSoft,
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                _amount(customer.outstandingBalance),
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: DubeColors.primaryBlue,
                ),
              ),
            ),
            const SizedBox(
              width: 40,
              child: Icon(Icons.chevron_right_rounded,
                  size: 18, color: DubeColors.inkFaint),
            ),
          ],
        ),
      ),
    );
  }

  Widget _wideActivityCard(
    BuildContext context,
    DubeStrings s,
    List<_ActivityItem> activity,
  ) {
    final shown = activity.take(6).toList();
    return Container(
      decoration: _wideCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              DubeSpace.s20, DubeSpace.s16, DubeSpace.s20, DubeSpace.s12,
            ),
            child: Text(
              s.tr('recentActivity'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          if (_loading && activity.isEmpty)
            const Padding(
              padding: EdgeInsets.all(DubeSpace.s20),
              child: DubeLoadingState(compact: true),
            )
          else if (activity.isEmpty)
            Padding(
              padding: const EdgeInsets.all(DubeSpace.s20),
              child: DubeEmptyState(
                icon: Icons.history_rounded,
                title: s.tr('noActivityTitle'),
                message: s.tr('noActivityMessage'),
              ),
            )
          else
            for (final item in shown) _wideActivityRow(context, s, item),
        ],
      ),
    );
  }

  Widget _wideActivityRow(
    BuildContext context,
    DubeStrings s,
    _ActivityItem item,
  ) {
    final isPayment = item.isPayment;
    final iconColor = isPayment ? DubeColors.green : DubeColors.primaryBlue;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: DubeSpace.s20,
        vertical: DubeSpace.s10,
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(DubeSpace.s10),
            ),
            child: Icon(
              isPayment ? Icons.savings_outlined : Icons.credit_card_outlined,
              size: 17,
              color: iconColor,
            ),
          ),
          const SizedBox(width: DubeSpace.s10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isPayment ? s.tr('paymentReceived') : item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontSize: 12.5,
                      ),
                ),
                const SizedBox(height: DubeSpace.s2),
                Text(
                  '${item.subtitle} · ${s.relativeDate(item.at)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                      ),
                ),
              ],
            ),
          ),
          const SizedBox(width: DubeSpace.s8),
          Text(
            isPayment ? '+${_amount(item.amount)}' : _amount(item.amount),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isPayment ? DubeColors.greenDeep : DubeColors.navy,
            ),
          ),
        ],
      ),
    );
  }

  ShopMetrics _metrics() {
    final now = DateTime.now();
    return computeShopMetrics(
      transactions: _transactions,
      payments: _payments,
      customers: _customers,
      now: now,
    );
  }

  List<Widget> _customerSlivers(List<ShopCustomer> customers) {
    final s = DubeLocaleScope.stringsOf(context);
    if (_loading && _customers.isEmpty) {
      return const [
        SliverToBoxAdapter(child: DubeLoadingState(compact: true)),
      ];
    }
    if (_error != null && _customers.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: DubeErrorState(message: s.tr(_error!), onRetry: _load),
        ),
      ];
    }
    if (customers.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: DubeSpace.s16),
            child: DubeCard(
              padding: const EdgeInsets.all(DubeSpace.s20),
              child: Column(
                children: [
                  const Icon(Icons.check_circle_outline,
                      size: 32, color: DubeColors.green),
                  const SizedBox(height: DubeSpace.s8),
                  Text(
                    s.tr('allSettled'),
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  const SizedBox(height: DubeSpace.s4),
                  Text(
                    s.tr('noOutstanding'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: DubeColors.inkSoft, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: DubeSpace.s16),
        sliver: SliverList.builder(
          itemCount: customers.length > 4 ? 4 : customers.length,
          itemBuilder: (context, index) {
            final customer = customers[index];
            return Padding(
              padding: const EdgeInsets.only(bottom: DubeSpace.s10),
              child: DubeCustomerTile(
                name: customer.name,
                phone: customer.phone.isEmpty
                    ? s.tr('noPhone')
                    : DubeFormat.phone(customer.phone),
                balance: customer.outstandingBalance,
                balanceLabel: _amount(customer.outstandingBalance),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        CustomerDetailsScreen(customer: customer, shop: widget.shop),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ];
  }

  List<_ActivityItem> _activityFeed() {
    final items = <_ActivityItem>[
      for (final t in _metrics().recentCreditSales)
        _ActivityItem(
          id: 'txn${t.id}',
          at: t.createdAt,
          title: t.productName,
          subtitle: t.customerName,
          amount: t.totalPrice,
          isPayment: false,
        ),
      for (final p in _metrics().recentPayments)
        _ActivityItem(
          id: 'pay${p.id}',
          at: p.createdAt,
          title: '',
          subtitle: p.customerName,
          amount: p.amount,
          isPayment: true,
        ),
    ]..sort((a, b) => b.at.compareTo(a.at));
    return items.take(12).toList();
  }

  List<Widget> _activitySlivers(List<_ActivityItem> activity) {
    final s = DubeLocaleScope.stringsOf(context);
    if (_loading && activity.isEmpty) {
      return const [SliverToBoxAdapter(child: DubeLoadingState(compact: true))];
    }
    if (activity.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: DubeEmptyState(
            icon: Icons.history_rounded,
            title: s.tr('noActivityTitle'),
            message: s.tr('noActivityMessage'),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: DubeSpace.s16),
        sliver: SliverList.builder(
          itemCount: activity.length,
          itemBuilder: (context, index) {
            final item = activity[index];
            final isPayment = item.isPayment;
            final iconColor = isPayment ? DubeColors.green : DubeColors.blue;
            return DubeCard(
              padding: const EdgeInsets.all(DubeSpace.s14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: iconColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(DubeSpace.s12),
                    ),
                    child: Icon(
                      isPayment
                          ? Icons.savings_outlined
                          : Icons.credit_card_outlined,
                      size: 20,
                      color: iconColor,
                    ),
                  ),
                  const SizedBox(width: DubeSpace.s12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isPayment ? s.tr('paymentReceived') : item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: DubeSpace.s2),
                        Text(
                          '${item.subtitle} · ${s.relativeDate(item.at)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    isPayment
                        ? '+${_amount(item.amount)}'
                        : _amount(item.amount),
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isPayment ? DubeColors.greenDeep : DubeColors.navy,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ];
  }

  Widget _hero(BuildContext context, ShopMetrics metrics) {
    final scope = DubeScope.of(context);
    final user = scope.user!;
    final strings = DubeLocaleScope.stringsOf(context);
    final firstName = user.fullName.trim().split(RegExp(r'\s+')).first;
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? strings.goodMorning
        : hour < 17
            ? strings.goodAfternoon
            : strings.goodEvening;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: DubeTheme.heroGradient),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            DubeSpace.s16, DubeSpace.s12, DubeSpace.s16, DubeSpace.s20,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$greeting, $firstName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: DubeSpace.s4),
                        Text(
                          widget.shop.name.trim().isEmpty
                              ? strings.tr('myShop')
                              : widget.shop.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13.5,
                            color: Color(0xFFB9CCE8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const DubeLanguageToggle(dark: true),
                  const SizedBox(width: DubeSpace.s8),
                  _bellButton(context),
                  const SizedBox(width: DubeSpace.s8),
                  DubeAvatar(name: user.fullName, size: 40),
                ],
              ),
              const SizedBox(height: DubeSpace.s20),
              DubeBalanceCard(
                title: strings.tr('outstandingCredit'),
                amount: _amount(metrics.outstanding),
                subtitle: strings
                    .tr(metrics.customersOwing == 1
                        ? 'acrossCustomersOne'
                        : 'acrossCustomersMany')
                    .replaceAll('{count}', '${metrics.customersOwing}'),
                trailing: Transform.translate(
                  offset: const Offset(6, -2),
                  child: IconButton(
                    onPressed: () =>
                        setState(() => _hideAmounts = !_hideAmounts),
                    icon: Icon(
                      _hideAmounts
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded,
                      color: DubeColors.onNavy,
                      size: 22,
                    ),
                    tooltip: _hideAmounts
                        ? strings.tr('showAmounts')
                        : strings.tr('hideAmounts'),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                tiles: [
                  DubeStatTile(
                    value: _amountPlain(metrics.todayCredit),
                    label: strings.tr('todaysSales'),
                  ),
                  DubeStatTile(
                    value: _amountPlain(metrics.todayPayments),
                    label: strings.tr('receivedToday'),
                  ),
                  DubeStatTile(
                    value: '${metrics.customersOwing}',
                    label: strings.tr('openDebts'),
                  ),
                ],
              ),
              const SizedBox(height: DubeSpace.s16),
              Row(
                children: [
                  Expanded(
                    child: DubeQuickAction(
                      icon: Icons.add_card_rounded,
                      label: strings.tr('giveCredit'),
                      accent: DubeColors.green,
                      onTap: _openGiveCredit,
                    ),
                  ),
                  const SizedBox(width: DubeSpace.s12),
                  Expanded(
                    child: DubeQuickAction(
                      icon: Icons.payments_outlined,
                      label: strings.tr('recordPayment'),
                      onTap: _openRecordPayment,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bellButton(BuildContext context) {
    return IconButton(
      onPressed: _openNotifications,
      icon: const Icon(Icons.notifications_none_rounded,
          color: Colors.white, size: 24),
      style: IconButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.12),
        padding: const EdgeInsets.all(8),
      ),
    );
  }
}

class _ActivityItem {
  const _ActivityItem({
    required this.id,
    required this.at,
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.isPayment,
  });

  final String id;
  final DateTime at;
  final String title;
  final String subtitle;
  final double amount;
  final bool isPayment;
}