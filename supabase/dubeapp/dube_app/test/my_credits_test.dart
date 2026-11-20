import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:dube_app/models/local_payment.dart';
import 'package:dube_app/models/local_transaction.dart';
import 'package:dube_app/screens/my_credits.dart';
import 'package:dube_app/services/auth_service.dart';
import 'package:dube_app/services/transaction_service.dart';

/// A TransactionService whose customer-facing fetches return scripted data,
/// so the screen can be pumped without a Supabase backend. Only the fetch
/// methods used by the customer screen are overridden.
class _FakeTransactionService extends TransactionService {
  _FakeTransactionService()
      : super(
          SupabaseClient(
            'https://example.supabase.co',
            'anon-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
          ),
        );

  List<MyTransaction> transactions = [];
  List<MyPayment> payments = [];

  @override
  Future<List<MyTransaction>> fetchMyTransactions() async => transactions;

  @override
  Future<List<MyPayment>> fetchMyPayments() async => payments;
}

MyTransaction txn({
  required String id,
  required String product,
  required double total,
  required DateTime createdAt,
  bool paid = false,
  SyncStatus sync = SyncStatus.synced,
}) {
  return MyTransaction(
    id: id,
    shopName: 'Abebe Mart',
    customerName: 'Kebede',
    customerPhone: '0912345678',
    productName: product,
    quantity: 1,
    unitPrice: total,
    totalPrice: total,
    status: paid ? PaymentStatus.paid : PaymentStatus.unpaid,
    createdAt: createdAt,
    syncStatus: sync,
  );
}

MyPayment pay({
  required String id,
  required double amount,
  required DateTime createdAt,
  SyncStatus sync = SyncStatus.synced,
}) {
  return MyPayment(
    id: id,
    shopName: 'Abebe Mart',
    customerName: 'Kebede',
    customerPhone: '0912345678',
    amount: amount,
    paymentMethod: PaymentMethod.cash,
    createdAt: createdAt,
    syncStatus: sync,
  );
}

void main() {
  Future<StreamController<void>> pumpMyCredits(
    WidgetTester tester,
    _FakeTransactionService service, {
    StreamController<void>? updates,
  }) async {
    final controller = updates ?? StreamController<void>.broadcast();
    addTearDown(controller.close);
    await tester.pumpWidget(
      MaterialApp(
        home: MyCreditsScreen(
          user: const AppUser(
            id: 'user-1',
            fullName: 'Kebede',
            phone: '0912345678',
            role: AppRole.customer,
          ),
          translate: (key) => key,
          transactionService: service,
          realtimeUpdates: controller.stream,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('shows the empty state when there is no history yet',
      (tester) async {
    final service = _FakeTransactionService();
    await pumpMyCredits(tester, service);

    expect(
      find.text('No credit or payment history yet.'),
      findsOneWidget,
    );
    expect(find.text('Your balance'), findsNothing);
  });

  testWidgets('merges sales and payments newest-first', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final service = _FakeTransactionService()
      ..transactions = [
        txn(id: 't1', product: 'Sugar', total: 500, createdAt: DateTime(2026, 1, 1, 10)),
        txn(id: 't2', product: 'Coffee', total: 200, createdAt: DateTime(2026, 1, 2, 10)),
      ]
      ..payments = [
        pay(id: 'p1', amount: 200, createdAt: DateTime(2026, 1, 3, 10)),
      ];
    await pumpMyCredits(tester, service);

    final paymentButtonY = tester.getTopLeft(find.text('View receipt')).dy;
    final coffeeY = tester.getTopLeft(find.text('Coffee')).dy;
    final sugarY = tester.getTopLeft(find.text('Sugar')).dy;

    // Newest first: the Jan 3 payment, then Jan 2, then Jan 1.
    expect(paymentButtonY, lessThan(coffeeY));
    expect(coffeeY, lessThan(sugarY));
  });

  testWidgets('shows the sync status on every ledger card', (tester) async {
    final service = _FakeTransactionService()
      ..transactions = [
        txn(id: 't1', product: 'Sugar', total: 500, createdAt: DateTime(2026, 1, 1)),
      ]
      ..payments = [
        pay(
          id: 'p1',
          amount: 100,
          createdAt: DateTime(2026, 1, 2),
          sync: SyncStatus.pendingSync,
        ),
      ];
    await pumpMyCredits(tester, service);

    // The confirmed sale shows "Synced"; the local-only payment shows the
    // pending marker on its card.
    expect(find.text('Synced'), findsOneWidget);
    expect(find.text('Waiting for internet'), findsOneWidget);
  });

  testWidgets('opens a receipt from a payment card', (tester) async {
    final service = _FakeTransactionService()
      ..payments = [
        pay(id: 'p1', amount: 200, createdAt: DateTime(2026, 1, 3)),
      ];
    await pumpMyCredits(tester, service);

    await tester.tap(find.text('View receipt'));
    await tester.pumpAndSettle();

    expect(find.text('Receipt'), findsNWidgets(2));
    expect(find.text('DUBE'), findsOneWidget);
    expect(find.text('Remaining balance'), findsOneWidget);
    expect(find.text('Outstanding balance'), findsOneWidget);
  });

  testWidgets('realtimeUpdates stream reloads the ledger', (tester) async {
    final service = _FakeTransactionService();
    final controller = StreamController<void>.broadcast();
    addTearDown(controller.close);

    await pumpMyCredits(tester, service, updates: controller);
    expect(find.text('No credit or payment history yet.'), findsOneWidget);

    service.transactions = [
      txn(id: 't1', product: 'Sugar', total: 500, createdAt: DateTime(2026, 1, 1)),
    ];
    controller.add(null);
    await tester.pumpAndSettle();

    expect(find.text('Sugar'), findsOneWidget);
    expect(find.text('No credit or payment history yet.'), findsNothing);

    // Let the arrival snackbar expire so no timers are left pending.
    await tester.pump(const Duration(seconds: 5));
  });
}
