import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/dube_locale.dart';
import '../theme/dube_formats.dart';
import '../theme/dube_theme.dart';

/// Semantic status used by [DubeStatusChip] and friends.
enum DubeStatus { success, warning, danger, info, neutral }

/// Reusable Dube UI kit built from the reference design tokens.
///
/// Every interactive surface (buttons, fields, cards, nav) is defined here so
/// screens stay declarative and on-brand.
abstract final class DubeWidgets {}

/// Primary CTA button with the reference blue gradient.
class DubePrimaryButton extends StatelessWidget {
  const DubePrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.expanded = true,
    this.hero = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final bool expanded;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final child = Row(
      mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.4,
              color: Colors.white,
            ),
          )
        else ...[
          if (icon != null) ...[
            Icon(icon, size: 20, color: Colors.white),
            const SizedBox(width: DubeSpace.s8),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );

    return TextButton(
      onPressed: enabled ? onPressed : null,
      style: TextButton.styleFrom(
        minimumSize: expanded ? const Size.fromHeight(54) : const Size(120, 46),
        padding: const EdgeInsets.symmetric(horizontal: DubeSpace.s20),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s14),
        ),
        backgroundColor: enabled
            ? (hero ? null : DubeColors.blue)
            : DubeColors.blue.withValues(alpha: 0.35),
        foregroundColor: Colors.white,
        disabledForegroundColor: Colors.white,
      ).copyWith(
        backgroundColor: hero && enabled
            ? WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.pressed)) {
                  return DubeColors.navyMid;
                }
                return DubeColors.blue;
              })
            : null,
      ),
      child: child,
    );
  }
}

/// Outlined secondary button.
class DubeSecondaryButton extends StatelessWidget {
  const DubeSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expanded = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: expanded ? const Size.fromHeight(50) : const Size(120, 46),
        foregroundColor: DubeColors.navy,
        side: const BorderSide(color: DubeColors.outline, width: 1.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s14),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20),
            const SizedBox(width: DubeSpace.s8),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Labelled text field in Dube style.
class DubeTextField extends StatelessWidget {
  const DubeTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.prefixIcon,
    this.keyboardType,
    this.obscure = false,
    this.autocorrect = true,
    this.maxLines = 1,
    this.onChanged,
    this.validator,
    this.suffix,
    this.readOnly = false,
    this.inputFormatters,
    this.maxLength,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData? prefixIcon;
  final TextInputType? keyboardType;
  final bool obscure;
  final bool autocorrect;
  final int maxLines;
  final ValueChanged<String>? onChanged;
  final String? Function(String?)? validator;
  final Widget? suffix;
  final bool readOnly;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: obscure,
      autocorrect: autocorrect,
      maxLines: maxLines,
      readOnly: readOnly,
      onChanged: onChanged,
      validator: validator,
      inputFormatters: inputFormatters,
      maxLength: maxLength,
      style: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w500),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(
          fontFamily: 'Inter',
          color: controller.text.isNotEmpty
              ? DubeColors.blue
              : DubeColors.inkSoft,
          fontWeight: FontWeight.w500,
        ),
        hintText: hint,
        prefixIcon: prefixIcon == null
            ? null
            : Icon(prefixIcon, size: 21, color: DubeColors.inkSoft),
        suffixIcon: suffix,
      ),
    );
  }
}

/// A rounded search field used on list screens.
class DubeSearchField extends StatelessWidget {
  const DubeSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onChanged,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      style: const TextStyle(fontFamily: 'Inter', fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded,
            size: 22, color: DubeColors.inkFaint),
        suffixIcon: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            if (value.text.isEmpty) return const SizedBox.shrink();
            return IconButton(
              icon: const Icon(Icons.cancel_rounded,
                  size: 20, color: DubeColors.inkFaint),
              onPressed: () {
                controller.clear();
                onChanged?.call('');
              },
            );
          },
        ),
        filled: true,
        fillColor: DubeColors.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: DubeSpace.s16,
          vertical: DubeSpace.s14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s12),
          borderSide: const BorderSide(color: DubeColors.outline, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s12),
          borderSide: const BorderSide(color: DubeColors.outline, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DubeSpace.s12),
          borderSide: const BorderSide(color: DubeColors.blue, width: 2),
        ),
      ),
    );
  }
}

/// Colour mapping for a semantic status.
class DubeStatusStyle {
  const DubeStatusStyle({
    required this.foreground,
    required this.background,
    required this.iconColor,
  });

  final Color foreground;
  final Color background;
  final Color iconColor;
}

