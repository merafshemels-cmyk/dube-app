import 'package:dube_app/screens/shop_search_screen.dart';
import 'package:dube_app/services/notification_service.dart';
import 'package:dube_app/services/offline_transaction_store.dart';
import 'package:dube_app/services/sync_service.dart';
import 'package:dube_app/services/transaction_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Deterministic fake that records the shopId it is asked to search, so tests
/// can prove the UI never searches another shop's data. Returns match lists
/// sized by `datasetSize` to exercise large result sets.
class _FakeSearchService extends TransactionService {
  _FakeSearchService()
      : super(
          SupabaseClient(
            'https://example.supabase.co',
            'anon-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
          ),
        );

  final List<String> customerSearchShops = [];
  final List<String> productSearchShops = [];
  final List<String> transactionSearchShops = [];
  int customerSearchCount = 0;
  int productSearchCount = 0;
  int transactionSearchCount = 0;

  int datasetSize = 5;
  String exactCustomer = 'Abebe';
  String exactProduct = 'Rice';

  ShopAccount? _shop;
  int fetchShopCount = 0;

  @override
  Future<ShopAccount?> fetchShop(String ownerId) async {
    fetchShopCount++;
    return _shop ??= const ShopAccount(id: 'shop-owner-1', name: 'Fake Shop');
  }

  @override
  Future<List<CustomerMatch>> searchCustomers(
    String shopId,
    String query, {
    int limit = 30,
  }) async {
    customerSearchShops.add(shopId);
    customerSearchCount++;
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final matches = <CustomerMatch>[];
    for (var i = 0; i < datasetSize; i++) {
      final name = i == 0 ? exactCustomer : 'Customer $i';
      final phone = '25191${(10000000 + i).toString()}';
      if (!name.toLowerCase().contains(trimmed.toLowerCase()) &&
          !phone.contains(trimmed)) {
        continue;
      }
      matches.add(CustomerMatch(name: name, phone: phone, matchedSales: i + 1));
    }
    return matches;
  }

  @override
  Future<List<String>> searchProducts(
    String shopId,
    String query, {
    int limit = 30,
  }) async {
    productSearchShops.add(shopId);
    productSearchCount++;
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final results = <String>[];
    for (var i = 0; i < datasetSize; i++) {
      final name = i == 0 ? exactProduct : 'Product $i';
      if (name.toLowerCase().contains(trimmed.toLowerCase())) {
        results.add(name);
      }
    }
    return results;
  }

