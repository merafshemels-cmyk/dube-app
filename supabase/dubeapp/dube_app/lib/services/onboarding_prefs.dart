import 'package:shared_preferences/shared_preferences.dart';

/// Remembers whether the animated introduction has already been shown.
///
/// Stored locally (never in Supabase) so the flow works offline and does not
/// add a network call to startup.
abstract final class OnboardingPrefs {
  static const String _key = 'dube_onboarding_completed_v1';

  static Future<bool> isCompleted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_key) ?? false;
    } catch (_) {
      // Preferences can be unavailable (e.g. private browsing). Show the intro.
      return false;
    }
  }

  static Future<void> setCompleted([bool value = true]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_key, value);
    } catch (_) {
      // The choice simply won't survive a restart.
    }
  }
}
