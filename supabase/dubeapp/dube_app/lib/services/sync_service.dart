import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/local_payment.dart';
import '../models/local_transaction.dart';
import 'notification_service.dart';
import 'offline_transaction_store.dart';

/// Events emitted by [SyncService] so the UI can reflect the live state of
/// every queued sale and payment (Waiting for internet / Syncing / Synced /
/// Retrying).
enum SyncEventKind {
  queued,
  syncing,
  synced,
  syncFailed,
  connectivityChanged,
}

class SyncEvent {
  const SyncEvent(
    this.kind, {
    this.localTransactionId,
    this.localPaymentId,
  });

  final SyncEventKind kind;
  final String? localTransactionId;
  final String? localPaymentId;
}

/// Outcome of a user-triggered manual retry.
enum SyncRetryStatus {
  /// The sale (or the whole queue) reached Supabase.
  success,

  /// No internet right now — the sale was left untouched on the device.
  offline,

  /// The upload ran but still failed; the sale remains queued.
  failed,

  /// The requested sale is not in the local queue.
  notFound,
}

/// Result of [SyncService.retryTransaction], [SyncService.retryPayment], or
/// [SyncService.retryAll].
class SyncRetryResult {
  const SyncRetryResult({
    required this.status,
    this.localTransactionId,
    this.localPaymentId,
    this.remaining = 0,
  });

  final SyncRetryStatus status;

  /// The idempotency-key of the sale for [SyncService.retryTransaction].
  final String? localTransactionId;

  /// The idempotency-key of the payment for [SyncService.retryPayment].
  final String? localPaymentId;

  /// How many records are still waiting after the attempt.
  final int remaining;
}

/// Uploads one queued sale and returns the confirmed Supabase row.
typedef TransactionUploader =
    Future<Map<String, dynamic>> Function(LocalTransaction transaction);

/// Uploads one queued payment and returns the confirmed Supabase row.
typedef PaymentUploader =
    Future<Map<String, dynamic>> Function(LocalPayment payment);

/// Drives the offline-first sync loop for credit sales and payments.
///
/// Design:
/// * Every sale is persisted by [OfflineTransactionStore] *before* the network
///   is touched. This service only moves queued rows toward Supabase.
/// * Connectivity events *trigger* a sync, but the *source of truth* is a
///   successful response from the `upsert_transaction` RPC — a Wi-Fi link that
///   reports "connected" but has no real internet simply fails the upload and
///   the sale stays queued.
/// * Each sale carries its permanent UUID as the RPC idempotency key, so
///   re-uploads after a lost response collapse to one Supabase row.
/// * Failures are isolated: one bad sale never blocks the others, and failed
///   sales are retried with exponential backoff.
/// * A customer notification is only emitted after Supabase confirms the
///   insert and the sale is linked to a registered profile.
class SyncService {
  SyncService(
    SupabaseClient client,
    this._store, {
    NotificationService? notificationService,
    TransactionUploader? uploader,
    PaymentUploader? paymentUploader,
    Stream<bool>? connectivityStream,
    this.syncInterval = const Duration(seconds: 30),
  })  : _notificationService = notificationService,
        _uploader = uploader ?? _rpcUploader(client),
        _paymentUploader = paymentUploader ?? _rpcPaymentUploader(client),
        _connectivityStream =
            connectivityStream ?? _defaultConnectivityStream();

  final OfflineTransactionStore _store;
  final NotificationService? _notificationService;
  final TransactionUploader _uploader;
  final PaymentUploader _paymentUploader;
  final Stream<bool> _connectivityStream;
  final Duration syncInterval;

  final StreamController<SyncEvent> _events =
      StreamController<SyncEvent>.broadcast();

  /// Display name of the shop that owns the queue, used in customer
  /// notifications after a confirmed sync. The dashboard sets this once the
  /// shop has loaded.
  String shopName = '';

  StreamSubscription<bool>? _connectivitySubscription;
  Timer? _retryTimer;
  Timer? _periodicTimer;
  bool _syncing = false;
  int _consecutiveFailedRuns = 0;
  bool _started = false;

