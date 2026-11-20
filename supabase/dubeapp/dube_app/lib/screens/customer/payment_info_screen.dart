import 'package:flutter/material.dart';

import '../../theme/dube_theme.dart';
import '../../widgets/dube_widgets.dart';

/// Static guidance on how to pay for credit purchases.
class PaymentInfoScreen extends StatelessWidget {
  const PaymentInfoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: DubeColors.canvas,
      appBar: AppBar(title: const Text('How to pay')),
      body: ListView(
        padding: const EdgeInsets.all(DubeSpace.s16),
        children: const [
          _StepCard(
            icon: Icons.storefront_outlined,
            title: 'Visit the shop',
            message:
                'Shops you buy on credit from appear on your home tab with '
                'an outstanding balance.',
          ),
          _StepCard(
            icon: Icons.payments_outlined,
            title: 'Pay in person',
            message:
                'Let the shopkeeper know you are settling your credit. '
                'Tell them the amount you want to pay.',
          ),
          _StepCard(
            icon: Icons.app_registration_outlined,
            title: 'The shopkeeper records it',
            message:
                'The shopkeeper records the payment in their app, which '
                'updates your balance immediately.',
          ),
          _StepCard(
            icon: Icons.receipt_long_outlined,
            title: 'You see it instantly',
            message:
                'Your payment history shows every payment as soon as it is '
                'recorded — no paper to keep.',
          ),
          SizedBox(height: DubeSpace.s8),
          _TipCard(),
        ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return DubeCard(
      margin: const EdgeInsets.only(bottom: DubeSpace.s14),
      padding: const EdgeInsets.all(DubeSpace.s16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              color: DubeColors.blueTint,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 24, color: DubeColors.blue),
          ),
          const SizedBox(width: DubeSpace.s14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: DubeColors.navy,
                  ),
                ),
                const SizedBox(height: DubeSpace.s6),
                Text(
                  message,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: DubeColors.inkSoft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TipCard extends StatelessWidget {
  const _TipCard();

  @override
  Widget build(BuildContext context) {
    return DubeCard(
      margin: const EdgeInsets.only(bottom: DubeSpace.s20),
      padding: const EdgeInsets.all(DubeSpace.s16),
      decoration: BoxDecoration(
        color: DubeColors.surface,
        borderRadius: BorderRadius.circular(DubeTheme.radiusMd),
        border: Border.all(color: DubeColors.blue, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(Icons.tips_and_updates_outlined,
                color: DubeColors.blue),
          ),
          const SizedBox(width: DubeSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Keep your balance healthy',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: DubeColors.navy,
                  ),
                ),
                const SizedBox(height: DubeSpace.s6),
                Text(
                  'Paying off credit as soon as you can keeps shopkeepers '
                  'happy to serve you again. Many shops in your area check '
                  'outstanding balances before offering new credit.',
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: DubeColors.inkSoft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}