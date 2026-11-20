import 'balance.dart';
import '../services/transaction_service.dart';

/// A report aggregation window.
enum ReportPeriod { daily, weekly, monthly }

/// A half-open local-date window `[start, end)`.
///
/// `start` is the local midnight of the first included day; `end` is the
/// local midnight just after the last included day. Records are compared
/// against their local `createdAt`, so the window behaves correctly in the
/// device's own timezone.
class ReportRange {
  const ReportRange({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  bool contains(DateTime date) => !date.isBefore(start) && date.isBefore(end);

  /// A short human-readable label, e.g. `2026-08-13 – 2026-08-19`.
  String get label {
    String fmt(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final endDay = end.subtract(const Duration(milliseconds: 1));
    return '${fmt(start)} – ${fmt(endDay)}';
  }
}

/// Computes the local-date window for [period] ending on [now].
///
/// `daily` is the current local day. `weekly` is the trailing 7 days
/// (today plus the previous six days). `monthly` is the current calendar
/// month. Every window ends at the local midnight of the day after the last
/// included day.
ReportRange reportRangeFor(ReportPeriod period, DateTime now) {
  final day = DateTime(now.year, now.month, now.day);
  return switch (period) {
    ReportPeriod.daily => ReportRange(
        start: day,
        end: day.add(const Duration(days: 1)),
      ),
    ReportPeriod.weekly => ReportRange(
        start: day.subtract(const Duration(days: 6)),
        end: day.add(const Duration(days: 1)),
      ),
    ReportPeriod.monthly => ReportRange(
        start: DateTime(day.year, day.month),
        end: DateTime(day.year, day.month + 1),
      ),
  };
}

/// The shop-level metrics shown on the owner's dashboard.
///
/// Every figure is derived from the records passed in — which always include
/// the device's pending offline rows alongside the confirmed server rows — so
/// the dashboard, the reports, and the ledger can never disagree.
class ShopMetrics {
  const ShopMetrics({
    required this.todayCredit,
    required this.todayPayments,
    required this.outstanding,
    required this.customersOwing,
    required this.pendingCount,
    required this.recentCreditSales,
    required this.recentPayments,
  });

  /// Credit sales made during the current local day.
  final double todayCredit;

  /// Payments received during the current local day.
  final double todayPayments;

  /// Total outstanding credit, via the centralized [calculateBalance].
  final double outstanding;

  /// Customers whose outstanding balance is greater than zero.
  final int customersOwing;

  /// Records that only exist on this device and are still waiting for Supabase.
  final int pendingCount;

  /// The newest credit sales, most recent first.
  final List<TransactionRecord> recentCreditSales;

  /// The newest payments, most recent first.
  final List<PaymentRecord> recentPayments;
}

/// Computes the dashboard metrics for a shop from its records.
///
/// [now] drives the "today" window so tests can pin a fixed moment; the UI
/// passes `DateTime.now()` and every comparison is in local time.
ShopMetrics computeShopMetrics({
  required List<TransactionRecord> transactions,
  required List<PaymentRecord> payments,
  required List<ShopCustomer> customers,
  required DateTime now,
  int recentLimit = 10,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));

  var todayCredit = 0.0;
  final seenTodayCredit = <String>{};
  var pendingCount = 0;
  for (final txn in transactions) {
    if (txn.isLocalOnly) pendingCount++;
    if (txn.createdAt.isBefore(today) || !txn.createdAt.isBefore(tomorrow)) {
      continue;
    }
    if (seenTodayCredit.add(txn.id)) todayCredit += txn.totalPrice;
  }

  var todayPayments = 0.0;
  final seenTodayPayments = <String>{};
  for (final payment in payments) {
    if (payment.createdAt.isBefore(today) ||
        !payment.createdAt.isBefore(tomorrow)) {
      continue;
    }
    if (seenTodayPayments.add(payment.id)) todayPayments += payment.amount;
  }

  final balance = calculateBalance(
    credits: [
      for (final txn in transactions)
        BalanceItem(id: txn.id, amount: txn.totalPrice),
    ],
    payments: [
      for (final payment in payments) BalanceItem(id: payment.id, amount: payment.amount),
    ],
  );

  return ShopMetrics(
    todayCredit: todayCredit,
    todayPayments: todayPayments,
    outstanding: balance.outstanding,
    customersOwing: customers.where((c) => c.outstandingBalance > 0).length,
    pendingCount: pendingCount,
    recentCreditSales: _recentTransactions(transactions, recentLimit),
    recentPayments: _recentPayments(payments, recentLimit),
  );
}

/// The aggregated figures for one report period.
class ShopReport {
  const ShopReport({
    required this.period,
    required this.range,
    required this.creditTotal,
    required this.creditCount,
    required this.paymentTotal,
    required this.paymentCount,
    required this.pendingCount,
    required this.outstanding,
    required this.customersOwing,
  });

  final ReportPeriod period;
  final ReportRange range;

  /// Credit sales inside [range] (deduplicated by id).
  final double creditTotal;
  final int creditCount;

  /// Payments inside [range] (deduplicated by id).
  final double paymentTotal;
  final int paymentCount;

  /// Local-only credit sales inside [range], still waiting to sync.
  final int pendingCount;

  /// Total outstanding credit across the whole shop, via [calculateBalance].
  final double outstanding;

  /// Customers with any outstanding balance.
  final int customersOwing;
}

/// Computes the report for one period from the shop's records.
///
/// Pending offline transactions inside the window are included in the totals
/// (the owner sees them the moment they are recorded) and reported separately
/// through [ShopReport.pendingCount]. Records that appear twice — a queued
/// retry that Supabase has already confirmed — are counted once by id.
ShopReport computeShopReport({
  required List<TransactionRecord> transactions,
  required List<PaymentRecord> payments,
  required List<ShopCustomer> customers,
  required ReportPeriod period,
  required DateTime now,
}) {
  final range = reportRangeFor(period, now);

  final seenCredit = <String>{};
  var creditTotal = 0.0;
  var creditCount = 0;
  var pendingCount = 0;
  for (final txn in transactions) {
    if (!range.contains(txn.createdAt)) continue;
    if (!seenCredit.add(txn.id)) continue;
    creditTotal += txn.totalPrice;
    creditCount++;
    if (txn.isLocalOnly) pendingCount++;
  }

  final seenPayment = <String>{};
  var paymentTotal = 0.0;
  var paymentCount = 0;
  for (final payment in payments) {
    if (!range.contains(payment.createdAt)) continue;
    if (!seenPayment.add(payment.id)) continue;
    paymentTotal += payment.amount;
    paymentCount++;
  }

  final balance = calculateBalance(
    credits: [
      for (final txn in transactions)
        BalanceItem(id: txn.id, amount: txn.totalPrice),
    ],
    payments: [
      for (final payment in payments)
        BalanceItem(id: payment.id, amount: payment.amount),
    ],
  );

  return ShopReport(
    period: period,
    range: range,
    creditTotal: creditTotal,
    creditCount: creditCount,
    paymentTotal: paymentTotal,
    paymentCount: paymentCount,
    pendingCount: pendingCount,
    outstanding: balance.outstanding,
    customersOwing: customers.where((c) => c.outstandingBalance > 0).length,
  );
}

List<TransactionRecord> _recentTransactions(
  List<TransactionRecord> records,
  int limit,
) {
  final seen = <String>{};
  final sorted = [...records]
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return [
    for (final txn in sorted)
      if (seen.add(txn.id)) txn,
  ].take(limit).toList();
}

List<PaymentRecord> _recentPayments(List<PaymentRecord> records, int limit) {
  final seen = <String>{};
  final sorted = [...records]
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return [
    for (final payment in sorted)
      if (seen.add(payment.id)) payment,
  ].take(limit).toList();
}
