import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/dube_locale.dart';
import '../../scope/dube_scope.dart';
import '../../services/account_deletion_service.dart';
import '../../services/auth_service.dart';
import '../../services/sync_service.dart';
import '../../theme/dube_formats.dart';
import '../../theme/dube_theme.dart';
import '../../widgets/dube_widgets.dart';
import '../notifications_screen.dart';

/// Shared Profile tab for both shopkeepers and customers.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.user,
    required this.onLogout,
    this.onUserUpdated,
    this.onReplayOnboarding,
  });

  final AppUser user;
  final VoidCallback onLogout;
  final ValueChanged<AppUser>? onUserUpdated;
  final VoidCallback? onReplayOnboarding;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _syncing = false;
  int _pending = 0;
  bool _initialized = false;
  StreamSubscription<SyncEvent>? _syncSubscription;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;
    final scope = DubeScope.of(context);
    _syncSubscription = scope.syncService.events.listen(_onSyncEvent);
    _refreshPending();
  }

  @override
  void dispose() {
    _syncSubscription?.cancel();
    super.dispose();
  }

  void _onSyncEvent(SyncEvent event) {
    if (event.kind == SyncEventKind.connectivityChanged ||
        event.kind == SyncEventKind.queued ||
        event.kind == SyncEventKind.syncing ||
        event.kind == SyncEventKind.synced ||
        event.kind == SyncEventKind.syncFailed) {
      _refreshPending();
    }
  }

  Future<void> _refreshPending() async {
    final count = await DubeScope.of(context).syncService.pendingCount();
    if (!mounted) return;
    setState(() => _pending = count);
  }

  Future<void> _syncNow() async {
    setState(() => _syncing = true);
    await DubeScope.of(context).syncService.requestSync();
    if (!mounted) return;
    setState(() => _syncing = false);
    await _refreshPending();
  }

  Future<void> _confirmSignOut() async {
    final s = DubeLocaleScope.stringsOf(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.tr('signOutQuestion')),
        content: Text(s.tr('signOutBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(s.tr('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(s.tr('signOut')),
          ),
        ],
      ),
    );
    if (ok == true) widget.onLogout();
  }

  Future<void> _deleteAccount() async {
    final s = DubeLocaleScope.stringsOf(context);
    final passwordController = TextEditingController();
    final deletionService = DubeScope.of(context).accountDeletionService;
    final messenger = ScaffoldMessenger.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.tr('deleteAccountQuestion')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.tr('deleteAccountBody')),
            const SizedBox(height: DubeSpace.s12),
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: InputDecoration(
                labelText: s.tr('password'),
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(s.tr('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: DubeColors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(s.tr('delete')),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    if (mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text(s.tr('deletingAccount'))),
      );
    }
    try {
      await deletionService.deleteCurrentUserAccount(
          password: passwordController.text);
      widget.onLogout();
    } on AccountDeletionException catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(s.tr('couldntDeleteAccount'))),
      );
    } finally {
      passwordController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    final user = widget.user;
    final scope = DubeScope.of(context);
    return Scaffold(
      backgroundColor: DubeColors.canvas,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: DubeTheme.heroGradient,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(DubeTheme.radiusLg),
                bottomRight: Radius.circular(DubeTheme.radiusLg),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(
                DubeSpace.s20, DubeSpace.s40, DubeSpace.s20, DubeSpace.s28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.tr('profile'),
                    style: Theme.of(context)
                        .textTheme
                        .headlineMedium
                        ?.copyWith(color: Colors.white)),
                const SizedBox(height: DubeSpace.s24),
                Row(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        DubeFormat.initials(user.fullName),
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: DubeSpace.s16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(user.fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              )),
                          const SizedBox(height: DubeSpace.s4),
                          Text(
                            user.phone.isEmpty
                                ? s.tr('noPhoneLinked')
                                : DubeFormat.phone(user.phone),
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: DubeSpace.s20),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: DubeSpace.s14, vertical: DubeSpace.s6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(DubeTheme.radiusFull),
                  ),
                  child: Text(
                    user.isShopper ? s.tr('shopkeeper') : s.tr('customerRole'),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(DubeSpace.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StreamBuilder<SyncEvent>(
                  stream: scope.syncService.events,
                  builder: (context, _) {
                    final online = scope.syncService.isOnline;
                    return DubeCard(
                      padding: const EdgeInsets.all(DubeSpace.s14),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: online
                                  ? DubeColors.greenTint
                                  : DubeColors.orangeTint,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              online
                                  ? Icons.cloud_done_outlined
                                  : Icons.cloud_off_outlined,
                              size: 20,
                              color:
                                  online ? DubeColors.green : DubeColors.orange,
                            ),
                          ),
                          const SizedBox(width: DubeSpace.s12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  online ? s.tr('synced') : s.tr('offline'),
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: DubeColors.navy,
                                  ),
                                ),
                                Text(
                                  _pending > 0
                                      ? s
                                          .tr(_pending == 1
                                              ? 'recordsPendingOne'
                                              : 'recordsPendingMany')
                                          .replaceAll('{count}', '$_pending')
                                      : s.tr('allBackedUp'),
                                  style:
                                      Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (_pending > 0 && !_syncing)
                            TextButton(
                              onPressed: _syncNow,
                              child: Text(s.tr('sync')),
                            )
                          else if (_syncing)
                            const Padding(
                              padding: EdgeInsets.all(8),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: DubeSpace.s16),
                _MenuTile(
                  icon: Icons.notifications_outlined,
                  label: s.tr('notifications'),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => NotificationsScreen(
                        user: user,
                        translate: s.tr,
                        notificationService: scope.notificationService,
                      ),
                    ),
                  ),
                ),
                _MenuTile(
                  icon: Icons.sync_outlined,
                  label: s.tr('syncNow'),
                  trailing: _pending > 0
                      ? Text(
                          s.tr('pendingCountLabel')
                              .replaceAll('{count}', '$_pending'),
                          style: const TextStyle(
                              fontSize: 12, color: DubeColors.inkSoft))
                      : null,
                  onTap: _syncNow,
                ),
                if (widget.onReplayOnboarding != null)
                  _MenuTile(
                    icon: Icons.auto_awesome_outlined,
                    label: s.tr('onboardingReplay'),
                    onTap: widget.onReplayOnboarding!,
                  ),
                _MenuTile(
                  icon: Icons.logout_rounded,
                  label: s.tr('signOut'),
                  iconColor: DubeColors.orange,
                  onTap: _confirmSignOut,
                ),
                const SizedBox(height: DubeSpace.s16),
                _MenuTile(
                  icon: Icons.delete_forever_outlined,
                  label: s.tr('deleteAccount'),
                  iconColor: DubeColors.red,
                  borderColor: DubeColors.red,
                  onTap: _deleteAccount,
                ),
                const SizedBox(height: DubeSpace.s12),
                Text(
                  'Dube · ${DateTime.now().year}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: DubeColors.inkFaint,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
    this.iconColor = DubeColors.navy,
    this.borderColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;
  final Color iconColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return DubeCard(
      margin: const EdgeInsets.only(bottom: DubeSpace.s10),
      decoration: BoxDecoration(
        color: DubeColors.surface,
        borderRadius: BorderRadius.circular(DubeTheme.radiusMd),
        border: borderColor == null
            ? Border.all(color: DubeColors.outline)
            : Border.all(color: borderColor!, width: 1),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(DubeTheme.radiusMd),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(DubeTheme.radiusMd),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: DubeSpace.s16, vertical: DubeSpace.s14),
            child: Row(
              children: [
                Icon(icon, size: 22, color: iconColor),
                const SizedBox(width: DubeSpace.s14),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: DubeColors.navy,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}