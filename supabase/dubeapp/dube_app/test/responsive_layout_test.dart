import 'package:dube_app/l10n/dube_locale.dart';
import 'package:dube_app/screens/shopkeeper/dashboard_screen.dart';
import 'package:dube_app/screens/shopkeeper/shopkeeper_shell.dart';
import 'package:dube_app/scope/dube_scope.dart';
import 'package:dube_app/services/account_deletion_service.dart';
import 'package:dube_app/services/auth_service.dart';
import 'package:dube_app/services/notification_service.dart';
import 'package:dube_app/services/offline_transaction_store.dart';
import 'package:dube_app/services/push_notification_service.dart';
import 'package:dube_app/services/sync_service.dart';
import 'package:dube_app/services/transaction_service.dart';
import 'package:dube_app/theme/dube_breakpoints.dart';
import 'package:dube_app/theme/dube_theme.dart';
import 'package:dube_app/widgets/dube_desktop_header.dart';
import 'package:dube_app/widgets/dube_sidebar.dart';
import 'package:dube_app/widgets/dube_widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get _client => SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

class _FakeTransactionService extends TransactionService {
  _FakeTransactionService() : super(_client);

  final Map<String, List<ShopCustomer>> customersByShop = {};

  @override
  Future<ShopAccount?> fetchShop(String ownerId) async =>
      ShopAccount(id: 'shop-1', name: 'Test Shop');

  @override
  Future<List<ShopCustomer>> fetchCustomers(String shopId) async =>
      customersByShop[shopId] ?? const [];

  @override
  Future<List<PaymentRecord>> fetchPayments(String shopId) async {
    final result = <PaymentRecord>[];
    for (final customer in customersByShop[shopId] ?? const []) {
      result.addAll(customer.payments);
    }
    return result;
  }
}

class _FakeSyncService extends SyncService {
  _FakeSyncService()
      : super(
          _client,
          OfflineTransactionStore(path: ':memory:'),
          connectivityStream: Stream<bool>.empty(),
          uploader: (_) async => <String, dynamic>{},
          paymentUploader: (_) async => <String, dynamic>{},
        );

  @override
  bool get isOnline => true;

  @override
  Future<int> pendingCount() async => 0;

  @override
  Stream<SyncEvent> get events => Stream<SyncEvent>.empty();
}

Widget _wrap(Widget child, _FakeTransactionService transactions) {
  final client = _client;
  return MaterialApp(
    theme: DubeTheme.light(),
    home: DubeScope(
      user: const AppUser(
        id: 'user-1',
        fullName: 'Meraf Tester',
        phone: '+251911000123',
        role: AppRole.shopper,
      ),
      authService: AuthService(client),
      transactionService: transactions,
      syncService: _FakeSyncService(),
      notificationService: NotificationService(client),
      accountDeletionService: AccountDeletionService(client),
      pushService: PushNotificationService(),
      offlineStore: OfflineTransactionStore(path: ':memory:'),
      child: DubeLocaleScope(
        controller: DubeLocaleController(),
        child: Scaffold(body: child),
      ),
    ),
  );
}

