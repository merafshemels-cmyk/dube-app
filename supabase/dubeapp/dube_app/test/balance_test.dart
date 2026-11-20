import 'package:dube_app/models/balance.dart';
import 'package:dube_app/models/ledger.dart';
import 'package:dube_app/models/local_payment.dart';
import 'package:dube_app/models/local_transaction.dart';
import 'package:dube_app/screens/credit_dashboard.dart';
import 'package:dube_app/services/transaction_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('calculateBalance', () {
    test('zero balance: no records at all', () {
      final summary = calculateBalance(credits: [], payments: []);

      expect(summary.totalCreditSales, 0);
      expect(summary.totalPayments, 0);
      expect(summary.outstanding, 0);
      expect(summary.hasOutstanding, isFalse);
    });

    test('zero balance: a payment on an empty ledger stays at zero', () {
      final summary = calculateBalance(
        credits: [],
        payments: [const BalanceItem(id: 'p1', amount: 50)],
      );

      expect(summary.outstanding, 0);
    });

    test('one credit', () {
      final summary = calculateBalance(
        credits: [const BalanceItem(id: 'c1', amount: 100)],
        payments: [],
      );

      expect(summary.totalCreditSales, 100);
      expect(summary.totalPayments, 0);
      expect(summary.outstanding, 100);
    });

    test('multiple credits', () {
      final summary = calculateBalance(
        credits: const [
          BalanceItem(id: 'c1', amount: 100),
          BalanceItem(id: 'c2', amount: 200),
        ],
        payments: [],
      );

      expect(summary.totalCreditSales, 300);
      expect(summary.outstanding, 300);
    });

    test('partial payment', () {
      final summary = calculateBalance(
        credits: [const BalanceItem(id: 'c1', amount: 500)],
        payments: [const BalanceItem(id: 'p1', amount: 200)],
      );

      expect(summary.totalCreditSales, 500);
      expect(summary.totalPayments, 200);
      expect(summary.outstanding, 300);
    });

    test('full payment brings the balance to zero', () {
      final summary = calculateBalance(
        credits: [const BalanceItem(id: 'c1', amount: 500)],
        payments: [const BalanceItem(id: 'p1', amount: 500)],
      );

      expect(summary.outstanding, 0);
      expect(summary.hasOutstanding, isFalse);
    });

    test('multiple payments', () {
      final summary = calculateBalance(
        credits: [const BalanceItem(id: 'c1', amount: 1000)],
        payments: const [
          BalanceItem(id: 'p1', amount: 400),
          BalanceItem(id: 'p2', amount: 350),
        ],
      );

      expect(summary.totalPayments, 750);
      expect(summary.outstanding, 250);
    });

    test('overpayment never produces a negative balance', () {
      final summary = calculateBalance(
        credits: [const BalanceItem(id: 'c1', amount: 300)],
        payments: [const BalanceItem(id: 'p1', amount: 500)],
      );

      expect(summary.outstanding, 0);
    });

    test('duplicate retry: the same credit listed twice is counted once', () {
      final summary = calculateBalance(
        credits: const [
          BalanceItem(id: 'dup-1', amount: 100),
          BalanceItem(id: 'dup-1', amount: 100),
          BalanceItem(id: 'c2', amount: 200),
        ],
        payments: [],
      );

      expect(summary.totalCreditSales, 300);
      expect(summary.outstanding, 300);
    });

    test('duplicate retry: the same payment listed twice is counted once', () {
      final summary = calculateBalance(
        credits: [const BalanceItem(id: 'c1', amount: 1000)],
        payments: const [
          BalanceItem(id: 'dup-p', amount: 400),
          BalanceItem(id: 'dup-p', amount: 400),
          BalanceItem(id: 'p2', amount: 100),
        ],
      );

      expect(summary.totalPayments, 500);
      expect(summary.outstanding, 500);
    });

    test('a customer balance only ever counts that customer\'s own records', () {
      final a = calculateBalance(
        credits: [const BalanceItem(id: 'a1', amount: 1000)],
        payments: [const BalanceItem(id: 'a2', amount: 600)],
      );
      final b = calculateBalance(
        credits: [const BalanceItem(id: 'b1', amount: 50)],
        payments: const [
          BalanceItem(id: 'b2', amount: 30),
          BalanceItem(id: 'b3', amount: 20),
        ],
      );

      expect(a.outstanding, 400);
      expect(b.outstanding, 0);
    });
  });

  group('ShopCustomer', () {
    Map<String, dynamic> txnRow({
      required String id,
      required double totalPrice,
      String status = 'unpaid',
      DateTime? createdAt,
    }) {
      return {
        'id': id,
        'shop_id': 'shop-1',
        'customer_id': null,
        'customer_name': 'Abebe',
        'customer_phone': '251911111111',
        'product_name': 'Rice',
        'quantity': 1,
        'unit_price': totalPrice,
        'total_price': totalPrice,
        'payment_status': status,
        'due_date': null,
        'paid_at': null,
        'created_at': (createdAt ?? DateTime(2026, 1, 1))
            .toUtc()
            .toIso8601String(),
        'notes': null,
      };
    }

    PaymentRecord pay({
      required String id,
      required double amount,
      DateTime? createdAt,
    }) {
      return PaymentRecord(
        id: id,
        shopId: 'shop-1',
        customerName: 'Abebe',
        customerPhone: '251911111111',
        amount: amount,
        paymentMethod: PaymentMethod.cash,
        createdAt: createdAt ?? DateTime(2026, 1, 2),
      );
    }

    test('balance delegates to the centralized formula', () {
      final customer = ShopCustomer(
        key: 'phone:251911111111',
        name: 'Abebe',
        phone: '251911111111',
        transactions: [
          TransactionRecord.fromRow(txnRow(id: 't1', totalPrice: 100)),
          TransactionRecord.fromRow(
            txnRow(id: 't2', totalPrice: 200, createdAt: DateTime(2026, 1, 3)),
          ),
        ],
        payments: [
          pay(id: 'p1', amount: 150, createdAt: DateTime(2026, 1, 4)),
        ],
      );

      expect(customer.totalSales, 300);
      expect(customer.totalPaid, 150);
      expect(customer.outstandingBalance, 150);
      expect(customer.balance.totalCreditSales, 300);
      expect(customer.balance.totalPayments, 150);
      expect(customer.balance.outstanding, 150);
    });

    test(
        'offline records count: a pending local sale affects the displayed '
        'local balance', () {
      final pending = TransactionRecord.fromLocal(
        LocalTransaction(
          localTransactionId: 'local-1',
          shopId: 'shop-1',
          customerName: 'Abebe',
          customerPhone: '251911111111',
          productName: 'Sugar',
          quantity: 1,
          unitPrice: 200,
          totalPrice: 200,
          createdAt: DateTime(2026, 1, 3),
          syncStatus: SyncStatus.pendingSync,
          retryCount: 0,
        ),
      );
      final customer = ShopCustomer(
        key: 'phone:251911111111',
        name: 'Abebe',
        phone: '251911111111',
        transactions: [
          TransactionRecord.fromRow(txnRow(id: 't1', totalPrice: 100)),
          pending,
        ],
        payments: [
          pay(id: 'p1', amount: 150, createdAt: DateTime(2026, 1, 4)),
        ],
      );

      expect(pending.isLocalOnly, isTrue);
      expect(customer.totalSales, 300);
      expect(customer.totalPaid, 150);
      expect(customer.outstandingBalance, 150);
    });

    test('synchronized records count exactly like pending ones', () {
      final synced = TransactionRecord.fromRow(
        txnRow(id: 't1', totalPrice: 100),
      );
      expect(synced.isLocalOnly, isFalse);

      final customer = ShopCustomer(
        key: 'phone:251911111111',
        name: 'Abebe',
        phone: '251911111111',
        transactions: [synced],
        payments: [],
      );

      expect(customer.outstandingBalance, 100);
    });

    test('duplicate retry: duplicate rows in the customer are counted once', () {
      final sale = TransactionRecord.fromRow(txnRow(id: 'dup-1', totalPrice: 100));
      final payment = pay(id: 'dup-p', amount: 40);
      final customer = ShopCustomer(
        key: 'phone:251911111111',
        name: 'Abebe',
        phone: '251911111111',
        transactions: [sale, sale],
        payments: [payment, payment],
      );

      expect(customer.totalSales, 100);
      expect(customer.totalPaid, 40);
      expect(customer.outstandingBalance, 60);
    });
  });

  group('ledger consistency', () {
    test('every ledger balance equals the centralized formula for its prefix',
        () {
      final entries = buildLedger(
        credits: const ['Rice', 'Sugar'],
        payments: const [0],
        creditDate: (c) => c == 'Rice'
            ? DateTime(2026, 1, 1)
            : DateTime(2026, 1, 3),
        creditAmount: (c) => c == 'Rice' ? 700 : 500,
        paymentDate: (_) => DateTime(2026, 1, 2),
        paymentAmount: (_) => 300,
      );

      expect(entries.map((e) => e.balance).toList(), [700, 400, 900]);
      expect(
        calculateBalance(
          credits: [const BalanceItem(id: 'c1', amount: 700)],
          payments: [],
        ).outstanding,
        entries[0].balance,
      );
      expect(
        calculateBalance(
          credits: [const BalanceItem(id: 'c1', amount: 700)],
          payments: [const BalanceItem(id: 'p1', amount: 300)],
        ).outstanding,
        entries[1].balance,
      );
      expect(
        calculateBalance(
          credits: const [
            BalanceItem(id: 'c1', amount: 700),
            BalanceItem(id: 'c2', amount: 500),
          ],
          payments: [const BalanceItem(id: 'p1', amount: 300)],
        ).outstanding,
        entries[2].balance,
      );
    });

    test('a payment recorded before any credit still agrees with the balance',
        () {
      final entries = buildLedger(
        credits: const ['Rice'],
        payments: const [0],
        creditDate: (_) => DateTime(2026, 1, 2),
        creditAmount: (_) => 100,
        paymentDate: (_) => DateTime(2026, 1, 1),
        paymentAmount: (_) => 150,
      );

      final summary = calculateBalance(
        credits: [const BalanceItem(id: 'c1', amount: 100)],
        payments: [const BalanceItem(id: 'p1', amount: 150)],
      );

      expect(entries.map((e) => e.balance).toList(), [0, 0]);
      expect(entries.last.balance, summary.outstanding);
      expect(summary.outstanding, 0);
    });
  });

  group('payment screen', () {
    testWidgets(
        'ReceivePaymentSheet shows the centralized outstanding and rejects '
        'overpayment', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      builder: (_) => ReceivePaymentSheet(
                        translate: (key) => key,
                        outstandingBalance: 500,
                        onSubmit: (name, phone, amount, method, notes) async {
                          return PaymentRecord(
                            id: 'p-test',
                            shopId: 'shop-1',
                            customerName: name,
                            customerPhone: phone,
                            amount: amount,
                            paymentMethod: method,
                            createdAt: DateTime(2026, 1, 5),
                            notes: notes,
                          );
                        },
                      ),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text(r'$500.00'), findsOneWidget);

      final amountField = find.byType(TextFormField).at(2);
      await tester.enterText(amountField, '600');
      await tester.ensureVisible(find.text('Record payment'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record payment'));
      await tester.pumpAndSettle();

      expect(
        find.text('Payment cannot exceed the outstanding balance'),
        findsOneWidget,
      );
    });
  });
}
