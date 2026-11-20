import 'package:flutter/material.dart';

import '../../services/auth_service.dart';
import '../../widgets/dube_widgets.dart';
import '../shared/profile_screen.dart';
import 'customer_dashboard_screen.dart';
import 'my_debts_screen.dart';
import 'payment_history_screen.dart';
import 'payment_info_screen.dart';

/// Customer bottom-navigation shell: Dashboard, Debts, Payments, How to pay,
/// Profile.
class CustomerShell extends StatefulWidget {
  const CustomerShell({
    super.key,
    required this.user,
    required this.onLogout,
    required this.onUserUpdated,
  });

  final AppUser user;
  final VoidCallback onLogout;
  final ValueChanged<AppUser> onUserUpdated;

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          CustomerDashboardScreen(user: widget.user),
          MyDebtsScreen(user: widget.user),
          PaymentHistoryScreen(user: widget.user),
          const PaymentInfoScreen(),
          ProfileScreen(
            user: widget.user,
            onLogout: widget.onLogout,
            onUserUpdated: widget.onUserUpdated,
          ),
        ],
      ),
      bottomNavigationBar: DubeBottomNav(
        currentIndex: _index,
        onTap: (value) => setState(() => _index = value),
        items: const [
          (icon: Icons.home_outlined, activeIcon: Icons.home_rounded, label: 'Home'),
          (icon: Icons.receipt_long_outlined, activeIcon: Icons.receipt_long_rounded, label: 'Debts'),
          (icon: Icons.payments_outlined, activeIcon: Icons.payments_rounded, label: 'Payments'),
          (icon: Icons.help_outline_rounded, activeIcon: Icons.help_rounded, label: 'How to pay'),
          (icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, label: 'Profile'),
        ],
      ),
    );
  }
}