  /// Best-effort internet state used to answer manual retries without
  /// touching the network. The upload itself remains the source of truth.
  bool _online = true;

  /// Live stream of sync state transitions.
  Stream<SyncEvent> get events => _events.stream;

  static Stream<bool> _defaultConnectivityStream() {
    return Connectivity()
        .onConnectivityChanged
        .map((results) =>
            results.any((result) => result != ConnectivityResult.none));
  }

  static TransactionUploader _rpcUploader(SupabaseClient client) {
    return (LocalTransaction txn) async {
      final params = <String, dynamic>{
        'p_idempotency_key': txn.localTransactionId,
        'p_shop_id': txn.shopId,
        'p_customer_phone': txn.customerPhone,
        'p_customer_name': txn.customerName,
        'p_product_name': txn.productName,
        'p_quantity': txn.quantity,
        'p_unit_price': txn.unitPrice,
        if (txn.dueDate != null)
          'p_due_date': LocalTransaction.formatDateOnly(txn.dueDate!),
        if (txn.notes != null && txn.notes!.isNotEmpty) 'p_notes': txn.notes,
      };
      final res = await client
          .rpc('upsert_transaction', params: params)
          .single()
          .timeout(const Duration(seconds: 8));
      return res;
    };
  }

  static PaymentUploader _rpcPaymentUploader(SupabaseClient client) {
    return (LocalPayment payment) async {
      final params = <String, dynamic>{
        'p_idempotency_key': payment.localPaymentId,
        'p_shop_id': payment.shopId,
        'p_amount': payment.amount,
        'p_payment_method': payment.paymentMethod.dbValue,
        if (payment.customerId != null && payment.customerId!.isNotEmpty)
          'p_customer_id': payment.customerId,
        'p_customer_phone': payment.customerPhone,
        'p_customer_name': payment.customerName,
        if (payment.notes != null && payment.notes!.isNotEmpty)
          'p_notes': payment.notes,
      };
      final res = await client
          .rpc('upsert_payment', params: params)
          .single()
          .timeout(const Duration(seconds: 8));
      return res;
    };
  }

  /// Starts listening for connectivity and begins the initial sync attempt.
  Future<void> start() async {
    if (_started) return;
    _started = true;

    bool online;
    try {
      final results = await Connectivity().checkConnectivity();
      online = results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      // Plugin unavailable (e.g. tests, unsupported platform): assume the best
      // and attempt a sync pass; the upload itself is the real source of truth.
      online = true;
    }
    _online = online;
    _emit(SyncEvent(SyncEventKind.connectivityChanged));
    if (online) {
      await syncAll();
    }

    _connectivitySubscription = _connectivityStream.listen((online) {
      _online = online;
      _emit(SyncEvent(SyncEventKind.connectivityChanged));
      if (online) {
        // Sync immediately when connectivity returns so queued records do not
        // wait for the periodic safety net.
        syncAll();
      }
    });

    // Safety net: even if connectivity events are unreliable, periodically
    // retry anything still queued.
    _periodicTimer = Timer.periodic(syncInterval, (_) {
      if (hasPending) syncAll();
    });
  }

  bool get hasPending => _pendingCount != 0;
  int _pendingCount = 0;

  /// The pass currently running (or the last completed pass). A coalesced
  /// [syncAll] returns this so callers can await the real in-flight pass.
  Future<void> _passFuture = Future<void>.value();

  /// Set when a sync pass is requested while another is already running. The
  /// running pass re-checks the queue before finishing so records added
  /// mid-pass (e.g. two sales added back-to-back) are never left waiting.
  bool _syncPending = false;

  Future<int> pendingCount() async =>
      (await _store.getUnsynced()).length +
      (await _store.getUnsyncedPayments()).length;

  /// How many queued payments are still waiting to reach Supabase (used for
  /// the shop owner's "N payments pending" chip).
  Future<int> paymentPendingCount() async =>
      (await _store.getUnsyncedPayments()).length;

