import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/local_payment.dart';
import '../models/local_transaction.dart';

/// SQLite-backed durable queue for credit sales recorded while offline.
///
/// Every sale is written here *before* any network request, and a record is
/// only removed after Supabase confirms the insert. Because it is a real local
/// database, records survive app restarts and phone reboots.
class OfflineTransactionStore {
  OfflineTransactionStore({String? path, Database? database})
      : _path = path,
        _database = database;

  static const _table = 'local_transactions';
  static const _paymentsTable = 'local_payments';

  final String? _path;
  Database? _database;

  Future<Database> get _db async {
    if (_database != null && _database!.isOpen) return _database!;
    _database = await _open();
    return _database!;
  }

  Future<Database> _open() async {
    final path = _path ?? p.join(await getDatabasesPath(), 'dube_offline.db');
    return openDatabase(
      path,
      version: 2,
      onConfigure: (db) async {
        await db.rawQuery('PRAGMA journal_mode = WAL');
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_table (
            local_transaction_id TEXT PRIMARY KEY,
            shop_id TEXT NOT NULL,
            customer_id TEXT,
            customer_name TEXT NOT NULL,
            customer_phone TEXT NOT NULL,
            product_name TEXT NOT NULL,
            quantity REAL NOT NULL,
            unit_price REAL NOT NULL,
            total_price REAL NOT NULL,
            created_at TEXT NOT NULL,
            due_date TEXT,
            notes TEXT,
            sync_status TEXT NOT NULL,
            retry_count INTEGER NOT NULL DEFAULT 0,
            last_sync_error TEXT,
            server_id TEXT
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_local_transactions_status '
          'ON $_table (sync_status, created_at)',
        );
        await db.execute(
          'CREATE INDEX idx_local_transactions_shop '
          'ON $_table (shop_id)',
        );
        await _createPaymentsTable(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createPaymentsTable(db);
        }
      },
    );
  }

