import 'dart:math';

/// A single financial record that contributes to a customer's balance.
///
/// [id] is used to deduplicate: if the same record appears twice (for example
/// a queued retry that has not been removed yet), it is counted only once.
class BalanceItem {
  const BalanceItem({required this.id, required this.amount});

  final String id;
  final double amount;
}

/// The financial summary of one customer, computed by [calculateBalance].
///
/// This is the single Dube representation of a balance: the three figures
/// every screen (dashboard, customer details, ledger, payment sheet) reads
/// come from here, so no screen ever re-derives the balance itself.
class CustomerBalance {
  const CustomerBalance({
    required this.totalCreditSales,
    required this.totalPayments,
    required this.outstanding,
  });

  /// Every credit sale at the shop, paid or not.
  final double totalCreditSales;

  /// Every recorded payment.
  final double totalPayments;

  /// Outstanding balance: [totalCreditSales] - [totalPayments], never negative.
  final double outstanding;

  bool get hasOutstanding => outstanding > 0;
}

/// Computes a customer's outstanding balance with the single Dube formula:
///
///     outstanding = total credit sales - total payments   (floored at zero)
///
/// Pending local records affect the locally displayed balance: a sale recorded
/// offline counts as credit, and a payment recorded offline as a payment, the
/// moment it is written to the device queue. The shop owner sees the new
/// balance immediately, even before Supabase confirms the record. Synchronized
/// records are counted the same way, so the local balance converges to the
/// authoritative server balance (computed from the same rows under RLS) as
/// soon as the queue drains.
///
/// Records are deduplicated by [BalanceItem.id]. A sync retry re-uploads with
/// the record's permanent idempotency key, so the server never stores a
/// duplicate; this dedupe is a second line of defence so a record that is
/// listed twice can never be counted twice.
///
/// The calculation only ever sees the records passed to it, which are already
/// scoped to one customer by the caller (server queries run under RLS), so it
/// can never leak another customer's balance.
CustomerBalance calculateBalance({
  required List<BalanceItem> credits,
  required List<BalanceItem> payments,
}) {
  var creditTotal = 0.0;
  final seenCredits = <String>{};
  for (final item in credits) {
    if (seenCredits.add(item.id)) creditTotal += item.amount;
  }

  var paymentTotal = 0.0;
  final seenPayments = <String>{};
  for (final item in payments) {
    if (seenPayments.add(item.id)) paymentTotal += item.amount;
  }

  return CustomerBalance(
    totalCreditSales: creditTotal,
    totalPayments: paymentTotal,
    outstanding: max(0.0, creditTotal - paymentTotal),
  );
}
