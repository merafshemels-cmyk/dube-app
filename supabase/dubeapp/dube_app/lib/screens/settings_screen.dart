import 'package:flutter/material.dart';

import '../services/account_deletion_service.dart';
import '../services/auth_service.dart';

/// Settings screen where users can manage their account, including deletion.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.user,
    required this.onLogout,
    required this.translate,
    required this.client,
  });

  final AppUser user;
  final Future<void> Function() onLogout;
  final String Function(String key) translate;
  final dynamic client; // SupabaseClient

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AccountDeletionService _deletionService;
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    _deletionService = AccountDeletionService(widget.client);
  }

  String _localize(String key, String fallback) {
    final value = widget.translate(key);
    return value == key ? fallback : value;
  }

  Future<void> _showDeleteAccountDialog() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(_localize('accountDeletion', 'Account Deletion')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _localize(
                'deleteAccountWarning',
                'This permanently deletes your account and cannot be undone. '
                'Your financial records will be preserved for shop owner accounting.',
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _localize('appName', 'Dube Credit Collector'),
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(_localize('deleteAccountCancel', 'Cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(_localize('deleteAccountConfirm', 'I understand, delete my account')),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final password = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _PasswordDialog(
        label: _localize('deleteAccountPasswordLabel', 'Password'),
        title: _localize('deleteAccountPasswordTitle', 'Confirm your password'),
        prompt: _localize(
          'deleteAccountPasswordPrompt',
          'Enter your password to permanently delete your account. '
          'This cannot be undone.',
        ),
        cancelLabel: _localize('deleteAccountCancel', 'Cancel'),
        confirmLabel: _localize(
          'deleteAccountConfirm',
          'I understand, delete my account',
        ),
      ),
    );
    if (password == null) return;

    // Proceed with deletion
    setState(() => _isDeleting = true);

    try {
      await _deletionService.deleteCurrentUserAccount(password: password);

      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(_localize('accountDeleted', 'Account deleted')),
            ),
          );

        // User should already be signed out by the service,
        // but call onLogout to ensure UI updates
        await widget.onLogout();
      }
    } on AccountDeletionException catch (e) {
      if (mounted) {
        String message = e.message;

        // Provide better messages for common errors
        if (e.code == 'PENDING_SYNC') {
          message = _localize(
            'accountDeletePendingSync',
            'You have unsynchronized transactions. Sync them before deleting your account.',
          );
        } else if (e.code == 'NOT_AUTHENTICATED') {
          message = _localize(
            'accountDeleteNotAuthenticated',
            'Not authenticated. Cannot delete account.',
          );
        } else if (e.code == 'OFFLINE') {
          message = _localize(
            'deleteAccountOffline',
            'You are offline. Connect to the internet and try again.',
          );
        } else if (e.code == 'REAUTH_FAILED') {
          message = _localize(
            'deleteAccountWrongPassword',
            'Incorrect password. Try again.',
          );
        }

        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: Colors.red,
            ),
          );

        setState(() => _isDeleting = false);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                _localize(
                  'accountDeleteFailed',
                  'Could not delete account. Please try again.',
                ),
              ),
              backgroundColor: Colors.red,
            ),
          );

        setState(() => _isDeleting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_localize('settings', 'Settings')),
      ),
      body: ListView(
        children: [
          // Account section
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _localize('accountInformation', 'Account information'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.person),
                  title: Text(widget.user.fullName),
                  subtitle: Text(
                    AuthService.formatPhoneForDisplay(widget.user.phone),
                  ),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.badge),
                  title: Text(
                    widget.user.isShopper
                        ? _localize('roleShopper', 'Shopper')
                        : _localize('roleCustomer', 'Customer'),
                  ),
                  subtitle: Text(_localize('accountType', 'Account type')),
                ),
              ],
            ),
          ),
          const Divider(),
          // Danger zone
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Danger Zone',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Colors.red,
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _isDeleting ? null : _showDeleteAccountDialog,
                    icon: _isDeleting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.delete_forever),
                    label: Text(_localize('deleteAccount', 'Delete Account')),
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                    ),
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

/// Password prompt used as the final confirmation before an account is
/// permanently deleted.
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({
    required this.label,
    required this.title,
    required this.prompt,
    required this.cancelLabel,
    required this.confirmLabel,
  });

  final String label;
  final String title;
  final String prompt;
  final String cancelLabel;
  final String confirmLabel;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.prompt),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            obscureText: _obscure,
            autofocus: true,
            decoration: InputDecoration(
              labelText: widget.label,
              prefixIcon: const Icon(Icons.lock_outline),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscure ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            onSubmitted: (value) {
              if (value.trim().isNotEmpty) {
                Navigator.of(context).pop(value.trim());
              }
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.cancelLabel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () {
            final value = _controller.text.trim();
            if (value.isEmpty) return;
            Navigator.of(context).pop(value);
          },
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

