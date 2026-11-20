import 'dart:async';
import 'dart:io';

import 'package:dube_app/models/ledger.dart';
import 'package:dube_app/models/local_payment.dart';
import 'package:dube_app/models/local_transaction.dart';
import 'package:dube_app/screens/credit_dashboard.dart';
import 'package:dube_app/services/notification_service.dart';
import 'package:dube_app/services/offline_transaction_store.dart';
import 'package:dube_app/services/sync_service.dart';
import 'package:dube_app/services/transaction_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('ledger history', () {
    final day1 = DateTime(2026, 1, 1, 10);
    final day2 = DateTime(2026, 1, 2, 10);
    final day3 = DateTime(2026, 1, 3, 10);

    // Credits are identified by their product name; payments by an index.
    final credits = <String>['Rice', 'Sugar'];
    final creditDate = <String, DateTime>{'Rice': day1, 'Sugar': day3};
    final creditAmount = <String, double>{'Rice': 700, 'Sugar': 500};
    final payments = <int>[0];

    List<LedgerEntry<String, int>> build() => buildLedger(
          credits: credits,
          payments: payments,
          creditDate: (c) => creditDate[c]!,
          creditAmount: (c) => creditAmount[c]!,
          paymentDate: (_) => day2,
          paymentAmount: (_) => 300,
        );

    test('history: merges credits and payments chronologically (oldest first)',
        () {
      final entries = build();

      expect(entries, hasLength(3));
      expect(entries[0].kind, LedgerKind.credit);
      expect(entries[0].credit, 'Rice');
      expect(entries[1].kind, LedgerKind.payment);
      expect(entries[1].payment, 0);
      expect(entries[2].kind, LedgerKind.credit);
      expect(entries[2].credit, 'Sugar');
      expect(entries[0].createdAt.isBefore(entries[1].createdAt), isTrue);
      expect(entries[1].createdAt.isBefore(entries[2].createdAt), isTrue);
    });

    test('history: newestFirst returns the newest line on top', () {
      final entries = buildLedger(
        credits: credits,
        payments: payments,
        creditDate: (c) => creditDate[c]!,
        creditAmount: (c) => creditAmount[c]!,
        paymentDate: (_) => day2,
        paymentAmount: (_) => 300,
        newestFirst: true,
      );
      expect(entries.first.credit, 'Sugar');
      expect(entries.last.credit, 'Rice');
    });

    test('balances: running balance matches the spec example', () {
      // Rice +700, Payment -300, Sugar +500 -> 700, 400, 900 outstanding.
      final entries = build();

      expect(entries[0].balance, 700);
      expect(entries[1].balance, 400);
      expect(entries[2].balance, 900);
    });

    test('balances: final balance equals the outstanding amount', () {
      final entries = build();
      expect(entries.last.balance, 900);
      expect(entries.last.balance, closeTo(700 - 300 + 500, 0.001));
    });

    test('balances: a payment larger than the balance floors at zero', () {
      final entries = buildLedger(
        credits: ['Loan'],
        payments: [0],
        creditDate: (_) => day1,
        creditAmount: (_) => 100,
        paymentDate: (_) => day2,
        paymentAmount: (_) => 200,
      );
      expect(entries[0].balance, 100);
      expect(entries[1].balance, 0);
    });

    test('balances: an empty ledger has no lines', () {
      final entries = buildLedger(
        credits: <String>[],
        payments: <int>[],
        creditDate: (_) => day1,
        creditAmount: (_) => 0,
        paymentDate: (_) => day1,
        paymentAmount: (_) => 0,
      );
      expect(entries, isEmpty);
    });

    test('filters: all keeps everything, credit/payment narrow the ledger', () {
      final entries = build();

      expect(filterLedger(entries, LedgerFilter.all), hasLength(3));

      final creditsOnly = filterLedger(entries, LedgerFilter.credit);
      expect(creditsOnly, hasLength(2));
      expect(creditsOnly.every((e) => e.kind == LedgerKind.credit), isTrue);

      final paymentsOnly = filterLedger(entries, LedgerFilter.payment);
      expect(paymentsOnly, hasLength(1));
      expect(paymentsOnly.single.kind, LedgerKind.payment);
    });
  });

  group('shop owner customer history', () {
    late Directory tempDir;
    late OfflineTransactionStore store;
    late SyncService sync;
    late StreamController<bool> connectivity;
    late SupabaseClient client;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('dube_history_');
      store = OfflineTransactionStore(
        path: p.join(tempDir.path, 'dube_offline.db'),
      );
      connectivity = StreamController<bool>.broadcast();
      client = SupabaseClient(
        'https://example.supabase.co',
        'anon-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      sync = SyncService(
        client,
        store,
        connectivityStream: connectivity.stream,
        syncInterval: const Duration(hours: 1),
      );
    });

    tearDown(() async {
      await sync.dispose();
      if (!connectivity.isClosed) await connectivity.close();
      await store.close();
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {
        // Windows may briefly hold the SQLite file; nothing to assert here.
      }
    });

    TransactionRecord txn({
      required String id,
      required String product,
      required double total,
      required DateTime createdAt,
      SyncStatus syncStatus = SyncStatus.synced,
    }) {
      return TransactionRecord(
        id: id,
        shopId: 'shop-1',
        customerId: 'customer-1',
        customerName: 'Abebe',
        customerPhone: '0912345678',
        productName: product,
        quantity: 1,
        unitPrice: total,
        totalPrice: total,
        status: PaymentStatus.unpaid,
        createdAt: createdAt,
        syncStatus: syncStatus,
      );
    }

    PaymentRecord payment({
      required String id,
      required double amount,
      required DateTime createdAt,
    }) {
      return PaymentRecord(
        id: id,
        shopId: 'shop-1',
        customerId: 'customer-1',
        customerName: 'Abebe',
        customerPhone: '0912345678',
        amount: amount,
        paymentMethod: PaymentMethod.cash,
        createdAt: createdAt,
      );
    }

    ShopCustomer buildCustomer() {
      return ShopCustomer(
        key: 'phone:251912345678',
        name: 'Abebe',
        phone: '0912345678',
        transactions: [
          txn(id: 't1', product: 'Sugar', total: 500, createdAt: DateTime(2026, 1, 1, 10)),
          txn(
            id: 't2',
            product: 'Coffee',
            total: 200,
            createdAt: DateTime(2026, 1, 2, 10),
            syncStatus: SyncStatus.pendingSync,
          ),
        ],
        payments: [
          payment(id: 'p1', amount: 200, createdAt: DateTime(2026, 1, 3, 10)),
        ],
      );
    }

    Future<void> pumpScreen(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerDetailScreen(
            shop: const ShopAccount(id: 'shop-1', name: 'Abebe Mart'),
            customer: buildCustomer(),
            translate: (key) => key,
            transactionService: TransactionService(client),
            notificationService: NotificationService(client),
            syncService: sync,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows total credit, total payments, and outstanding',
        (tester) async {
      await pumpScreen(tester);

      expect(find.text('Total Credit'), findsOneWidget);
      expect(find.text('Total payments'), findsOneWidget);
      expect(find.text('Outstanding'), findsOneWidget);
      // 500 + 200 credit, 200 paid, 500 outstanding.
      expect(find.text('\$700.00'), findsOneWidget);
      expect(find.text('\$200.00'), findsWidgets);
      expect(find.text('\$500.00'), findsWidgets);
    });

    testWidgets('lists the merged history with a pending-record status',
        (tester) async {
      await pumpScreen(tester);

      // "All" filter: both credit sales and the payment are listed together.
      // The ledger is newest-first, so the oldest card may sit below the
      // viewport; assert on the full built list instead of only the on-stage
      // portion.
      expect(find.text('Sugar', skipOffstage: false), findsOneWidget);
      expect(find.text('Coffee', skipOffstage: false), findsOneWidget);
      expect(find.text('Cash'), findsOneWidget);
      // The device-only sale shows its sync status.
      expect(find.text('Waiting for internet'), findsOneWidget);
    });

    testWidgets('filters the history between All, Credit, and Payments',
        (tester) async {
      await pumpScreen(tester);

      expect(find.text('All'), findsOneWidget);
      expect(find.text('Credit'), findsOneWidget);
      expect(find.text('Payments'), findsOneWidget);

      // Credit filter keeps sales, hides the payment.
      await tester.tap(find.text('Credit'));
      await tester.pumpAndSettle();
      expect(find.text('Sugar'), findsOneWidget);
      expect(find.text('Coffee'), findsOneWidget);
      expect(find.text('Cash'), findsNothing);

      // Payments filter shows the payment and hides the sales.
      await tester.tap(find.text('Payments'));
      await tester.pumpAndSettle();
      expect(find.text('Sugar'), findsNothing);
      expect(find.text('Coffee'), findsNothing);
      expect(find.text('Cash'), findsOneWidget);
      expect(find.text('Waiting for internet'), findsNothing);
    });

    testWidgets('shows a per-filter empty state when nothing matches',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerDetailScreen(
            shop: const ShopAccount(id: 'shop-1', name: 'Abebe Mart'),
            customer: ShopCustomer(
              key: 'phone:251900000000',
              name: 'Kebede',
              phone: '0900000000',
              transactions: [],
              payments: [],
            ),
            translate: (key) => key,
            transactionService: TransactionService(client),
            notificationService: NotificationService(client),
            syncService: sync,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No entries yet'), findsOneWidget);

      await tester.tap(find.text('Credit'));
      await tester.pumpAndSettle();
      expect(find.text('No sales for this customer yet'), findsOneWidget);

      await tester.tap(find.text('Payments'));
      await tester.pumpAndSettle();
      expect(find.text('No payments recorded yet'), findsOneWidget);
    });
  });
}