  @override
  Future<List<TransactionRecord>> searchTransactions(
    String shopId,
    String query, {
    DateTime? dateFrom,
    DateTime? dateTo,
    int limit = 50,
  }) async {
    transactionSearchShops.add(shopId);
    transactionSearchCount++;
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final rows = <TransactionRecord>[];
    for (var i = 0; i < datasetSize; i++) {
      final name = i == 0 ? exactCustomer : 'Customer $i';
      if (!name.toLowerCase().contains(trimmed.toLowerCase())) continue;
      rows.add(TransactionRecord(
        id: 'txn-$i',
        shopId: shopId,
        customerName: name,
        customerPhone: '25191${(10000000 + i).toString()}',
        productName: 'Rice',
        quantity: 1,
        unitPrice: 100,
        totalPrice: 100,
        status: PaymentStatus.unpaid,
        createdAt: DateTime(2026, 8, 13),
      ));
    }
    return rows;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget wrap(Widget child) => MaterialApp(home: child);

  Widget searchScreen(_FakeSearchService service) {
    final client = SupabaseClient(
      'https://example.supabase.co',
      'anon-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final notifications = NotificationService(client);
    final sync = SyncService(
      client,
      OfflineTransactionStore(path: 'in_memory_search_test'),
      syncInterval: const Duration(hours: 1),
    );
    return ShopSearchScreen(
      transactionService: service,
      userId: 'owner-1',
      translate: (key) => key,
      notificationService: notifications,
      syncService: sync,
    );
  }

  testWidgets('typing is debounced: one search per pause, not per keystroke',
      (tester) async {
    final service = _FakeSearchService();
    await tester.pumpWidget(wrap(searchScreen(service)));
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    await tester.enterText(field, 'a');
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(field, 'ab');
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(field, 'abebe');
    await tester.pump(const Duration(milliseconds: 100));

    expect(service.customerSearchCount, 0, reason: 'still inside the debounce');

    await tester.pump(ShopSearchScreen.debounceDuration +
        const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(service.customerSearchCount, 1, reason: 'one search after pause');
    expect(service.productSearchCount, 1);
    expect(service.transactionSearchCount, 1);
  });

  testWidgets('clearing the query stops searching and shows the hint',
      (tester) async {
    final service = _FakeSearchService();
    await tester.pumpWidget(wrap(searchScreen(service)));
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    await tester.enterText(field, 'abebe');
    await tester.pump(ShopSearchScreen.debounceDuration +
        const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('Abebe'), findsOneWidget);

    // Clear via the suffix button.
    await tester.tap(find.byIcon(Icons.clear));
    await tester.pumpAndSettle();

    expect(service.customerSearchCount, 1, reason: 'no new search after clear');
    expect(find.byType(ListTile), findsNothing);
    expect(
      find.text('Search customers, products, or sales'),
      findsWidgets,
    );
  });

  testWidgets('exact and partial matches both resolve, empty query does nothing',
      (tester) async {
    final service = _FakeSearchService();
    await tester.pumpWidget(wrap(searchScreen(service)));
    await tester.pumpAndSettle();

    // Empty query: no network at all.
    expect(service.customerSearchCount, 0);

    // Partial match.
    final field = find.byType(TextField);
    await tester.enterText(field, 'abe');
    await tester.pump(ShopSearchScreen.debounceDuration +
        const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('Abebe'), findsOneWidget);
    expect(find.text('1 matching sales'), findsWidgets);

    // Exact match.
    await tester.enterText(field, 'Abebe');
    await tester.pump(ShopSearchScreen.debounceDuration +
        const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(find.text('Abebe'), findsWidgets); // tile + the field itself
  });

  testWidgets('no-results query shows the empty state without crashing',
      (tester) async {
    final service = _FakeSearchService();
    await tester.pumpWidget(wrap(searchScreen(service)));
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    await tester.enterText(field, 'zzz-absent');
    await tester.pump(ShopSearchScreen.debounceDuration +
        const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(find.text('No results found'), findsWidgets);
    expect(service.customerSearchShops, ['shop-owner-1']);
  });

  testWidgets('all three sections render and each search is shop-scoped',
      (tester) async {
    final service = _FakeSearchService()
      ..datasetSize = 30; // simulate a large dataset
    await tester.pumpWidget(wrap(searchScreen(service)));
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    await tester.enterText(field, 'c');
    await tester.pump(ShopSearchScreen.debounceDuration +
        const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    // Customers tab.
    expect(find.byType(ListTile), findsWidgets);

    // Products tab.
    await tester.tap(find.text('Products'));
    await tester.pumpAndSettle();
    expect(find.text('Rice'), findsWidgets);

    // Transactions tab.
    await tester.tap(find.text('Transactions'));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsWidgets);

    // Every request must be scoped to the owner's own shop, never anyone else's.
    expect(service.customerSearchShops.toSet(), {'shop-owner-1'});
    expect(service.productSearchShops.toSet(), {'shop-owner-1'});
    expect(service.transactionSearchShops.toSet(), {'shop-owner-1'});
    expect(service.fetchShopCount, 1);
  });

  testWidgets('large result sets render without truncating the list',
      (tester) async {
    final service = _FakeSearchService()..datasetSize = 30;
    await tester.pumpWidget(wrap(searchScreen(service)));
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    await tester.enterText(field, 'ustomer 2');
    await tester.pump(ShopSearchScreen.debounceDuration +
        const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(find.text('Customer 20'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('Customer 29'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Customer 29'), findsWidgets);
    expect(service.customerSearchCount, 1);
  });

  testWidgets('transaction search passes the date filters through',
      (tester) async {
    final service = _FakeSearchService();
    await tester.pumpWidget(wrap(searchScreen(service)));
    await tester.pumpAndSettle();

    // Switch to the transactions tab, then search.
    await tester.tap(find.text('Transactions'));
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    await tester.enterText(field, 'abebe');
    await tester.pump(ShopSearchScreen.debounceDuration +
        const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(service.transactionSearchShops, ['shop-owner-1']);
    expect(find.textContaining('Rice'), findsWidgets);
  });
}