  /// Kicks off a sync pass. Used right after a sale is recorded so the online
  /// case uploads immediately.
  Future<void> requestSync() => syncAll();

  /// True when the device currently reports internet access. Manual retries
  /// short-circuit on this so an obviously-offline device never fires doomed
  /// uploads; a successful upload is still what actually moves the queue.
  bool get isOnline => _online;

  /// Manually retries one queued sale (e.g. a "Retry" button next to a failed
  /// sale). Reuses the sale's permanent idempotency key, so an upload that
  /// actually reached Supabase collapses to the existing row instead of
  /// duplicating it.
  Future<SyncRetryResult> retryTransaction(String localTransactionId) async {
    if (!_online) {
      return const SyncRetryResult(status: SyncRetryStatus.offline);
    }
    final txn = await _store.getById(localTransactionId);
    if (txn == null) {
      return SyncRetryResult(
        status: SyncRetryStatus.notFound,
        localTransactionId: localTransactionId,
      );
    }
    final ok = await _syncOne(txn);
    return SyncRetryResult(
      status: ok ? SyncRetryStatus.success : SyncRetryStatus.failed,
      localTransactionId: localTransactionId,
      remaining: await pendingCount(),
    );
  }

  /// Manually retries one queued payment (e.g. a "Retry" button next to a
  /// failed payment). Reuses the payment's permanent idempotency key, so an
  /// upload that actually reached Supabase collapses to the existing row
  /// instead of double-recording it.
  Future<SyncRetryResult> retryPayment(String localPaymentId) async {
    if (!_online) {
      return const SyncRetryResult(status: SyncRetryStatus.offline);
    }
    final payment = await _store.getPaymentById(localPaymentId);
    if (payment == null) {
      return SyncRetryResult(
        status: SyncRetryStatus.notFound,
        localPaymentId: localPaymentId,
      );
    }
    final ok = await _syncPaymentOne(payment);
    return SyncRetryResult(
      status: ok ? SyncRetryStatus.success : SyncRetryStatus.failed,
      localPaymentId: localPaymentId,
      remaining: await pendingCount(),
    );
  }

  /// Manually retries the whole queue ("Retry all"). No-op-fast when offline.
  Future<SyncRetryResult> retryAll() async {
    if (!_online) {
      return const SyncRetryResult(status: SyncRetryStatus.offline);
    }
    await syncAll();
    final remaining = await pendingCount();
    return SyncRetryResult(
      status:
          remaining == 0 ? SyncRetryStatus.success : SyncRetryStatus.failed,
      remaining: remaining,
    );
  }

  /// One full pass over both queues (credit sales and payments). Re-entrant
  /// calls are coalesced: a request made while a pass is running marks
  /// [_syncPending], and the running pass loops again so the newly inserted
  /// rows are still uploaded. When a pass is already running, the returned
  /// future completes with that pass.
  Future<void> syncAll() {
    _emit(SyncEvent(SyncEventKind.queued));
    if (!_online) return Future<void>.value();
    if (_syncing) {
      _syncPending = true;
      return _passFuture;
    }
    final pass = _runPass();
    _passFuture = pass;
    return pass;
  }

  Future<void> _runPass() async {
    _syncing = true;
    try {
      var anyFailed = false;
      do {
        _syncPending = false;
        final pending = await _store.getUnsynced();
        final pendingPayments = await _store.getUnsyncedPayments();
        _pendingCount = pending.length + pendingPayments.length;
        if (pending.isEmpty && pendingPayments.isEmpty) {
          _consecutiveFailedRuns = 0;
          _retryTimer?.cancel();
          return;
        }

        anyFailed = false;
        for (final txn in pending) {
          if (await _syncOne(txn) == false) anyFailed = true;
        }
        for (final payment in pendingPayments) {
          if (await _syncPaymentOne(payment) == false) anyFailed = true;
        }
        final remaining = await _store.getUnsynced().then((l) => l.length);
        final remainingPayments =
            await _store.getUnsyncedPayments().then((l) => l.length);
        _pendingCount = remaining + remainingPayments;
      } while (_syncPending);

      if (anyFailed) {
        _scheduleRetry();
      } else {
        _consecutiveFailedRuns = 0;
        _retryTimer?.cancel();
      }
    } finally {
      _syncing = false;
    }
  }

