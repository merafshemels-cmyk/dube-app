import 'package:dube_app/models/local_payment.dart';
import 'package:dube_app/models/local_transaction.dart';
import 'package:dube_app/models/shop_metrics.dart';
import 'package:dube_app/services/transaction_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('reportRangeFor', () {
    final now = DateTime(2026, 8, 13, 15, 30);

    test('daily is the current local day', () {
      final range = reportRangeFor(ReportPeriod.daily, now);
      expect(range.start, DateTime(2026, 8, 13));
      expect(range.end, DateTime(2026, 8, 14));
      expect(range.contains(DateTime(2026, 8, 13, 0, 0)), isTrue);
      expect(range.contains(DateTime(2026, 8, 13, 23, 59, 59)), isTrue);
      expect(range.contains(DateTime(2026, 8, 12, 23, 59, 59)), isFalse);
      expect(range.contains(DateTime(2026, 8, 14, 0, 0)), isFalse);
    });

    test('weekly is the trailing 7 days including today', () {
      final range = reportRangeFor(ReportPeriod.weekly, now);
      expect(range.start, DateTime(2026, 8, 7));
      expect(range.end, DateTime(2026, 8, 14));
      expect(range.contains(DateTime(2026, 8, 7, 0, 0)), isTrue);
      expect(range.contains(DateTime(2026, 8, 6, 23, 59, 59)), isFalse);
      expect(range.contains(DateTime(2026, 8, 13, 23, 59, 59)), isTrue);
    });

    test('monthly is the current calendar month', () {
      final range = reportRangeFor(ReportPeriod.monthly, now);
      expect(range.start, DateTime(2026, 8, 1));
      expect(range.end, DateTime(2026, 9, 1));
      expect(range.contains(DateTime(2026, 7, 31)), isFalse);
      expect(range.contains(DateTime(2026, 8, 31, 23, 59, 59)), isTrue);
      expect(range.contains(DateTime(2026, 9, 1)), isFalse);
    });

    test('monthly range correctly handles December (year rollover)', () {
      final range = reportRangeFor(
        ReportPeriod.monthly,
        DateTime(2026, 12, 5),
      );
      expect(range.start, DateTime(2026, 12, 1));
      expect(range.end, DateTime(2027, 1, 1));
      expect(range.contains(DateTime(2026, 12, 31)), isTrue);
      expect(range.contains(DateTime(2027, 1, 1)), isFalse);
    });
  });

  group('computeShopMetrics', () {
    final today = DateTime(2026, 8, 13);
    final now = DateTime(2026, 8, 13, 12, 0);

    TransactionRecord txn({
      required String id,
      required DateTime createdAt,
      double totalPrice = 100,
      SyncStatus sync = SyncStatus.synced,
    }) {
      return TransactionRecord(
        id: id,
        shopId: 'shop-1',
        customerName: 'Abebe',
        customerPhone: '251911111111',
        productName: 'Rice',
        quantity: 1,
        unitPrice: totalPrice,
        totalPrice: totalPrice,
        status: PaymentStatus.unpaid,
        createdAt: createdAt,
        syncStatus: sync,
      );
    }

    PaymentRecord pay({
      required String id,
      required DateTime createdAt,
      double amount = 50,
      SyncStatus sync = SyncStatus.synced,
    }) {
      return PaymentRecord(
        id: id,
        shopId: 'shop-1',
        customerName: 'Abebe',
        customerPhone: '251911111111',
        amount: amount,
        paymentMethod: PaymentMethod.cash,
        createdAt: createdAt,
        syncStatus: sync,
      );
    }

    ShopCustomer customer({
      String phone = '251911111111',
      String name = 'Abebe',
      List<TransactionRecord> transactions = const [],
      List<PaymentRecord> payments = const [],
    }) {
      return ShopCustomer(
        key: 'phone:$phone',
        name: name,
        phone: phone,
        transactions: transactions,
        payments: payments,
      );
    }

    test('today totals only include records created today', () {
      final metrics = computeShopMetrics(
        transactions: [
          txn(id: 't1', createdAt: today, totalPrice: 100),
          txn(id: 't2', createdAt: today.add(const Duration(hours: 2)), totalPrice: 50),
          txn(id: 't3', createdAt: today.subtract(const Duration(days: 1)), totalPrice: 999),
        ],
        payments: [
          pay(id: 'p1', createdAt: today, amount: 40),
          pay(id: 'p2', createdAt: today.subtract(const Duration(days: 3)), amount: 999),
        ],
        customers: [customer(transactions: const [])],
        now: now,
      );

      expect(metrics.todayCredit, 150);
      expect(metrics.todayPayments, 40);
    });

    test('duplicate ids (queued retry + confirmed row) are counted once', () {
      final metrics = computeShopMetrics(
        transactions: [
          txn(id: 'dup', createdAt: today, totalPrice: 100),
          txn(id: 'dup', createdAt: today, totalPrice: 100),
        ],
        payments: [
          pay(id: 'p1', createdAt: today, amount: 30),
          pay(id: 'p1', createdAt: today, amount: 30),
        ],
        customers: [customer(transactions: const [])],
        now: now,
      );

      expect(metrics.todayCredit, 100);
      expect(metrics.todayPayments, 30);
    });

    test('outstanding uses the centralized formula and floors at zero', () {
      final metrics = computeShopMetrics(
        transactions: [
          txn(id: 't1', createdAt: today, totalPrice: 100),
          txn(id: 't2', createdAt: today, totalPrice: 200),
        ],
        payments: [
          pay(id: 'p1', createdAt: today, amount: 250),
          pay(id: 'p2', createdAt: today, amount: 9999),
        ],
        customers: [customer(transactions: const [])],
        now: now,
      );

      expect(metrics.outstanding, 0);
    });

    test('customersOwing counts only customers with a positive balance', () {
      final owing = customer(transactions: [
        txn(id: 't1', createdAt: today, totalPrice: 100),
      ]);
      final settled = customer(
        phone: '251922222222',
        name: 'Bekele',
        transactions: [
          txn(id: 't2', createdAt: today, totalPrice: 100),
        ],
        payments: [
          pay(id: 'p2', createdAt: today, amount: 100),
        ],
      );

      final metrics = computeShopMetrics(
        transactions: [...owing.transactions, ...settled.transactions],
        payments: [...settled.payments],
        customers: [owing, settled],
        now: now,
      );

      expect(metrics.customersOwing, 1);
    });

    test('pendingCount counts local-only transactions across all dates', () {
      final metrics = computeShopMetrics(
        transactions: [
          txn(id: 't1', createdAt: today, sync: SyncStatus.pendingSync),
          txn(id: 't2', createdAt: DateTime(2026, 1, 1), sync: SyncStatus.pendingSync),
          txn(id: 't3', createdAt: today),
        ],
        payments: [],
        customers: [customer(transactions: const [])],
        now: now,
      );

      expect(metrics.pendingCount, 2);
    });

    test('recent lists are sorted newest first and capped at recentLimit', () {
      final metrics = computeShopMetrics(
        transactions: [
          txn(id: 't1', createdAt: DateTime(2026, 8, 10)),
          txn(id: 't2', createdAt: DateTime(2026, 8, 12)),
          txn(id: 't3', createdAt: DateTime(2026, 8, 11)),
        ],
        payments: [
          pay(id: 'p1', createdAt: DateTime(2026, 8, 9)),
        ],
        customers: [customer(transactions: const [])],
        now: now,
        recentLimit: 2,
      );

      expect(
        metrics.recentCreditSales.map((t) => t.id).toList(),
        ['t2', 't3'],
      );
      expect(metrics.recentPayments.map((p) => p.id).toList(), ['p1']);
    });
  });

  group('computeShopReport', () {
    final now = DateTime(2026, 8, 13, 12, 0);

    TransactionRecord txn({
      required String id,
      required DateTime createdAt,
      double totalPrice = 100,
      SyncStatus sync = SyncStatus.synced,
    }) {
      return TransactionRecord(
        id: id,
        shopId: 'shop-1',
        customerName: 'Abebe',
        customerPhone: '251911111111',
        productName: 'Rice',
        quantity: 1,
        unitPrice: totalPrice,
        totalPrice: totalPrice,
        status: PaymentStatus.unpaid,
        createdAt: createdAt,
        syncStatus: sync,
      );
    }

    PaymentRecord pay({
      required String id,
      required DateTime createdAt,
      double amount = 50,
    }) {
      return PaymentRecord(
        id: id,
        shopId: 'shop-1',
        customerName: 'Abebe',
        customerPhone: '251911111111',
        amount: amount,
        paymentMethod: PaymentMethod.cash,
        createdAt: createdAt,
      );
    }

    test('daily report only aggregates today', () {
      final report = computeShopReport(
        transactions: [
          txn(id: 't1', createdAt: DateTime(2026, 8, 13, 9), totalPrice: 300),
          txn(id: 't2', createdAt: DateTime(2026, 8, 12), totalPrice: 500),
        ],
        payments: [
          pay(id: 'p1', createdAt: DateTime(2026, 8, 13, 10), amount: 100),
          pay(id: 'p2', createdAt: DateTime(2026, 8, 11), amount: 999),
        ],
        customers: [],
        period: ReportPeriod.daily,
        now: now,
      );

      expect(report.creditTotal, 300);
      expect(report.creditCount, 1);
      expect(report.paymentTotal, 100);
      expect(report.paymentCount, 1);
    });

    test('weekly report covers the trailing 7 days', () {
      final report = computeShopReport(
        transactions: [
          txn(id: 't7', createdAt: DateTime(2026, 8, 7, 0, 1), totalPrice: 10),
          txn(id: 't6', createdAt: DateTime(2026, 8, 6, 23, 59), totalPrice: 999),
          txn(id: 't13', createdAt: DateTime(2026, 8, 13, 23, 59), totalPrice: 20),
        ],
        payments: [],
        customers: [],
        period: ReportPeriod.weekly,
        now: now,
      );

      expect(report.creditCount, 2);
      expect(report.creditTotal, 30);
    });

    test('monthly report covers the whole calendar month', () {
      final report = computeShopReport(
        transactions: [
          txn(id: 't1', createdAt: DateTime(2026, 8, 1, 0, 1), totalPrice: 5),
          txn(id: 't31', createdAt: DateTime(2026, 8, 31, 23, 59), totalPrice: 6),
          txn(id: 'tJul', createdAt: DateTime(2026, 7, 31, 23, 59), totalPrice: 999),
          txn(id: 'tSep', createdAt: DateTime(2026, 9, 1, 0, 1), totalPrice: 999),
        ],
        payments: [],
        customers: [],
        period: ReportPeriod.monthly,
        now: now,
      );

      expect(report.creditTotal, 11);
      expect(report.creditCount, 2);
    });

    test('duplicate rows in the period are aggregated once', () {
      final report = computeShopReport(
        transactions: [
          txn(id: 'dup', createdAt: DateTime(2026, 8, 13), totalPrice: 100),
          txn(id: 'dup', createdAt: DateTime(2026, 8, 13), totalPrice: 100),
        ],
        payments: [
          pay(id: 'p-dup', createdAt: DateTime(2026, 8, 13), amount: 25),
          pay(id: 'p-dup', createdAt: DateTime(2026, 8, 13), amount: 25),
        ],
        customers: [],
        period: ReportPeriod.daily,
        now: now,
      );

      expect(report.creditTotal, 100);
      expect(report.paymentTotal, 25);
    });

    test('outstanding spans all history, not just the period', () {
      final report = computeShopReport(
        transactions: [
          txn(id: 't1', createdAt: DateTime(2026, 8, 13), totalPrice: 100),
          txn(id: 't2', createdAt: DateTime(2026, 1, 1), totalPrice: 400),
        ],
        payments: [
          pay(id: 'p1', createdAt: DateTime(2026, 8, 12), amount: 150),
        ],
        customers: [],
        period: ReportPeriod.daily,
        now: now,
      );

      expect(report.outstanding, 350);
    });

    test('pendingCount reports local-only rows inside the period', () {
      final report = computeShopReport(
        transactions: [
          txn(
            id: 'local',
            createdAt: DateTime(2026, 8, 13),
            sync: SyncStatus.pendingSync,
          ),
          txn(
            id: 'local-other-day',
            createdAt: DateTime(2026, 6, 1),
            sync: SyncStatus.pendingSync,
          ),
          txn(id: 'synced', createdAt: DateTime(2026, 8, 13)),
        ],
        payments: [],
        customers: [],
        period: ReportPeriod.daily,
        now: now,
      );

      expect(report.pendingCount, 1);
    });

    test('customersOwing uses per-customer balances', () {
      final report = computeShopReport(
        transactions: [
          txn(id: 't1', createdAt: DateTime(2026, 8, 13), totalPrice: 100),
        ],
        payments: [
          pay(id: 'p1', createdAt: DateTime(2026, 8, 13), amount: 100),
        ],
        customers: [
          ShopCustomer(
            key: 'phone:251911111111',
            name: 'Abebe',
            phone: '251911111111',
            transactions: [txn(id: 't1', createdAt: DateTime(2026, 8, 13), totalPrice: 100)],
            payments: [pay(id: 'p1', createdAt: DateTime(2026, 8, 13), amount: 100)],
          ),
        ],
        period: ReportPeriod.daily,
        now: now,
      );

      expect(report.customersOwing, 0);
    });
  });
}