  Future<void> _createPaymentsTable(Database db) async {
    await db.execute('''
      CREATE TABLE $_paymentsTable (
        local_payment_id TEXT PRIMARY KEY,
        shop_id TEXT NOT NULL,
        customer_id TEXT,
        customer_name TEXT NOT NULL,
        customer_phone TEXT NOT NULL,
        amount REAL NOT NULL,
        payment_method TEXT NOT NULL,
        created_at TEXT NOT NULL,
        notes TEXT,
        sync_status TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_sync_error TEXT,
        server_id TEXT
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_local_payments_status '
      'ON $_paymentsTable (sync_status, created_at)',
    );
    await db.execute(
      'CREATE INDEX idx_local_payments_shop '
      'ON $_paymentsTable (shop_id)',
    );
  }

  Future<OfflineTransactionStore> ensureOpened() async {
    await _db;
    return this;
  }

  /// Persists a freshly recorded sale as `pending_sync`.
  Future<void> insertPending(LocalTransaction transaction) async {
    final db = await _db;
    await db.insert(
      _table,
      transaction.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// All sales that still need to reach Supabase (pending, failed, and
  /// in-flight — a crash mid-upload leaves a `syncing` row that must be
  /// retried rather than lost).
  Future<List<LocalTransaction>> getUnsynced() async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: "sync_status IN ('pending_sync', 'syncing', 'sync_failed')",
      orderBy: 'created_at ASC',
    );
    return rows.map(LocalTransaction.fromDbMap).toList();
  }

  /// Pending sales belonging to [shopId], used to show them in the shop
  /// owner's dashboard before they reach the server.
  Future<List<LocalTransaction>> getUnsyncedForShop(String shopId) async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: "shop_id = ? AND sync_status IN "
          "('pending_sync', 'syncing', 'sync_failed')",
      whereArgs: [shopId],
      orderBy: 'created_at ASC',
    );
    return rows.map(LocalTransaction.fromDbMap).toList();
  }

  Future<LocalTransaction?> getById(String id) async {
    final db = await _db;
    final rows = await db.query(
      _table,
      where: 'local_transaction_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LocalTransaction.fromDbMap(rows.first);
  }

  /// Marks progress on a sale (state machine transitions only; a `synced` row
  /// is removed by [removeSynced], never left in the queue).
  Future<void> updateStatus(
    String id, {
    required SyncStatus status,
    int? retryCount,
    String? lastSyncError,
    String? serverId,
  }) async {
    final db = await _db;
    await db.update(
      _table,
      {
        'sync_status': status.dbValue,
        'retry_count': ?retryCount,
        'last_sync_error': ?lastSyncError,
        'server_id': ?serverId,
      },
      where: 'local_transaction_id = ?',
      whereArgs: [id],
    );
  }

  /// Removes a sale from the queue — only safe to call once Supabase has
  /// confirmed the insert (the transaction now lives in the `transactions`
  /// table).
  Future<void> removeSynced(String id) async {
    final db = await _db;
    await db.delete(
      _table,
      where: 'local_transaction_id = ?',
      whereArgs: [id],
    );
  }

  /// Persists a freshly recorded payment as `pending_sync`.
  Future<void> insertPendingPayment(LocalPayment payment) async {
    final db = await _db;
    await db.insert(
      _paymentsTable,
      payment.toDbMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  /// All payments that still need to reach Supabase (pending, failed, and
  /// in-flight — a crash mid-upload leaves a `syncing` row that must be
  /// retried rather than lost).
  Future<List<LocalPayment>> getUnsyncedPayments() async {
    final db = await _db;
    final rows = await db.query(
      _paymentsTable,
      where: "sync_status IN ('pending_sync', 'syncing', 'sync_failed')",
      orderBy: 'created_at ASC',
    );
    return rows.map(LocalPayment.fromDbMap).toList();
  }

  /// Pending payments belonging to [shopId], used to show them in the shop
  /// owner's dashboard before they reach the server.
  Future<List<LocalPayment>> getUnsyncedPaymentsForShop(String shopId) async {
    final db = await _db;
    final rows = await db.query(
      _paymentsTable,
      where: "shop_id = ? AND sync_status IN "
          "('pending_sync', 'syncing', 'sync_failed')",
      whereArgs: [shopId],
      orderBy: 'created_at ASC',
    );
    return rows.map(LocalPayment.fromDbMap).toList();
  }

  Future<LocalPayment?> getPaymentById(String id) async {
    final db = await _db;
    final rows = await db.query(
      _paymentsTable,
      where: 'local_payment_id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return LocalPayment.fromDbMap(rows.first);
  }

  /// Marks progress on a payment (state machine transitions only; a `synced`
  /// row is removed by [removeSyncedPayment], never left in the queue).
  Future<void> updatePaymentStatus(
    String id, {
    required SyncStatus status,
    int? retryCount,
    String? lastSyncError,
    String? serverId,
  }) async {
    final db = await _db;
    await db.update(
      _paymentsTable,
      {
        'sync_status': status.dbValue,
        'retry_count': ?retryCount,
        'last_sync_error': ?lastSyncError,
        'server_id': ?serverId,
      },
      where: 'local_payment_id = ?',
      whereArgs: [id],
    );
  }

  /// Removes a payment from the queue — only safe to call once Supabase has
  /// confirmed the insert (the payment now lives in the `payments` table).
  Future<void> removeSyncedPayment(String id) async {
    final db = await _db;
    await db.delete(
      _paymentsTable,
      where: 'local_payment_id = ?',
      whereArgs: [id],
    );
  }

  Future<void> clear() async {
    final db = await _db;
    await db.delete(_table);
    await db.delete(_paymentsTable);
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }

  /// The directory SQLite uses when no explicit path is provided (used by
  /// main.dart on the device).
  static Future<String> defaultDirectory() async {
    final dir = await getDatabasesPath();
    return dir;
  }

  /// True when the store has been opened in the current process (test helper).
  bool get isOpen => _database != null && _database!.isOpen;
}
