import 'package:flutter/widgets.dart';

/// Responsive layout modes used by the Dube shell.
///
/// Keeping the thresholds in one place means the shell chrome and the dashboard
/// content agree on which mode is active when the window is resized.
enum DubeLayout { mobile, tablet, desktop }

/// Maps a width to a layout mode.
///
/// * mobile  — below 768px: keep the existing phone experience.
/// * tablet  — 768px to 1023px: compact navigation, flexible cards.
/// * desktop — 1024px and above: sidebar, top header, desktop dashboard.
DubeLayout dubeLayoutForWidth(double width) {
  if (width >= 1024) return DubeLayout.desktop;
  if (width >= 768) return DubeLayout.tablet;
  return DubeLayout.mobile;
}

/// Convenience helpers for widgets that need the current mode.
extension DubeLayoutContext on BuildContext {
  DubeLayout get dubeLayout =>
      dubeLayoutForWidth(MediaQuery.sizeOf(this).width);

  bool get isWideDubeLayout => dubeLayout != DubeLayout.mobile;
}
