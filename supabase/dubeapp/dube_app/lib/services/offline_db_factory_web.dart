import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite/sqflite.dart';

/// Uses the IndexedDB-backed SQLite factory so the offline queue keeps
/// working in browsers. No-op effect on native platforms.
Future<void> configureOfflineDatabase() async {
  databaseFactory = databaseFactoryFfiWeb;
}