import 'package:flutter/material.dart';

import '../../l10n/dube_locale.dart';
import '../../scope/dube_scope.dart';
import '../../services/transaction_service.dart';
import '../shop_reports_screen.dart';

/// Reports tab. Thin wrapper that reuses the battle-tested
/// [ShopReportsScreen] from the legacy UI.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key, required this.shop});

  final ShopAccount shop;

  @override
  Widget build(BuildContext context) {
    return ShopReportsScreen(
      transactionService: DubeScope.of(context).transactionService,
      shop: shop,
      translate: DubeLocaleScope.stringsOf(context).tr,
    );
  }
}