  /// Uploads a single sale. Returns true on success. Never throws — failures
  /// are recorded on the row so the rest of the queue continues.
  Future<bool> _syncOne(LocalTransaction txn) async {
    await _store.updateStatus(txn.localTransactionId, status: SyncStatus.syncing);
    _emit(SyncEvent(SyncEventKind.syncing,
        localTransactionId: txn.localTransactionId));

    try {
      final row = await _uploader(txn);
      final customerId = row['customer_id'] as String?;

      // Supabase has confirmed the insert. Only now may the local record go.
      await _store.removeSynced(txn.localTransactionId);
      _emit(SyncEvent(SyncEventKind.synced,
          localTransactionId: txn.localTransactionId));

      // Notify only after successful sync, and only if the sale is linked to
      // a registered customer (in-app). SMS/push can be layered onto
      // NotificationService later without changing this flow.
      if (customerId != null && customerId.isNotEmpty) {
        _notificationService?.notifyTransactionCreated(
          customerId: customerId,
          customerPhone: txn.customerPhone,
          shopName: shopName,
          productName: txn.productName,
          totalPrice: txn.totalPrice,
        );
      }

      return true;
    } catch (error) {
      final retryCount = txn.retryCount + 1;
      await _store.updateStatus(
        txn.localTransactionId,
        status: SyncStatus.syncFailed,
        retryCount: retryCount,
        lastSyncError: error.toString(),
      );
      _emit(SyncEvent(SyncEventKind.syncFailed,
          localTransactionId: txn.localTransactionId));
      return false;
    }
  }

  /// Uploads a single payment. Returns true on success. Never throws —
  /// failures are recorded on the row so the rest of the queue continues.
  Future<bool> _syncPaymentOne(LocalPayment payment) async {
    await _store.updatePaymentStatus(payment.localPaymentId,
        status: SyncStatus.syncing);
    _emit(SyncEvent(SyncEventKind.syncing,
        localPaymentId: payment.localPaymentId));

    try {
      final row = await _paymentUploader(payment);
      final customerId = row['customer_id'] as String?;

      // Supabase has confirmed the insert. Only now may the local record go.
      await _store.removeSyncedPayment(payment.localPaymentId);
      _emit(SyncEvent(SyncEventKind.synced,
          localPaymentId: payment.localPaymentId));

      // In-app notification only after a confirmed sync and only when the
      // payment is linked to a registered customer. The payment row itself is
      // untouched: the original credit-sale transaction stays as-is.
      if (customerId != null && customerId.isNotEmpty) {
        _notificationService?.notifyPaymentReceived(
          customerId: customerId,
          shopName: shopName,
          amount: payment.amount,
        );
      }

      return true;
    } catch (error) {
      final retryCount = payment.retryCount + 1;
      await _store.updatePaymentStatus(
        payment.localPaymentId,
        status: SyncStatus.syncFailed,
        retryCount: retryCount,
        lastSyncError: error.toString(),
      );
      _emit(SyncEvent(SyncEventKind.syncFailed,
          localPaymentId: payment.localPaymentId));
      return false;
    }
  }

  /// Exponential backoff capped at ~2 minutes, reset whenever a full pass
  /// succeeds. Individual sales keep their own retry counts.
  void _scheduleRetry() {
    _retryTimer?.cancel();
    final exponent = min(_consecutiveFailedRuns, 5);
    final delay = Duration(seconds: 5 * pow(2, exponent).toInt());
    _consecutiveFailedRuns++;
    _retryTimer = Timer(delay, () => syncAll());
  }

  void _emit(SyncEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  Future<void> dispose() async {
    _started = false;
    await _connectivitySubscription?.cancel();
    _retryTimer?.cancel();
    _periodicTimer?.cancel();
    await _events.close();
  }
}
