import 'package:flutter/material.dart';

import '../l10n/dube_language.dart';
import '../l10n/dube_locale.dart';
import '../theme/dube_theme.dart';

/// Compact segmented switch between the supported languages.
///
/// Renders nothing when there is no [DubeLocaleScope] above it (for example in
/// isolated widget tests), so screens stay usable without the app shell.
class DubeLanguageToggle extends StatelessWidget {
  const DubeLanguageToggle({super.key, this.dark = false});

  /// Use the light-on-dark styling for the login hero.
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final controller = DubeLocaleScope.maybeControllerOf(context);
    if (controller == null) return const SizedBox.shrink();

    final selected = controller.language;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: dark
            ? Colors.white.withValues(alpha: 0.10)
            : DubeColors.canvas,
        borderRadius: BorderRadius.circular(DubeSpace.s24),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.22)
              : DubeColors.outline,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final language in DubeLanguage.values)
            _segment(context, controller, language, selected == language),
        ],
      ),
    );
  }

  Widget _segment(
    BuildContext context,
    DubeLocaleController controller,
    DubeLanguage language,
    bool isSelected,
  ) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: language.label,
      child: InkWell(
        onTap: isSelected ? null : () => controller.setLanguage(language),
        borderRadius: BorderRadius.circular(DubeSpace.s24),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(
            horizontal: DubeSpace.s14,
            vertical: DubeSpace.s6,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? (dark ? Colors.white : DubeColors.blue)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(DubeSpace.s24),
          ),
          child: Text(
            language.label,
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected
                  ? (dark ? DubeColors.navy : Colors.white)
                  : (dark ? const Color(0xFFC6D5EC) : DubeColors.inkSoft),
            ),
          ),
        ),
      ),
    );
  }
}