DubeStatusStyle dubeStatusStyle(DubeStatus status) {
  switch (status) {
    case DubeStatus.success:
      return const DubeStatusStyle(
        foreground: DubeColors.greenDeep,
        background: DubeColors.greenTint,
        iconColor: DubeColors.green,
      );
    case DubeStatus.warning:
      return const DubeStatusStyle(
        foreground: DubeColors.orangeDeep,
        background: Color(0xFFFDF1DE),
        iconColor: DubeColors.orange,
      );
    case DubeStatus.danger:
      return const DubeStatusStyle(
        foreground: DubeColors.red,
        background: Color(0xFFFDECEC),
        iconColor: DubeColors.red,
      );
    case DubeStatus.info:
      return const DubeStatusStyle(
        foreground: DubeColors.navyMid,
        background: DubeColors.blueTint,
        iconColor: DubeColors.blue,
      );
    case DubeStatus.neutral:
      return const DubeStatusStyle(
        foreground: DubeColors.inkSoft,
        background: DubeColors.fill,
        iconColor: DubeColors.inkFaint,
      );
  }
}

/// Small pill/badge with an optional leading icon.
class DubeStatusChip extends StatelessWidget {
  const DubeStatusChip({
    super.key,
    required this.label,
    required this.status,
    this.icon,
  });

  final String label;
  final DubeStatus status;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final style = dubeStatusStyle(status);
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: DubeSpace.s10, vertical: DubeSpace.s5),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: style.iconColor),
            const SizedBox(width: DubeSpace.s4),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: style.foreground,
            ),
          ),
        ],
      ),
    );
  }
}

/// Initiials avatar with deterministic background tint.
class DubeAvatar extends StatelessWidget {
  const DubeAvatar({
    super.key,
    required this.name,
    this.size = 44,
    this.backgroundColor,
  });

  final String name;
  final double size;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final palette = <Color>[
      DubeColors.navyMid,
      DubeColors.greenDeep,
      DubeColors.orangeDeep,
      DubeColors.blue,
      const Color(0xFF6C5CE7),
      const Color(0xFF1E8449),
    ];
    final hash = name.codeUnits.fold<int>(0, (a, b) => (a + b) % 997);
    final color = backgroundColor ?? palette[hash % palette.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        DubeFormat.initials(name),
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: size * 0.36,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Section heading with a title and optional trailing action.
class DubeSectionHeader extends StatelessWidget {
  const DubeSectionHeader({
    super.key,
    required this.title,
    this.action,
    this.onAction,
    this.padding = EdgeInsets.zero,
  });

  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Text(
                action!,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: DubeColors.blue,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Hero balance card (navy, rounded) — the anchor of the dashboard.
class DubeBalanceCard extends StatelessWidget {
  const DubeBalanceCard({
    super.key,
    required this.title,
    required this.amount,
    this.subtitle,
    this.tiles,
    this.child,
    this.trailing,
  });

  final String title;
  final String amount;
  final String? subtitle;
  final List<Widget>? tiles;
  final Widget? child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(DubeSpace.s20),
      decoration: BoxDecoration(
        gradient: DubeTheme.balanceGradient,
        borderRadius: BorderRadius.circular(DubeTheme.radiusLg),
        boxShadow: [
          BoxShadow(
            color: DubeColors.navyCard.withValues(alpha: 0.30),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: DubeColors.onNavy,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: DubeSpace.s6),
          Text(
            amount,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 34,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              letterSpacing: -0.5,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: DubeSpace.s4),
            Text(
              subtitle!,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                color: Color(0xFFB9CCE8),
              ),
            ),
          ],
          if (tiles != null) ...[
            const SizedBox(height: DubeSpace.s20),
            Row(
              children: [
                for (final tile in tiles!) ...[
                  Expanded(child: tile),
                  if (tile != tiles!.last)
                    const SizedBox(width: DubeSpace.s12),
                ],
              ],
            ),
          ],
          if (child != null) ...[
            const SizedBox(height: DubeSpace.s16),
            child!,
          ],
        ],
      ),
    );
  }
}

/// One stat line used inside the balance card (value + label).
class DubeStatTile extends StatelessWidget {
  const DubeStatTile({super.key, required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: DubeSpace.s2),
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: Color(0xFFB9CCE8),
          ),
        ),
      ],
    );
  }
}

