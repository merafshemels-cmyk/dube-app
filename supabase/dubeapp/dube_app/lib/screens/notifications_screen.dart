import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../theme/dube_formats.dart';

/// The customer's notification history: every new credit and every payment
/// received, newest first, kept in sync in realtime.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.user,
    required this.translate,
    required this.notificationService,
  });

  final AppUser user;
  final String Function(String) translate;
  final NotificationService notificationService;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<AppNotification> _notifications = [];
  bool _isLoading = true;
  RealtimeChannel? _channel;

  String _localize(String key, String fallback,
      [Map<String, String> args = const {}]) {
    var value = widget.translate(key);
    if (value == key) value = fallback;
    args.forEach((k, v) {
      value = value.replaceAll('{$k}', v);
    });
    return value;
  }

  @override
  void initState() {
    super.initState();
    _load();
    _subscribe();
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }

  void _subscribe() {
    _channel = Supabase.instance.client
        .channel('my-notifications-${widget.user.id}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: widget.user.id,
          ),
          callback: (_) => _load(),
        )
        .subscribe();
  }

  Future<void> _load() async {
    try {
      final notifications = await widget.notificationService.fetchHistory();
      if (!mounted) return;
      setState(() {
        _notifications = notifications;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted && _isLoading) setState(() => _isLoading = false);
    }
  }

  int get _unreadCount => _notifications.where((n) => !n.read).length;

  Future<void> _markAllRead() async {
    try {
      await widget.notificationService.markAllRead();
    } catch (_) {
      // Best effort; the list stays the source of truth on next load.
    }
    if (!mounted) return;
    setState(() {
      _notifications =
          _notifications.map((n) => n.copyWith(read: true)).toList();
    });
  }

  Future<void> _markRead(AppNotification notification) async {
    if (notification.read) return;
    setState(() {
      _notifications = [
        for (final n in _notifications)
          n.id == notification.id ? n.copyWith(read: true) : n,
      ];
    });
    await widget.notificationService.markRead(notification.id);
  }

  String _formatAmount(double amount) {
    final isWhole = amount == amount.roundToDouble();
    final digits =
        isWhole ? amount.toInt().toString() : amount.toStringAsFixed(2);
    return '$digits ETB';
  }

  String _formatDate(DateTime date) => DubeFormat.date(date);

  String _titleFor(AppNotification notification) {
    return notification.type == AppNotificationType.paymentReceived
        ? _localize('paymentReceivedTitle', 'Payment received — {shop}',
            {'shop': notification.shopName})
        : _localize('newCreditTitle', 'New credit — {shop}',
            {'shop': notification.shopName});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_localize('notifications', 'Notifications')),
        actions: [
          if (_unreadCount > 0)
            IconButton(
              icon: const Icon(Icons.done_all),
              tooltip: _localize('markAllRead', 'Mark all as read'),
              onPressed: _markAllRead,
            ),
        ],
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: _notifications.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(16),
                        itemCount: _notifications.length,
                        itemBuilder: (context, index) =>
                            _buildNotificationCard(_notifications[index]),
                      ),
              ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        const SizedBox(height: 120),
        Icon(
          Icons.notifications_none,
          size: 56,
          color: Colors.indigo.shade400,
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            _localize('noNotifications', 'No notifications yet'),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            _localize(
              'noNotificationsSubtitle',
              'New credits and payments will show up here.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
          ),
        ),
      ],
    );
  }

  Widget _buildNotificationCard(AppNotification notification) {
    final scheme = Theme.of(context).colorScheme;
    final isCredit =
        notification.type == AppNotificationType.transactionCreated;
    final unread = !notification.read;

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: unread ? 2 : 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: unread ? scheme.primaryContainer.withValues(alpha: 0.35) : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _markRead(notification),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: isCredit
                    ? Colors.orange.withValues(alpha: 0.15)
                    : Colors.green.withValues(alpha: 0.15),
                child: Icon(
                  isCredit
                      ? Icons.add_card_outlined
                      : Icons.payments_outlined,
                  color: isCredit ? Colors.orange.shade800 : Colors.green.shade700,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _titleFor(notification),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: unread ? FontWeight.bold : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatAmount(notification.amount),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isCredit
                            ? Colors.indigo.shade900
                            : Colors.green.shade700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatDate(notification.createdAt),
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (unread)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: Colors.indigo.shade600,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
