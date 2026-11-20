import 'package:flutter/material.dart';

import '../l10n/dube_locale.dart';
import '../l10n/dube_strings.dart';
import '../theme/dube_theme.dart';
import 'dube_language_toggle.dart';
import 'dube_widgets.dart';

/// Professional top header used by the desktop dashboard.
///
/// It exposes the same language, notification and profile actions as the mobile
/// hero, but in a compact horizontal bar that stays at the top of the content
/// area next to the persistent sidebar.
class DubeDesktopHeader extends StatelessWidget {
  const DubeDesktopHeader({
    super.key,
    required this.userName,
    required this.shopName,
    required this.onNotifications,
    required this.onProfile,
    required this.onLogout,
  });

  final String userName;
  final String shopName;
  final VoidCallback onNotifications;
  final VoidCallback onProfile;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final s = DubeLocaleScope.stringsOf(context);
    final firstName = userName.trim().split(RegExp(r'\s+')).first;
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? s.goodMorning
        : hour < 17
            ? s.goodAfternoon
            : s.goodEvening;

    // Same navy hero treatment as the APK dashboard, so the web app keeps the
    // familiar Dube colouring instead of a plain white admin header. The inner
    // width/padding match the dashboard's overview band and content columns,
    // which keeps every section edge aligned across the page.
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(gradient: DubeTheme.heroGradient),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pad =
              constraints.maxWidth >= 1280 ? DubeSpace.s32 : DubeSpace.s20;
          final maxContent = constraints.maxWidth >= 1024 ? 1560.0 : 1040.0;
          return Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxContent),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: pad,
                  vertical: DubeSpace.s16,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$greeting, $firstName',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: DubeSpace.s2),
                          Text(
                            shopName.trim().isEmpty ? s.tr('myShop') : shopName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12.5,
                              color: Color(0xFFB9CCE8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const DubeLanguageToggle(dark: true),
                    const SizedBox(width: DubeSpace.s12),
                    IconButton(
                      onPressed: onNotifications,
                      tooltip: s.tr('notifications'),
                      icon: const Icon(
                        Icons.notifications_none_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white24,
                        padding: const EdgeInsets.all(10),
                      ),
                    ),
                    const SizedBox(width: DubeSpace.s12),
                    Container(
                      width: 1,
                      height: 30,
                      color: Colors.white.withValues(alpha: 0.22),
                    ),
                    const SizedBox(width: DubeSpace.s12),
                    _profileMenu(s, userName),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _profileMenu(DubeStrings s, String userName) {
    final firstName = userName.trim().split(RegExp(r'\s+')).first;
    return PopupMenuButton<String>(
      onSelected: (value) {
        switch (value) {
          case 'profile':
            onProfile();
          case 'logout':
            onLogout();
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          value: 'profile',
          child: Row(
            children: [
              const Icon(Icons.person_outline_rounded,
                  size: 18, color: DubeColors.inkSoft),
              const SizedBox(width: DubeSpace.s10),
              Text(s.tr('profile')),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'logout',
          child: Row(
            children: [
              const Icon(Icons.logout_rounded,
                  size: 18, color: DubeColors.inkSoft),
              const SizedBox(width: DubeSpace.s10),
              Text(s.tr('signOut')),
            ],
          ),
        ),
      ],
      offset: const Offset(0, 44),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DubeAvatar(
            name: userName,
            size: 36,
            backgroundColor: DubeColors.blue,
          ),
          const SizedBox(width: DubeSpace.s8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 110),
            child: Text(
              firstName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: DubeSpace.s4),
          const Icon(Icons.keyboard_arrow_down_rounded,
              size: 18, color: Color(0xFFB9CCE8)),
        ],
      ),
    );
  }
}