/// Quick action tile (rounded white card inside the hero header).
class DubeQuickAction extends StatelessWidget {
  const DubeQuickAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.accent,
    this.background = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? accent;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(DubeSpace.s14),
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: DubeSpace.s14, vertical: DubeSpace.s14),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(DubeSpace.s14),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: (accent ?? DubeColors.blue).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(DubeSpace.s12),
              ),
              child: Icon(icon, size: 22, color: accent ?? DubeColors.blue),
            ),
            const SizedBox(width: DubeSpace.s12),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: DubeColors.ink,
                ),
              ),
            ),
            const Icon(Icons.chevron_right_rounded,
                size: 20, color: DubeColors.inkFaint),
          ],
        ),
      ),
    );
  }
}

/// One customer row used in lists and search results.
class DubeCustomerTile extends StatelessWidget {
  const DubeCustomerTile({
    super.key,
    required this.name,
    required this.balance,
    required this.onTap,
    this.phone,
    this.statusLabel,
    this.balanceLabel,
    this.trailing,
  });

  final String name;
  final double balance;
  final VoidCallback onTap;
  final String? phone;
  final String? statusLabel;
  final String? balanceLabel;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final strings = DubeLocaleScope.stringsOf(context);
    final owes = balance > 0.01;
    final status = statusLabel ??
        (owes
            ? strings.tr('owesAmount').replaceAll('{amount}', DubeFormat.money(balance))
            : strings.tr('settled'));
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DubeSpace.s14),
        child: Container(
          padding: const EdgeInsets.all(DubeSpace.s12),
          decoration: BoxDecoration(
            color: DubeColors.surface,
            borderRadius: BorderRadius.circular(DubeSpace.s14),
            border: Border.all(color: DubeColors.outline),
          ),
          child: Row(
            children: [
              DubeAvatar(name: name, size: 46),
              const SizedBox(width: DubeSpace.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: DubeSpace.s2),
                    Text(
                      phone ?? balanceLabel ?? DubeFormat.money(balance),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: DubeSpace.s8),
              DubeStatusChip(
                label: status,
                status: owes
                    ? (balance < 1000
                        ? DubeStatus.warning
                        : DubeStatus.danger)
                    : DubeStatus.success,
              ),
              if (trailing != null) ...[const SizedBox(width: DubeSpace.s8), trailing!],
              const SizedBox(width: DubeSpace.s4),
              const Icon(Icons.chevron_right_rounded,
                  size: 20, color: DubeColors.inkFaint),
            ],
          ),
        ),
      ),
    );
  }

}

/// Loading state with placeholder row skeleton pulse.
class DubeLoadingState extends StatelessWidget {
  const DubeLoadingState({
    super.key,
    this.message,
    this.compact = false,
  });

  final String? message;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final spin = const SizedBox(
      width: 26,
      height: 26,
      child: CircularProgressIndicator(strokeWidth: 2.6),
    );
    if (compact) {
      return const Padding(
        padding: EdgeInsets.all(DubeSpace.s24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.6)),
      );
    }
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            spin,
            if (message != null) ...[
              const SizedBox(height: DubeSpace.s12),
              Text(
                message!,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  color: DubeColors.inkSoft,
                ),
              ),
            ],
          ],
        ),
      );
  }
}

/// Empty state with icon.
class DubeEmptyState extends StatelessWidget {
  const DubeEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: DubeSpace.s32, vertical: DubeSpace.s24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: DubeColors.blueTint,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 38, color: DubeColors.blue),
            ),
            const SizedBox(height: DubeSpace.s20),
            Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: DubeSpace.s8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: DubeColors.inkSoft),
            ),
            if (actionLabel != null) ...[
              const SizedBox(height: DubeSpace.s20),
              DubePrimaryButton(
                label: actionLabel!,
                onPressed: onAction,
                expanded: false,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Error state with retry.
class DubeErrorState extends StatelessWidget {
  const DubeErrorState({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final strings = DubeLocaleScope.stringsOf(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
            horizontal: DubeSpace.s32, vertical: DubeSpace.s24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(
                color: Color(0xFFFDECEC),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.wifi_off_rounded,
                  size: 38, color: DubeColors.red),
            ),
            const SizedBox(height: DubeSpace.s20),
            Text(strings.tr('couldntLoad'),
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: DubeSpace.s8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: DubeColors.inkSoft),
            ),
            const SizedBox(height: DubeSpace.s20),
            DubeSecondaryButton(
              label: strings.tr('tryAgain'),
              onPressed: onRetry,
              icon: Icons.refresh_rounded,
              expanded: false,
            ),
          ],
        ),
      ),
    );
  }
}

