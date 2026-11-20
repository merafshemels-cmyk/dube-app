import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dube_language.dart';
import 'dube_strings.dart';

/// Holds the active [DubeLanguage] and persists the shopper's choice.
class DubeLocaleController extends ChangeNotifier {
  DubeLocaleController({DubeLanguage initial = DubeLanguage.english})
      : _language = initial;

  static const String _prefsKey = 'dube_language';

  DubeLanguage _language;

  DubeLanguage get language => _language;
  DubeStrings get strings => DubeStrings.of(_language);
  Locale get locale => _language.locale;

  /// Restores the saved language. Falls back to the default on any error.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = DubeLanguageX.fromCode(prefs.getString(_prefsKey));
      if (saved != _language) {
        _language = saved;
        notifyListeners();
      }
    } catch (_) {
      // Keep the default language if preferences are unavailable.
    }
  }

  Future<void> setLanguage(DubeLanguage language) async {
    if (language == _language) return;
    _language = language;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, language.code);
    } catch (_) {
      // The choice simply won't survive a restart.
    }
  }

  Future<void> toggle() => setLanguage(
        _language == DubeLanguage.amharic
            ? DubeLanguage.english
            : DubeLanguage.amharic,
      );
}

/// Exposes the [DubeLocaleController] to the widget tree.
class DubeLocaleScope extends InheritedNotifier<DubeLocaleController> {
  const DubeLocaleScope({
    super.key,
    required DubeLocaleController controller,
    required super.child,
  }) : super(notifier: controller);

  static DubeLocaleController? maybeControllerOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DubeLocaleScope>()?.notifier;

  static DubeLocaleController controllerOf(BuildContext context) {
    final controller = maybeControllerOf(context);
    assert(controller != null, 'No DubeLocaleScope found in context');
    return controller!;
  }

  /// Strings for the active language, defaulting to English when no scope is
  /// present (keeps isolated widget tests simple).
  static DubeStrings stringsOf(BuildContext context) =>
      maybeControllerOf(context)?.strings ?? DubeStrings.english;

  static DubeLanguage languageOf(BuildContext context) =>
      maybeControllerOf(context)?.language ?? DubeLanguage.english;
}

/// `context.s.tr('key')` shortcut for the active language's strings.
extension DubeLocaleContext on BuildContext {
  DubeStrings get s => DubeLocaleScope.stringsOf(this);
}
