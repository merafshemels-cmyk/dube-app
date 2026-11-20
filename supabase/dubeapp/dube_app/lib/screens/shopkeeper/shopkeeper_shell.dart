import 'package:flutter/material.dart';

import '../../l10n/dube_locale.dart';
import '../../l10n/dube_strings.dart';
import '../../scope/dube_scope.dart';
import '../../services/auth_service.dart';
import '../../services/session_cache.dart';
import '../../services/transaction_service.dart';
import '../../theme/dube_breakpoints.dart';
import '../../widgets/dube_sidebar.dart';
import '../../widgets/dube_skeleton.dart';
import '../../widgets/dube_widgets.dart';
import '../shared/profile_screen.dart';
import 'customers_screen.dart';
import 'dashboard_screen.dart';
import 'reports_screen.dart';
import 'transactions_screen.dart';

/// Shopkeeper bottom-navigation shell: Home, Customers, Transactions,
/// Reports, Profile.
class ShopkeeperShell extends StatefulWidget {
  const ShopkeeperShell({
    super.key,
    required this.user,
    required this.onLogout,
    required this.onUserUpdated,
    this.onReplayOnboarding,
  });

  final AppUser user;
  final VoidCallback onLogout;
  final ValueChanged<AppUser> onUserUpdated;
  final VoidCallback? onReplayOnboarding;

  @override
  State<ShopkeeperShell> createState() => _ShopkeeperShellState();
}

class _ShopkeeperShellState extends State<ShopkeeperShell> {
  ShopAccount? _shop;
  bool _shopLoading = true;
  String? _shopError;
  int _index = 0;
  // Desktop starts as a slim rail and pops out on hover; users can still pin
  // it open with the chevron.
  bool _sidebarCollapsed = true;

  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    _loadShop();
  }

  Future<void> _loadShop() async {
    final sw = Stopwatch()..start();
    final transactionService = DubeScope.of(context).transactionService;
    debugPrint('[DUBE_STARTUP] ShopkeeperShell loadShop start');
    // Show the cached shop immediately so the shell never blocks on a spinner.
    try {
      final cacheSw = Stopwatch()..start();
      final cached = await SessionCache().read(SessionCache.shopKey(widget.user.id));
      debugPrint('[DUBE_STARTUP] cached shop read: ${cacheSw.elapsedMilliseconds}ms');
      if (cached != null && cached['id'] is String && mounted) {
        setState(() {
          _shop = ShopAccount(
            id: cached['id'] as String,
            name: (cached['name'] as String? ?? '').trim(),
          );
          _shopLoading = false;
          _shopError = null;
        });
        debugPrint('[DUBE_STARTUP] cached shop applied: ${sw.elapsedMilliseconds}ms');
      } else {
        setState(() {
          _shopLoading = true;
          _shopError = null;
        });
      }
    } catch (_) {
      setState(() {
        _shopLoading = true;
        _shopError = null;
      });
    }

    try {
      final fetchSw = Stopwatch()..start();
      final shop = await transactionService.fetchShop(widget.user.id);
      debugPrint('[DUBE_STARTUP] fetchShop: ${fetchSw.elapsedMilliseconds}ms');
      if (!mounted) return;
      setState(() {
        _shop = shop;
        _shopLoading = false;
        _shopError = null;
      });
    } catch (e) {
      debugPrint('[DUBE_STARTUP] fetchShop failed: ${e.runtimeType}');
      if (!mounted) return;
      if (_shop == null) {
        setState(() {
          _shopError = 'couldntLoadShop';
          _shopLoading = false;
        });
      }
    }
    debugPrint('[DUBE_STARTUP] loadShop done: ${sw.elapsedMilliseconds}ms');
  }

  List<DubeNavItem> _navItems(DubeStrings s) => [
        (
          icon: Icons.home_outlined,
          activeIcon: Icons.home_rounded,
          label: s.tr('navHome'),
        ),
        (
          icon: Icons.people_outline_rounded,
          activeIcon: Icons.people_rounded,
          label: s.tr('navCustomers'),
        ),
        (
          icon: Icons.receipt_long_outlined,
          activeIcon: Icons.receipt_long_rounded,
          label: s.tr('navTransactions'),
        ),
        (
          icon: Icons.bar_chart_outlined,
          activeIcon: Icons.bar_chart_rounded,
          label: s.tr('navReports'),
        ),
        (
          icon: Icons.person_outline_rounded,
          activeIcon: Icons.person_rounded,
          label: s.tr('navProfile'),
        ),
      ];

  /// All five routes stay mounted in the same order, so switching layout modes
  /// while resizing never resets a screen's state.
  List<Widget> _pages(ShopAccount shop, DubeLayout layout) => [
        DashboardScreen(
          shop: shop,
          layout: layout,
          onOpenCustomersTab: () => setState(() => _index = 1),
          onOpenProfile: () => setState(() => _index = 4),
          onLogout: widget.onLogout,
        ),
        CustomersScreen(shop: shop),
        TransactionsScreen(shop: shop),
        ReportsScreen(shop: shop),
        ProfileScreen(
          user: widget.user,
          onLogout: widget.onLogout,
          onUserUpdated: widget.onUserUpdated,
          onReplayOnboarding: widget.onReplayOnboarding,
        ),
      ];

  Widget _shopUnavailableBody(DubeStrings s) {
    if (_shopLoading) return const DashboardSkeleton();
    return Scaffold(
      body: DubeEmptyState(
        icon: Icons.store_mall_directory_outlined,
        title: s.tr('noShopYet'),
        message:
            _shopError != null ? s.tr(_shopError!) : s.tr('noShopMessage'),
        actionLabel: s.tr('tryAgain'),
        onAction: _loadShop,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    final shop = _shop;

    // No shop yet: keep the existing full-screen empty/loading state on every
    // viewport size. There is nothing to navigate to until a shop is loaded.
    if (shop == null) {
      return Scaffold(body: _shopUnavailableBody(s));
    }

    final navItems = _navItems(s);

    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = dubeLayoutForWidth(constraints.maxWidth);

        // MOBILE (<768px): exactly the existing bottom-navigation shell.
        if (layout == DubeLayout.mobile) {
          return Scaffold(
            body: IndexedStack(
              index: _index,
              children: _pages(shop, layout),
            ),
            bottomNavigationBar: DubeBottomNav(
              currentIndex: _index,
              onTap: (value) => setState(() => _index = value),
              items: navItems,
            ),
          );
        }

        // TABLET / DESKTOP: persistent sidebar, no bottom navigation.
        final compact = layout == DubeLayout.tablet || _sidebarCollapsed;
        return Scaffold(
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DubeSidebar(
                items: navItems,
                currentIndex: _index,
                onTap: (value) => setState(() => _index = value),
                collapsed: compact,
                expandOnHover: layout == DubeLayout.desktop,
                onToggleCollapse: layout == DubeLayout.desktop
                    ? () =>
                        setState(() => _sidebarCollapsed = !_sidebarCollapsed)
                    : null,
              ),
              Expanded(
                child: IndexedStack(
                  index: _index,
                  children: _pages(shop, layout),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}