/// Thin banner shown when the device is offline or sync is pending.
class DubeOfflineBanner extends StatelessWidget {
  const DubeOfflineBanner({
    super.key,
    required this.online,
    this.pendingCount = 0,
  });

  final bool online;
  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    final strings = DubeLocaleScope.stringsOf(context);
    final showOffline = !online;
    final showPending = pendingCount > 0;
    if (!showOffline && !showPending) return const SizedBox.shrink();

    final text = !online
        ? strings.tr('offlineMessage')
        : strings
            .tr(pendingCount == 1 ? 'pendingChangeOne' : 'pendingChangeMany')
            .replaceAll('{count}', '$pendingCount');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
          horizontal: DubeSpace.s14, vertical: DubeSpace.s10),
      decoration: BoxDecoration(
        color: !online ? const Color(0xFFFDF1DE) : DubeColors.blueTint,
        borderRadius: BorderRadius.circular(DubeSpace.s12),
      ),
      child: Row(
        children: [
          Icon(
            !online ? Icons.cloud_off_rounded : Icons.cloud_sync_rounded,
            size: 18,
            color: !online ? DubeColors.orangeDeep : DubeColors.blue,
          ),
          const SizedBox(width: DubeSpace.s8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: !online ? DubeColors.orangeDeep : DubeColors.navyMid,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Custom navy bottom navigation matching the reference phone.
class DubeBottomNav extends StatelessWidget {
  const DubeBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<({IconData icon, IconData activeIcon, String label})> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: DubeColors.navy,
        boxShadow: [
          BoxShadow(
            color: DubeColors.navyDeep.withValues(alpha: 0.30),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding:
              const EdgeInsets.symmetric(vertical: DubeSpace.s6),
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onTap(i),
                    borderRadius: BorderRadius.circular(DubeSpace.s12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: DubeSpace.s6),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            i == currentIndex
                                ? items[i].activeIcon
                                : items[i].icon,
                            size: 24,
                            color: i == currentIndex
                                ? Colors.white
                                : const Color(0xFF7E94B3),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            items[i].label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 10.5,
                              fontWeight: i == currentIndex
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: i == currentIndex
                                  ? Colors.white
                                  : const Color(0xFF7E94B3),
                            ),
                          ),
                        ],
                      ),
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

/// A white rounded card wrapper used by list-style content.
class DubeCard extends StatelessWidget {
  const DubeCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(DubeSpace.s16),
    this.onTap,
    this.color = DubeColors.surface,
    this.margin = EdgeInsets.zero,
    this.decoration,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color color;
  final EdgeInsets margin;
  final Decoration? decoration;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      margin: margin,
      padding: padding,
      decoration: decoration ??
          BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(DubeTheme.radius),
            border: Border.all(color: DubeColors.outline),
          ),
      child: child,
    );
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DubeTheme.radius),
        child: card,
      ),
    );
  }
}

/// Sync status indicator for a record list (local-only marker).
class DubeSyncTag extends StatelessWidget {
  const DubeSyncTag({super.key, this.localOnly = true});

  final bool localOnly;

  @override
  Widget build(BuildContext context) {
    if (!localOnly) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.cloud_upload_outlined, size: 14, color: DubeColors.orange),
        const SizedBox(width: 4),
        Text(
          DubeLocaleScope.stringsOf(context).tr('pending'),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: DubeColors.orangeDeep,
          ),
        ),
      ],
    );
  }
}

/// Brand logo: the blue gradient "D" app mark + the Dube wordmark.
class DubeLogo extends StatelessWidget {
  const DubeLogo({
    super.key,
    this.size = 44,
    this.dark = false,
    this.showWordmark = true,
  });

  final double size;
  final bool dark;

  /// Whether to render the "dube" wordmark next to the mark.
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final textColor = dark ? Colors.white : DubeColors.navy;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset(
          'assets/images/dube_logo.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
        ),
        if (showWordmark) ...[
          const SizedBox(width: DubeSpace.s10),
          Text(
            'dube',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: size * 0.62,
              fontWeight: FontWeight.w800,
              color: textColor,
              letterSpacing: -0.5,
            ),
          ),
        ],
      ],
    );
  }
}

/// A small labelled stat shown in two- or three-column grids.
class DubeMiniStat extends StatelessWidget {
  const DubeMiniStat({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.accent,
  });

  final String label;
  final String value;
  final IconData? icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    return DubeCard(
      padding: const EdgeInsets.all(DubeSpace.s14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: accent ?? DubeColors.blue),
                const SizedBox(width: DubeSpace.s6),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: DubeColors.inkSoft,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: DubeSpace.s6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: DubeColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}