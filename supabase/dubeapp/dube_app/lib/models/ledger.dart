import 'dart:math' as math;

/// The kind of a ledger line: a credit sale or a payment.
enum LedgerKind { credit, payment }

/// Ledger filter used to narrow a timeline to credits, payments, or everything.
enum LedgerFilter { all, credit, payment }

/// One line of a financial ledger after running balances are computed.
///
/// [credit] is set for credit lines, [payment] for payment lines. Exactly one
/// of them is non-null.
class LedgerEntry<C, P> {
  const LedgerEntry({
    required this.kind,
    required this.createdAt,
    required this.amount,
    required this.balance,
    this.credit,
    this.payment,
  });

  final LedgerKind kind;
  final DateTime createdAt;

  /// The line's amount, always positive.
  final double amount;

  /// The running balance after this line: the centralized balance formula
  /// (see [calculateBalance] in `models/balance.dart`) applied to every line
  /// up to and including this one. Credits add to it, payments subtract from
  /// it, and it never drops below zero.
  final double balance;

  final C? credit;
  final P? payment;

  bool get isPayment => kind == LedgerKind.payment;
}

/// Merges credit-sale and payment lines into a single ledger and attaches a
/// running balance to every line.
///
/// Lines are ordered chronologically (oldest first by default, newest first
/// when [newestFirst] is true). Every line's balance is the cumulative
/// `credits - payments` over the lines so far, floored at zero — exactly the
/// centralized balance formula applied to that prefix — so the ledger and the
/// customer balance can never disagree. The last entry's balance is the
/// outstanding amount.
List<LedgerEntry<C, P>> buildLedger<C, P>({
  required List<C> credits,
  required List<P> payments,
  required DateTime Function(C) creditDate,
  required double Function(C) creditAmount,
  required DateTime Function(P) paymentDate,
  required double Function(P) paymentAmount,
  bool newestFirst = false,
}) {
  final lines = <
      ({
        LedgerKind kind,
        DateTime createdAt,
        double amount,
        C? credit,
        P? payment,
      })>[
    for (final c in credits)
      (
        kind: LedgerKind.credit,
        createdAt: creditDate(c),
        amount: creditAmount(c),
        credit: c,
        payment: null,
      ),
    for (final p in payments)
      (
        kind: LedgerKind.payment,
        createdAt: paymentDate(p),
        amount: paymentAmount(p),
        credit: null,
        payment: p,
      ),
  ];
  lines.sort((a, b) =>
      newestFirst ? b.createdAt.compareTo(a.createdAt) : a.createdAt.compareTo(b.createdAt));

  final result = <LedgerEntry<C, P>>[];
  var cumulative = 0.0;
  for (final line in lines) {
    cumulative = line.kind == LedgerKind.payment
        ? cumulative - line.amount
        : cumulative + line.amount;
    result.add(
      LedgerEntry<C, P>(
        kind: line.kind,
        createdAt: line.createdAt,
        amount: line.amount,
        balance: math.max(0.0, cumulative),
        credit: line.credit,
        payment: line.payment,
      ),
    );
  }
  return result;
}

/// Narrows an already-built ledger to a single [LedgerFilter].
List<LedgerEntry<C, P>> filterLedger<C, P>(
  List<LedgerEntry<C, P>> entries,
  LedgerFilter filter,
) {
  switch (filter) {
    case LedgerFilter.all:
      return entries;
    case LedgerFilter.credit:
      return entries.where((e) => e.kind == LedgerKind.credit).toList();
    case LedgerFilter.payment:
      return entries.where((e) => e.kind == LedgerKind.payment).toList();
  }
}
