import 'package:flutter/material.dart';

import '../services/account_deletion_service.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/offline_transaction_store.dart';
import '../services/push_notification_service.dart';
import '../services/sync_service.dart';
import '../services/transaction_service.dart';

/// Provides the whole widget tree with the shared application services.
class DubeScope extends InheritedWidget {
  const DubeScope({
    super.key,
    required this.user,
    required this.authService,
    required this.transactionService,
    required this.syncService,
    required this.notificationService,
    required this.accountDeletionService,
    required this.pushService,
    required this.offlineStore,
    required super.child,
  });

  final AppUser? user;
  final AuthService authService;
  final TransactionService transactionService;
  final SyncService syncService;
  final NotificationService notificationService;
  final AccountDeletionService accountDeletionService;
  final PushNotificationService pushService;
  final OfflineTransactionStore offlineStore;

  static DubeScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<DubeScope>();
    assert(scope != null, 'No DubeScope found in context');
    return scope!;
  }

  @override
  bool updateShouldNotify(DubeScope oldWidget) =>
      user?.id != oldWidget.user?.id ||
      user?.role != oldWidget.user?.role ||
      user?.fullName != oldWidget.user?.fullName;
}