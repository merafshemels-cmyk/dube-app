import 'package:flutter/widgets.dart';

/// The languages Dube can display.
///
/// English is the default; a shopkeeper can switch to Amharic at any time and
/// the choice is remembered on the device.
enum DubeLanguage { english, amharic }

extension DubeLanguageX on DubeLanguage {
  Locale get locale => switch (this) {
        DubeLanguage.english => const Locale('en'),
        DubeLanguage.amharic => const Locale('am'),
      };

  /// The label shown on the language switch, always written in its own script.
  String get label => switch (this) {
        DubeLanguage.english => 'English',
        DubeLanguage.amharic => 'አማርኛ',
      };

  /// Stable string used for persistence.
  String get code => name;

  static DubeLanguage fromCode(String? code) =>
      code == DubeLanguage.amharic.code
          ? DubeLanguage.amharic
          : DubeLanguage.english;
}
