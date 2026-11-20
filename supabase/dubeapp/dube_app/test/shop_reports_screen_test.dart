import 'package:dube_app/models/local_payment.dart';
import 'package:dube_app/models/local_transaction.dart';
import 'package:dube_app/screens/shop_reports_screen.dart';
import 'package:dube_app/services/transaction_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Deterministic fake: returns records only for the shop the UI asked for, so
/// tests can prove the reports never consult another shop's data.
class _FakeTransactionService extends TransactionService {
  _FakeTransactionService()
      : super(
          SupabaseClient(
            'https://example.supabase.co',
            'anon-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
          ),
        );

  final Map<String, List<ShopCustomer>> customersByShop = {};
  final List<String> fetchedCustomerShops = [];
  final List<String> fetchedPaymentShops = [];

  @override
  Future<ShopAccount?> fetchShop(String ownerId) async {
    return ShopAccount(id: 'shop-owner-1', name: 'Fake Shop');
  }

  @override
  Future<List<ShopCustomer>> fetchCustomers(String shopId) async {
    fetchedCustomerShops.add(shopId);
    return customersByShop[shopId] ?? [];
  }

  @override
  Future<List<PaymentRecord>> fetchPayments(String shopId) async {
    fetchedPaymentShops.add(shopId);
    final result = <PaymentRecord>[];
    for (final customer in customersByShop[shopId] ?? []) {
      result.addAll(customer.payments);
    }
    return result;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TransactionRecord txn({
    required String id,
    required DateTime createdAt,
    double totalPrice = 100,
    String phone = '251911111111',
  }) {
    return TransactionRecord(
      id: id,
      shopId: 'shop-owner-1',
      customerName: 'Abebe',
      customerPhone: phone,
      productName: 'Rice',
      quantity: 1,
      unitPrice: totalPrice,
      totalPrice: totalPrice,
      status: PaymentStatus.unpaid,
      createdAt: createdAt,
    );
  }

  PaymentRecord pay({
    required String id,
    required DateTime createdAt,
    double amount = 50,
    String phone = '251911111111',
  }) {
    return PaymentRecord(
      id: id,
      shopId: 'shop-owner-1',
      customerName: 'Abebe',
      customerPhone: phone,
      amount: amount,
      paymentMethod: PaymentMethod.cash,
      createdAt: createdAt,
    );
  }

  Widget wrap(Widget child) => MaterialApp(home: child);

  testWidgets('shows daily totals, outstanding, and customers owing', (tester) async {
    final service = _FakeTransactionService();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    service.customersByShop['shop-owner-1'] = [
      ShopCustomer(
        key: 'phone:251911111111',
        name: 'Abebe',
        phone: '251911111111',
        transactions: [
          txn(id: 't1', createdAt: today, totalPrice: 200),
          txn(id: 't2', createdAt: today, totalPrice: 300),
        ],
        payments: [
          pay(id: 'p1', createdAt: today, amount: 100),
        ],
      ),
      ShopCustomer(
        key: 'phone:251922222222',
        name: 'Bekele',
        phone: '251922222222',
        transactions: [
          txn(id: 't3', createdAt: today, totalPrice: 500, phone: '251922222222'),
        ],
        payments: [],
      ),
    ];

    await tester.pumpWidget(
      wrap(ShopReportsScreen(
        transactionService: service,
        shop: const ShopAccount(id: 'shop-owner-1', name: 'Fake Shop'),
        translate: (key) => key,
      )),
    );
    await tester.pumpAndSettle();

    expect(find.text(r'$1000.00'), findsWidgets); // today's credit (200+300+500)
    expect(find.text(r'$100.00'), findsWidgets); // today's payments
    expect(find.text(r'$900.00'), findsWidgets); // outstanding (1000-100)
    expect(find.text('2'), findsOneWidget); // customers owing
    expect(service.fetchedCustomerShops, ['shop-owner-1']);
  });

  testWidgets('switching period re-aggregates with the new window', (tester) async {
    final service = _FakeTransactionService();
    final now = DateTime(2026, 9, 15, 14, 30);
    final today = DateTime(2026, 9, 15);
    service.customersByShop['shop-owner-1'] = [
      ShopCustomer(
        key: 'phone:251911111111',
        name: 'Abebe',
        phone: '251911111111',
        transactions: [
          txn(id: 't1', createdAt: today, totalPrice: 100),
          txn(id: 't-old', createdAt: today.subtract(const Duration(days: 10)), totalPrice: 900),
        ],
        payments: [],
      ),
    ];

    await tester.pumpWidget(
      wrap(ShopReportsScreen(
        transactionService: service,
        shop: const ShopAccount(id: 'shop-owner-1', name: 'Fake Shop'),
        translate: (key) => key,
        now: () => now,
      )),
    );
    await tester.pumpAndSettle();

    // Daily: only today's sale.
    expect(find.text(r'$100.00'), findsWidgets);
    expect(find.text('1 sales'), findsWidgets);

    // Switch to weekly (trailing 7 days): the 10-day-old sale drops out.
    await tester.tap(find.text('Last 7 days'));
    await tester.pumpAndSettle();
    expect(find.text(r'$100.00'), findsWidgets);
    expect(find.text('1 sales'), findsWidgets);

    // Monthly: both sales count.
    await tester.tap(find.text('This month'));
    await tester.pumpAndSettle();
    expect(find.text(r'$1000.00'), findsWidgets);
    expect(find.text('2 sales'), findsWidgets);
  });

  testWidgets('pending offline rows inside the period are shown in a banner',
      (tester) async {
    final service = _FakeTransactionService();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final pending = TransactionRecord(
      id: 'local-1',
      shopId: 'shop-owner-1',
      customerName: 'Abebe',
      customerPhone: '251911111111',
      productName: 'Sugar',
      quantity: 1,
      unitPrice: 100,
      totalPrice: 100,
      status: PaymentStatus.unpaid,
      createdAt: today,
      syncStatus: SyncStatus.pendingSync,
    );
    service.customersByShop['shop-owner-1'] = [
      ShopCustomer(
        key: 'phone:251911111111',
        name: 'Abebe',
        phone: '251911111111',
        transactions: [pending],
        payments: [],
      ),
    ];

    await tester.pumpWidget(
      wrap(ShopReportsScreen(
        transactionService: service,
        shop: const ShopAccount(id: 'shop-owner-1', name: 'Fake Shop'),
        translate: (key) => key,
      )),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 entries in this period are still waiting to sync.'),
        findsOneWidget);
    expect(find.text(r'$100.00'), findsWidgets); // pending row still counts today
  });

  testWidgets('reports screen only ever loads the owner\'s own shop',
      (tester) async {
    final service = _FakeTransactionService();
    service.customersByShop['shop-owner-1'] = [
      ShopCustomer(
        key: 'phone:251911111111',
        name: 'Abebe',
        phone: '251911111111',
        transactions: [],
        payments: [],
      ),
    ];
    // Another shop's data that must never be fetched.
    service.customersByShop['shop-owner-2'] = [
      ShopCustomer(
        key: 'phone:251933333333',
        name: 'Intruder',
        phone: '251933333333',
        transactions: [txn(id: 'x', createdAt: DateTime(2026, 8, 13), totalPrice: 99999)],
        payments: [],
      ),
    ];

    await tester.pumpWidget(
      wrap(ShopReportsScreen(
        transactionService: service,
        shop: const ShopAccount(id: 'shop-owner-1', name: 'Fake Shop'),
        translate: (key) => key,
      )),
    );
    await tester.pumpAndSettle();

    expect(service.fetchedCustomerShops, ['shop-owner-1']);
    expect(service.fetchedPaymentShops, ['shop-owner-1']);
    expect(find.text(r'$99999.00'), findsNothing);
  });
}