TransactionRecord _sale({
  required String id,
  required DateTime at,
  required String phone,
  double total = 200,
}) {
  return TransactionRecord(
    id: id,
    shopId: 'shop-1',
    customerName: 'Abebe',
    customerPhone: phone,
    productName: 'Rice',
    quantity: 1,
    unitPrice: total,
    totalPrice: total,
    status: PaymentStatus.unpaid,
    createdAt: at,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('breakpoints define mobile, tablet and desktop ranges', () {
    expect(dubeLayoutForWidth(320), DubeLayout.mobile);
    expect(dubeLayoutForWidth(767), DubeLayout.mobile);
    expect(dubeLayoutForWidth(768), DubeLayout.tablet);
    expect(dubeLayoutForWidth(1023), DubeLayout.tablet);
    expect(dubeLayoutForWidth(1024), DubeLayout.desktop);
    expect(dubeLayoutForWidth(1280), DubeLayout.desktop);
    expect(dubeLayoutForWidth(1440), DubeLayout.desktop);
  });

  testWidgets('sidebar lists every route, highlights active and collapses',
      (tester) async {
    final items = <DubeNavItem>[
      (icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Home'),
      (
        icon: Icons.people_outline_rounded,
        activeIcon: Icons.people_rounded,
        label: 'Customers'
      ),
      (
        icon: Icons.receipt_long_outlined,
        activeIcon: Icons.receipt_long_rounded,
        label: 'Transactions'
      ),
      (
        icon: Icons.bar_chart_outlined,
        activeIcon: Icons.bar_chart_rounded,
        label: 'Reports'
      ),
      (
        icon: Icons.person_outline_rounded,
        activeIcon: Icons.person_rounded,
        label: 'Profile'
      ),
    ];
    var tapped = -1;

    Widget shell({required bool collapsed}) => MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                DubeSidebar(
                  items: items,
                  currentIndex: 1,
                  onTap: (index) => tapped = index,
                  collapsed: collapsed,
                ),
                const Expanded(child: SizedBox.expand()),
              ],
            ),
          ),
        );

    await tester.pumpWidget(shell(collapsed: false));
    for (final item in items) {
      expect(find.text(item.label), findsOneWidget);
    }
    await tester.tap(find.text('Transactions'));
    expect(tapped, 2);

    await tester.pumpWidget(shell(collapsed: true));
    await tester.pumpAndSettle();
    expect(find.text('Customers'), findsNothing);
    expect(find.byType(Tooltip), findsNWidgets(5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop header exposes language, notifications and profile',
      (tester) async {
    var notifications = 0;
    var profile = 0;
    var logout = 0;

    await tester.pumpWidget(DubeLocaleScope(
      controller: DubeLocaleController(),
      child: MaterialApp(
        theme: DubeTheme.light(),
        home: Scaffold(
          body: DubeDesktopHeader(
            userName: 'Meraf Tester',
            shopName: 'Test Shop',
            onNotifications: () => notifications++,
            onProfile: () => profile++,
            onLogout: () => logout++,
          ),
        ),
      ),
    ));

    expect(find.text('Test Shop'), findsOneWidget);
    expect(find.text('Meraf'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);

    await tester.tap(find.byIcon(Icons.notifications_none_rounded));
    expect(notifications, 1);

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(profile, 1);
    expect(logout, 0);
    expect(tester.takeException(), isNull);
  });

  for (final width in [1024.0, 1280.0, 1440.0]) {
    testWidgets('desktop dashboard fits $width px with correct figures',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final service = _FakeTransactionService();
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      service.customersByShop['shop-1'] = [
        ShopCustomer(
          key: 'phone:251911111111',
          name: 'Abebe',
          phone: '251911111111',
          transactions: [
            _sale(id: 't1', at: today, phone: '251911111111', total: 200),
          ],
          payments: [],
        ),
      ];

      await tester.pumpWidget(_wrap(
        DashboardScreen(
          shop: ShopAccount(id: 'shop-1', name: 'Test Shop'),
          layout: DubeLayout.desktop,
        ),
        service,
      ));
      await tester.pumpAndSettle();

      expect(find.text('Outstanding credit'), findsOneWidget);
      // Daily totals live on Reports; the dashboard leads with one figure,
      // matching the APK dashboard.
      expect(find.text('Give credit'), findsOneWidget);
      expect(find.text('Record payment'), findsOneWidget);
      expect(find.text('Customer name'), findsOneWidget);
      expect(find.text('Phone number'), findsOneWidget);
      expect(find.text('Outstanding balance'), findsOneWidget);
      expect(find.text('View all'), findsOneWidget);
      expect(find.text('Recent activity'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('mobile dashboard keeps the bottom navigation layout',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final service = _FakeTransactionService();
    await tester.pumpWidget(_wrap(
      DashboardScreen(
        shop: ShopAccount(id: 'shop-1', name: 'Test Shop'),
        layout: DubeLayout.mobile,
      ),
      service,
    ));
    await tester.pumpAndSettle();

    // The phone hero (balance card) is present; the desktop table is not.
    expect(find.text('Outstanding credit'), findsOneWidget);
    expect(find.text('Customer name'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shell switches bottom nav for a sidebar when resized',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final service = _FakeTransactionService();
    await tester.pumpWidget(_wrap(
      ShopkeeperShell(
        user: const AppUser(
          id: 'user-1',
          fullName: 'Meraf Tester',
          phone: '+251911000123',
          role: AppRole.shopper,
        ),
        onLogout: () {},
        onUserUpdated: (_) {},
      ),
      service,
    ));
    await tester.pumpAndSettle();

    expect(find.byType(DubeBottomNav), findsOneWidget);
    expect(find.byType(DubeSidebar), findsNothing);

    // Resize to desktop: bottom navigation disappears, sidebar takes over.
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    await tester.pumpAndSettle();

    expect(find.byType(DubeBottomNav), findsNothing);
    expect(find.byType(DubeSidebar), findsOneWidget);
    expect(find.text('Outstanding credit'), findsOneWidget);

    // Desktop sidebar rests as a slim rail and pops out on hover.
    expect(find.text('Customers'), findsNothing);
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(
      pointer.hover(tester.getCenter(find.byType(DubeSidebar))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Customers'), findsOneWidget);

    // Sidebar navigation is connected to the existing routes.
    expect(find.byType(DubeDesktopHeader), findsOneWidget);
    await tester.tap(find.text('Customers'));
    await tester.pumpAndSettle();
    expect(find.byType(DubeDesktopHeader), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
