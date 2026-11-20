import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Small, dependency-light durable cache for the last-known signed-in state.
///
/// It stores the signed-in user's profile and their shop (both as JSON) so Dube
/// can reopen fully offline after at least one successful online login. The
/// credit-sale queue itself lives in the SQLite [OfflineTransactionStore]; this
/// cache only carries the session metadata the shopkeeper needs to get back to
/// the dashboard without a network round-trip.
///
/// Every operation is defensive: storage errors are swallowed, so a platform
/// without preferences (or a unit test) simply behaves as if nothing were
/// cached and the app falls back to its normal network path.
class SessionCache {
  /// Key holding the cached signed-in profile.
  static const String profileKey = 'dube.session.profile';

  static const String _prefix = 'dube.session.';

  /// Per-owner key holding the cached shop.
  static String shopKey(String ownerId) => '${_prefix}shop.$ownerId';

  Future<void> write(String key, Map<String, dynamic> value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(value));
    } catch (_) {
      // Best effort: a cache miss only means the app needs the network.
    }
  }

  Future<Map<String, dynamic>?> read(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> remove(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(key);
    } catch (_) {
      // Best effort.
    }
  }

  /// Removes the cached profile and every cached shop (used on logout).
  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs
          .getKeys()
          .where((key) => key.startsWith(_prefix))
          .toList();
      for (final key in keys) {
        await prefs.remove(key);
      }
    } catch (_) {
      // Best effort.
    }
  }
}
