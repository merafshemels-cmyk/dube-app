import 'package:flutter/material.dart';

import '../models/local_payment.dart';
import '../services/transaction_service.dart';
import '../theme/dube_formats.dart';
import '../theme/dube_theme.dart';
import 'dube_widgets.dart';

/// Ledger row for a customer-facing credit sale ([MyTransaction]).
class CustomerLedgerRow extends StatelessWidget {
  const CustomerLedgerRow({super.key, required this.transaction});

  final MyTransaction transaction;

  @override
  Widget build(BuildContext context) {
    final t = transaction;
    return DubeCard(
      margin: const EdgeInsets.only(bottom: DubeSpace.s10),
      padding: const EdgeInsets.symmetric(
          horizontal: DubeSpace.s14, vertical: DubeSpace.s12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color:
                  t.isPaid ? DubeColors.greenTint : DubeColors.blueTint,
              shape: BoxShape.circle,
            ),
            child: Icon(
              t.isPaid
                  ? Icons.check_rounded
                  : Icons.shopping_bag_outlined,
              size: 20,
              color: t.isPaid ? DubeColors.green : DubeColors.blue,
            ),
          ),
          const SizedBox(width: DubeSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        t.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: DubeColors.navy,
                        ),
                      ),
                    ),
                    const SizedBox(width: DubeSpace.s8),
                    if (t.isLocalOnly) const DubeSyncTag(),
                  ],
                ),
                const SizedBox(height: DubeSpace.s4),
                Text(
                  '${t.shopName.isEmpty ? 'My shop' : t.shopName} · '
                  '${DubeFormat.relativeDate(t.createdAt)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: DubeSpace.s8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                DubeFormat.money(t.totalPrice),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: DubeColors.navy,
                ),
              ),
              const SizedBox(height: DubeSpace.s4),
              DubeStatusChip(
                label: t.isPaid ? 'Paid' : 'Unpaid',
                status: t.isPaid ? DubeStatus.success : DubeStatus.warning,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Ledger row for a customer-facing payment ([MyPayment]).
class CustomerPaymentRow extends StatelessWidget {
  const CustomerPaymentRow({super.key, required this.payment});

  final MyPayment payment;

  @override
  Widget build(BuildContext context) {
    final p = payment;
    return DubeCard(
      margin: const EdgeInsets.only(bottom: DubeSpace.s10),
      padding: const EdgeInsets.symmetric(
          horizontal: DubeSpace.s14, vertical: DubeSpace.s12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: DubeColors.greenTint,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.payments_outlined,
                size: 20, color: DubeColors.green),
          ),
          const SizedBox(width: DubeSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Payment · ${p.paymentMethod == PaymentMethod.cash ? 'Cash' : 'Other'}',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: DubeColors.navy,
                  ),
                ),
                const SizedBox(height: DubeSpace.s4),
                Text(
                  '${p.shopName.isEmpty ? 'My shop' : p.shopName} · '
                  '${DubeFormat.relativeDate(p.createdAt)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: DubeSpace.s8),
          Text(
            DubeFormat.money(p.amount),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: DubeColors.greenDeep,
            ),
          ),
        ],
      ),
    );
  }
}