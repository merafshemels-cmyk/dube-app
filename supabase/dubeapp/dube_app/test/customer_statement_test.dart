import 'package:dube_app/models/customer_statement.dart';
import 'package:dube_app/models/local_payment.dart';
import 'package:dube_app/screens/shopkeeper/customer_details_screen.dart';
import 'package:dube_app/services/transaction_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final generatedAt = DateTime(2026, 8, 13, 14, 30);

  Map<String, dynamic> txnRow({
    required String id,
    required String product,
    required double unitPrice,
    DateTime? createdAt,
    double qty = 1,
  }) {
    return {
      'id': id,
      'shop_id': 'shop-1',
      'customer_id': null,
      'customer_name': 'Abebe Kebede',
      'customer_phone': '251911111111',
      'product_name': product,
      'quantity': qty,
      'unit_price': unitPrice,
      'total_price': qty * unitPrice,
      'payment_status': 'unpaid',
      'due_date': null,
      'paid_at': null,
      'created_at': (createdAt ?? DateTime(2026, 1, 1)).toIso8601String(),
      'notes': null,
    };
  }

  PaymentRecord pay({
    required String id,
    required double amount,
    DateTime? createdAt,
    PaymentMethod method = PaymentMethod.cash,
    String? notes,
  }) {
    return PaymentRecord(
      id: id,
      shopId: 'shop-1',
      customerName: 'Abebe Kebede',
      customerPhone: '251911111111',
      amount: amount,
      paymentMethod: method,
      createdAt: createdAt ?? DateTime(2026, 1, 3, 12, 0),
      notes: notes,
    );
  }

  ShopCustomer fullCustomer() => ShopCustomer(
        key: 'phone:251911111111',
        name: 'Abebe Kebede',
        phone: '251911111111',
        transactions: [
          TransactionRecord.fromRow(
            txnRow(
              id: 't1',
              product: 'Rice',
              unitPrice: 100,
              createdAt: DateTime(2026, 1, 1, 10, 0),
            ),
          ),
          TransactionRecord.fromRow(
            txnRow(
              id: 't2',
              product: 'Sugar',
              unitPrice: 75,
              qty: 2,
              createdAt: DateTime(2026, 1, 5, 15, 30),
            ),
          ),
        ],
        payments: [
          pay(
            id: 'p1',
            amount: 100,
            createdAt: DateTime(2026, 1, 3, 12, 0),
            notes: 'Partial payment',
          ),
          pay(
            id: 'p2',
            amount: 50,
            createdAt: DateTime(2026, 1, 6, 9, 15),
            method: PaymentMethod.other,
          ),
        ],
      );

  CustomerStatement build({
    StatementKind kind = StatementKind.balanceSummary,
    ShopCustomer? customer,
    String shopName = 'Addis General Store',
  }) {
    return const CustomerStatementBuilder().build(
      kind: kind,
      shopName: shopName,
      customer: customer ?? fullCustomer(),
      generatedAt: generatedAt,
    );
  }

  group('balance summary', () {
    test('totals come from the centralized balance', () {
      final statement = build();

      expect(statement.kind, StatementKind.balanceSummary);
      expect(statement.text, contains('DUBE - Balance Summary'));
      expect(statement.text, contains('Shop: Addis General Store'));
      expect(statement.text, contains('Customer: Abebe Kebede'));
      expect(statement.text, contains('Date: ነሐሴ 7, 2018 ዓ.ም 2:30 PM'));
      expect(statement.text, contains('Total credit: ETB 250'));
      expect(statement.text, contains('Total payments: ETB 150'));
      expect(statement.text, contains('Outstanding balance: ETB 100'));

      expect(statement.recipient, '251911111111');
      expect(statement.hasRecipient, isTrue);
      expect(statement.smsEstimate.charset, SmsCharset.unicode);
    });

    test('sales are not listed individually in the summary', () {
      final statement = build();
      expect(statement.text, isNot(contains('SALES')));
      expect(statement.text, isNot(contains('PAYMENTS')));
    });
  });

  group('full statement', () {
    test('lists every sale and payment, line by line', () {
      final statement = build(kind: StatementKind.fullStatement);

      expect(statement.kind, StatementKind.fullStatement);
      expect(statement.text, contains('DUBE - Full Statement'));
      expect(statement.text, contains('SALES'));
      expect(statement.text, contains('PAYMENTS'));
      expect(
        statement.text,
        contains('ታኅሣሥ 23, 2018 ዓ.ም 10:00 AM Rice 1 x 100 = ETB 100'),
      );
      expect(
        statement.text,
        contains('ታኅሣሥ 27, 2018 ዓ.ም 3:30 PM Sugar 2 x 75 = ETB 150'),
      );
      expect(
        statement.text,
        contains('ታኅሣሥ 25, 2018 ዓ.ም 12:00 PM ETB 100 CASH - Partial payment'),
      );
      expect(
        statement.text,
        contains('ታኅሣሥ 28, 2018 ዓ.ም 9:15 AM ETB 50 OTHER'),
      );
      expect(statement.text, contains('Total credit: ETB 250'));
      expect(statement.text, contains('Total payments: ETB 150'));
      expect(statement.text, contains('Outstanding balance: ETB 100'));
    });

    test('repeated products on different dates stay separate', () {
      final customer = ShopCustomer(
        key: 'phone:251911111111',
        name: 'Abebe Kebede',
        phone: '251911111111',
        transactions: [
          TransactionRecord.fromRow(
            txnRow(
              id: 's1',
              product: 'Sugar',
              unitPrice: 100,
              createdAt: DateTime(2026, 2, 1, 9, 0),
            ),
          ),
          TransactionRecord.fromRow(
            txnRow(
              id: 's2',
              product: 'Sugar',
              unitPrice: 100,
              createdAt: DateTime(2026, 2, 10, 17, 0),
            ),
          ),
        ],
      );

      final statement = const CustomerStatementBuilder().build(
        kind: StatementKind.fullStatement,
        shopName: 'Addis General Store',
        customer: customer,
        generatedAt: generatedAt,
      );

      expect('Sugar'.allMatches(statement.text).length, 2);
      expect(
        statement.text,
        contains('ጥር 24, 2018 ዓ.ም 9:00 AM Sugar 1 x 100 = ETB 100'),
      );
      expect(
        statement.text,
        contains('የካቲት 3, 2018 ዓ.ም 5:00 PM Sugar 1 x 100 = ETB 100'),
      );
    });

    test('totals agree with the centralized balance formula', () {
      final customer = fullCustomer();
      final statement = const CustomerStatementBuilder().build(
        kind: StatementKind.fullStatement,
        shopName: 'Addis General Store',
        customer: customer,
        generatedAt: generatedAt,
      );

      expect(customer.totalSales, 250);
      expect(customer.totalPaid, 150);
      expect(customer.outstandingBalance, 100);
      expect(statement.text, contains('Total credit: ETB 250'));
      expect(statement.text, contains('Total payments: ETB 150'));
      expect(statement.text, contains('Outstanding balance: ETB 100'));
    });

    test('sections are omitted when there is nothing to list', () {
      final empty = const CustomerStatementBuilder().build(
        kind: StatementKind.fullStatement,
        shopName: 'Addis General Store',
        customer: ShopCustomer(
          key: 'phone:251911111111',
          name: 'Abebe Kebede',
          phone: '251911111111',
          transactions: const [],
        ),
        generatedAt: generatedAt,
      );

      expect(empty.text, isNot(contains('SALES')));
      expect(empty.text, isNot(contains('PAYMENTS')));
      expect(empty.text, contains('Total credit: ETB 0'));
      expect(empty.text, contains('Total payments: ETB 0'));
      expect(empty.text, contains('Outstanding balance: ETB 0'));

      final onlyPayments = const CustomerStatementBuilder().build(
        kind: StatementKind.fullStatement,
        shopName: 'Addis General Store',
        customer: ShopCustomer(
          key: 'phone:251911111111',
          name: 'Abebe Kebede',
          phone: '251911111111',
          transactions: const [],
          payments: [
            pay(id: 'p1', amount: 40, createdAt: DateTime(2026, 3, 1, 8, 0)),
          ],
        ),
        generatedAt: generatedAt,
      );
      expect(onlyPayments.text, isNot(contains('SALES')));
      expect(onlyPayments.text, contains('PAYMENTS'));
      expect(onlyPayments.text, contains('የካቲት 22, 2018 ዓ.ም 8:00 AM ETB 40 CASH'));
    });

    test('missing shop and customer names drop their identity lines', () {
      final statement = const CustomerStatementBuilder().build(
        kind: StatementKind.balanceSummary,
        shopName: '   ',
        customer: ShopCustomer(
          key: 'phone:251911111111',
          name: '',
          phone: '251911111111',
          transactions: const [],
        ),
        generatedAt: generatedAt,
      );

      expect(statement.text, isNot(contains('Shop:')));
      expect(statement.text, isNot(contains('Customer:')));
      expect(statement.text, contains('Date: ነሐሴ 7, 2018 ዓ.ም 2:30 PM'));
    });

    test('non-Latin names push the statement into the unicode charset', () {
      final statement = const CustomerStatementBuilder().build(
        kind: StatementKind.balanceSummary,
        shopName: 'ደብር ካፌ',
        customer: ShopCustomer(
          key: 'phone:251911111111',
          name: 'አበበ',
          phone: '251911111111',
          transactions: const [],
        ),
        generatedAt: generatedAt,
      );

      expect(statement.smsEstimate.charset, SmsCharset.unicode);
    });
  });

  group('recipient validation', () {
    test('no usable phone number refuses to build a recipient', () {
      expect(CustomerStatementBuilder.recipientFor(''), isNull);
      expect(CustomerStatementBuilder.recipientFor('   '), isNull);
      expect(CustomerStatementBuilder.recipientFor('123'), isNull);
    });

    test('international and national formats normalize to 251...', () {
      expect(
        CustomerStatementBuilder.recipientFor('+251 911 234 567'),
        '251911234567',
      );
      expect(
        CustomerStatementBuilder.recipientFor('0912 345 678'),
        '251912345678',
      );
      expect(CustomerStatementBuilder.recipientFor('251911111111'), '251911111111');
    });
  });

  group('sms URI', () {
    test('pre-fills the normalized recipient and keeps the body intact', () {
      final body = 'DUBE - Balance Summary\nDate: Aug 13, 2026\n'
          'Outstanding balance: ETB 150';

      final uri = CustomerStatementBuilder.smsUri('0912 345 678', body);

      expect(uri.scheme, 'sms');
      expect(uri.path, '251912345678');
      expect(uri.queryParameters['body'], body);
    });

    test('round-trips newlines, separators and Amharic text', () {
      final body = 'ደብር ካፌ\nTotal credit: ETB 1,500\nqty 2 x 75 = ETB 150';

      final uri = CustomerStatementBuilder.smsUri('251911111111', body);

      expect(uri.queryParameters['body'], body);
    });
  });

  group('SmsEstimate', () {
    test('short GSM-7 messages stay in a single segment', () {
      final estimate = CustomerStatementBuilder.estimate('Hello Dube');
      expect(estimate.charset, SmsCharset.gsm7);
      expect(estimate.length, 'Hello Dube'.length);
      expect(estimate.segmentCount, 1);
      expect(estimate.isLong, isFalse);
    });

    test('messages over 160 GSM-7 characters are marked long', () {
      final estimate = CustomerStatementBuilder.estimate('A' * 200);
      expect(estimate.charset, SmsCharset.gsm7);
      expect(estimate.segmentCount, 2);
      expect(estimate.isLong, isTrue);
    });

    test('Unicode messages use the 70-character budget', () {
      final short = CustomerStatementBuilder.estimate('ደ' * 60);
      expect(short.charset, SmsCharset.unicode);
      expect(short.segmentCount, 1);
      expect(short.isLong, isFalse);

      final long = CustomerStatementBuilder.estimate('ደ' * 80);
      expect(long.charset, SmsCharset.unicode);
      expect(long.segmentCount, 2);
      expect(long.isLong, isTrue);
    });

    test('GSM-7 extension characters count double', () {
      final estimate = CustomerStatementBuilder.estimate('A €');
      expect(estimate.charset, SmsCharset.gsm7);
      expect(estimate.length, 4);
      expect(estimate.isLong, isFalse);
    });
  });

  group('send to customer flow', () {
    Future<void> pumpDetails(WidgetTester tester, ShopCustomer customer) async {
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: CustomerDetailsScreen(
            customer: customer,
            shop: const ShopAccount(id: 'shop-1', name: 'Addis General Store'),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('opens the composer choices and reviews before sending',
        (tester) async {
      await pumpDetails(tester, fullCustomer());

      expect(find.text('Send to customer'), findsOneWidget);
      await tester.tap(find.text('Send to customer'));
      await tester.pumpAndSettle();

      expect(find.text('Balance Summary'), findsOneWidget);
      expect(find.text('Full Statement'), findsOneWidget);

      await tester.tap(find.text('Balance Summary'));
      await tester.pumpAndSettle();

      expect(find.text('Review statement'), findsOneWidget);
      expect(find.text('To: +251911111111'), findsOneWidget);
      expect(find.text('Send via SMS'), findsOneWidget);
      expect(find.textContaining('Outstanding balance: ETB 100'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Review statement'), findsNothing);
    });

    testWidgets('blocks a customer without a phone number', (tester) async {
      final noPhone = ShopCustomer(
        key: 'phone:',
        name: 'Abebe Kebede',
        phone: '',
        transactions: const [],
      );
      await pumpDetails(tester, noPhone);

      await tester.tap(find.text('Send to customer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Balance Summary'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'This customer has no valid phone number to send a message to.',
        ),
        findsOneWidget,
      );

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });
}