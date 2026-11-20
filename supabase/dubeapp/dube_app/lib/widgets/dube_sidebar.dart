import 'package:flutter/material.dart';

import '../theme/dube_theme.dart';
import 'dube_widgets.dart';

/// A single entry in the persistent navigation sidebar.
typedef DubeNavItem = ({IconData icon, IconData activeIcon, String label});

/// Compact left navigation used on tablet and desktop.
///
/// On tablet it stays as an icon rail. On desktop it rests as a slim rail and
/// pops out to the full sidebar while the pointer is over it, so the routes are
/// always reachable without permanently giving up dashboard width. The chevron
/// pins the expanded state open when that is more convenient.
class DubeSidebar extends StatefulWidget {
  const DubeSidebar({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
    this.collapsed = false,
    this.expandOnHover = false,
    this.onToggleCollapse,
    this.shopName = '',
  });

  final List<DubeNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;
  final bool collapsed;
  final bool expandOnHover;
  final VoidCallback? onToggleCollapse;
  final String shopName;

  static const double expandedWidth = 224;
  static const double collapsedWidth = 72;

  @override
  State<DubeSidebar> createState() => _DubeSidebarState();
}

class _DubeSidebarState extends State<DubeSidebar> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final collapsed = widget.collapsed && !(widget.expandOnHover && _hovering);

    return MouseRegion(
      onEnter: widget.expandOnHover
          ? (_) => setState(() => _hovering = true)
          : null,
      onExit: widget.expandOnHover
          ? (_) => setState(() => _hovering = false)
          : null,
      // The width changes immediately so labels are never rendered inside a
      // rail that is still animating wider (which would overflow the row).
      child: Container(
        width: collapsed
            ? DubeSidebar.collapsedWidth
            : DubeSidebar.expandedWidth,
        decoration: const BoxDecoration(
          color: DubeColors.surface,
          border: Border(right: BorderSide(color: DubeColors.outline)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _brand(context, collapsed),
            const SizedBox(height: DubeSpace.s12),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: DubeSpace.s12),
                itemCount: widget.items.length,
                itemBuilder: (context, index) =>
                    _navItem(context, index, collapsed),
              ),
            ),
            if (widget.onToggleCollapse != null)
              _collapseButton(context, collapsed),
            const SizedBox(height: DubeSpace.s12),
          ],
        ),
      ),
    );
  }

  Widget _brand(BuildContext context, bool collapsed) {
    return Container(
      height: 74,
      alignment: collapsed ? Alignment.center : Alignment.centerLeft,
      padding: EdgeInsets.symmetric(
        horizontal: collapsed ? 0 : DubeSpace.s20,
      ),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: DubeColors.outline)),
      ),
      child: collapsed
          ? const DubeLogo(size: 34, showWordmark: false)
          : const DubeLogo(size: 34),
    );
  }

  Widget _navItem(BuildContext context, int index, bool collapsed) {
    final item = widget.items[index];
    final active = index == widget.currentIndex;
    final icon = active ? item.activeIcon : item.icon;

    return Padding(
      padding: const EdgeInsets.only(bottom: DubeSpace.s4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => widget.onTap(index),
          borderRadius: BorderRadius.circular(DubeTheme.radius),
          hoverColor: active
              ? Colors.white.withValues(alpha: 0.08)
              : DubeColors.blueTint,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 46,
            alignment: collapsed ? Alignment.center : Alignment.centerLeft,
            padding: EdgeInsets.only(
              left: collapsed ? 0 : DubeSpace.s12,
              right: collapsed ? 0 : DubeSpace.s10,
            ),
            decoration: active
                ? BoxDecoration(
                    gradient: DubeTheme.balanceGradient,
                    borderRadius: BorderRadius.circular(DubeTheme.radius),
                    border: const Border(
                      left: BorderSide(
                        color: DubeColors.primaryBlue,
                        width: 3,
                      ),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: DubeColors.shadow,
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  )
                : BoxDecoration(
                    borderRadius: BorderRadius.circular(DubeTheme.radius),
                  ),
            child: collapsed
                ? Tooltip(
                    message: item.label,
                    child: Icon(
                      icon,
                      size: 22,
                      color: active ? Colors.white : DubeColors.inkSoft,
                    ),
                  )
                : Row(
                    children: [
                      Icon(
                        icon,
                        size: 21,
                        color: active ? Colors.white : DubeColors.inkSoft,
                      ),
                      const SizedBox(width: DubeSpace.s12),
                      Expanded(
                        child: Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 14,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                            color: active ? Colors.white : DubeColors.inkSoft,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _collapseButton(BuildContext context, bool collapsed) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: DubeSpace.s12),
      child: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: DubeColors.outline)),
        ),
        child: Align(
          alignment: collapsed ? Alignment.center : Alignment.centerLeft,
          child: IconButton(
            onPressed: widget.onToggleCollapse,
            tooltip: widget.collapsed ? 'Expand sidebar' : 'Collapse sidebar',
            icon: Icon(
              widget.collapsed ? Icons.chevron_right : Icons.chevron_left,
              size: 20,
            ),
            style: IconButton.styleFrom(
              backgroundColor: DubeColors.navy,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.all(8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(DubeSpace.s10),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
