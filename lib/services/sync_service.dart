import 'dart:async';
import 'package:flutter/foundation.dart';
import 'connectivity_service.dart';
import 'local_database_service.dart';
import 'supabase_service.dart';

enum SyncStatus {
  offline,
  idle,
  syncing,
  error,
}

class SyncResult {
  final int pushedCount;
  final int pulledCount;
  final int remainingPending;
  final bool skippedPullUpToDate;
  final String? error;

  const SyncResult({
    this.pushedCount = 0,
    this.pulledCount = 0,
    this.remainingPending = 0,
    this.skippedPullUpToDate = false,
    this.error,
  });
}

/// Mesin Auto-Sync Terpusat (Offline-First Engine):
/// 1. Mendengarkan perubahan status koneksi real-time (`offline -> online`).
/// 2. Push semua antrean lokal `sync_queue` (FIFO, idempoten via UUID, dengan retry).
/// 3. Menjalankan Smart Delta Pull (`since = last_synced_at`) agar tidak mengambil
///    ulang data yang sudah up-to-date di database lokal.
class SyncService {
  final LocalDatabaseService localDb;
  final SupabaseService remote;
  final ConnectivityService connectivity;
  final VoidCallback? onStateChanged;
  final Future<void> Function()? onRemoteDataMerged;

  /// Jendela cache "up-to-date" untuk mencegah pull berulang yang tidak perlu
  final Duration smartPullCooldown;

  SyncStatus status = SyncStatus.offline;
  int pendingCount = 0;
  DateTime? lastSyncedAt;
  String? lastError;

  bool _isSyncing = false;
  bool _disposed = false;
  StreamSubscription<bool>? _connSub;

  SyncService({
    required this.localDb,
    required this.remote,
    required this.connectivity,
    this.onStateChanged,
    this.onRemoteDataMerged,
    this.smartPullCooldown = const Duration(seconds: 30),
  });

  bool get isOnline => connectivity.isOnline;
  bool get isSyncing => _isSyncing;

  Future<void> initialize() async {
    await localDb.init();
    pendingCount = await localDb.getPendingQueueCount();
    lastSyncedAt = await localDb.getLastSyncedAt();
    await connectivity.startMonitoring();

    status = connectivity.isOnline ? SyncStatus.idle : SyncStatus.offline;
    _notify();

    _connSub?.cancel();
    _connSub = connectivity.onStatusChanged.listen((online) async {
      if (!online) {
        status = SyncStatus.offline;
        _notify();
        return;
      }
      // Transisi offline -> online: otomatis jalankan Push FIFO + Smart Pull!
      status = SyncStatus.idle;
      _notify();
      await syncNow(forcePull: false);
    });
  }

  /// Dipanggil tepat setelah write lokal selesai:
  /// memperbarui badge pending dan langsung mendorong ke Supabase jika sedang online.
  Future<void> notifyLocalMutation() async {
    if (_disposed) return;
    pendingCount = await localDb.getPendingQueueCount();
    if (_disposed) return;
    _notify();

    if (connectivity.isOnline && remote.isLive && !_isSyncing) {
      await pushPendingQueue();
    }
  }

  /// Menjalankan siklus sinkronisasi penuh: Push FIFO -> Smart Delta Pull
  Future<SyncResult> syncNow({bool forcePull = false}) async {
    if (_isSyncing) {
      return SyncResult(remainingPending: pendingCount);
    }

    final online = await connectivity.checkNow();
    if (!online) {
      status = SyncStatus.offline;
      pendingCount = await localDb.getPendingQueueCount();
      _notify();
      return SyncResult(
        remainingPending: pendingCount,
        error: 'Perangkat sedang offline. Data aman tersimpan di perangkat.',
      );
    }

    if (!remote.isLive) {
      status = SyncStatus.idle;
      pendingCount = await localDb.getPendingQueueCount();
      _notify();
      return SyncResult(remainingPending: pendingCount);
    }

    _isSyncing = true;
    status = SyncStatus.syncing;
    lastError = null;
    _notify();

    int pushed = 0;
    int pulled = 0;
    bool skippedPull = false;

    try {
      // PHASE 1: PUSH FIFO OUTBOX QUEUE
      pushed = await _pushQueueInternal();

      // PHASE 2: SMART DELTA PULL
      final hasLocal = await localDb.hasLocalProducts();
      final lastSync = await localDb.getLastSyncedAt();
      final isUpToDate = !forcePull &&
          hasLocal &&
          lastSync != null &&
          DateTime.now().toUtc().difference(lastSync.toUtc()) <
              smartPullCooldown;

      if (isUpToDate) {
        skippedPull = true;
      } else {
        final DateTime? deltaSince =
            (!forcePull && hasLocal && lastSync != null) ? lastSync : null;
        pulled = await _pullRemoteInternal(since: deltaSince);
        final nowUtc = DateTime.now().toUtc();
        await localDb.setLastSyncedAt(nowUtc);
        lastSyncedAt = nowUtc;
        if (pulled > 0 || deltaSince == null) {
          await onRemoteDataMerged?.call();
        }
      }

      pendingCount = await localDb.getPendingQueueCount();
      status = connectivity.isOnline ? SyncStatus.idle : SyncStatus.offline;
      return SyncResult(
        pushedCount: pushed,
        pulledCount: pulled,
        remainingPending: pendingCount,
        skippedPullUpToDate: skippedPull,
      );
    } catch (e) {
      lastError = e.toString();
      pendingCount = await localDb.getPendingQueueCount();
      status = connectivity.isOnline ? SyncStatus.error : SyncStatus.offline;
      debugPrint('SyncService syncNow error: $e');
      return SyncResult(
        pushedCount: pushed,
        pulledCount: pulled,
        remainingPending: pendingCount,
        error: lastError,
      );
    } finally {
      _isSyncing = false;
      _notify();
    }
  }

  /// Hanya menjalankan Push Outbox Queue (mis. langsung setelah transaksi online)
  Future<int> pushPendingQueue() async {
    if (_isSyncing || !connectivity.isOnline || !remote.isLive) return 0;
    _isSyncing = true;
    status = SyncStatus.syncing;
    lastError = null;
    _notify();

    try {
      final pushed = await _pushQueueInternal();
      pendingCount = await localDb.getPendingQueueCount();
      status = connectivity.isOnline ? SyncStatus.idle : SyncStatus.offline;
      return pushed;
    } catch (e) {
      lastError = e.toString();
      pendingCount = await localDb.getPendingQueueCount();
      status = connectivity.isOnline ? SyncStatus.error : SyncStatus.offline;
      return 0;
    } finally {
      _isSyncing = false;
      _notify();
    }
  }

  Future<int> _pushQueueInternal() async {
    final queue = await localDb.getPendingQueue();
    int pushed = 0;

    for (final item in queue) {
      bool success = false;
      String? lastErr;

      // Retry ringan (maks 2 percobaan ulang) untuk error jaringan sementara
      for (int attempt = 0; attempt < 3; attempt++) {
        try {
          final uploadedImageUrl = await remote.pushQueueItem(item);
          if (uploadedImageUrl != null && item.entityTable == 'products') {
            await localDb.updateProductImageUrl(
                item.entityId, uploadedImageUrl);
          } else if (uploadedImageUrl != null &&
              item.entityTable == 'store_settings') {
            await localDb.updateStoreLogoUrl(uploadedImageUrl);
          }
          await localDb.markEntitySynced(item.entityTable, item.entityId);
          await localDb.removeQueueItem(item.id);
          pushed++;
          success = true;
          break;
        } catch (e) {
          lastErr = e.toString();
          if (attempt < 2) {
            await Future.delayed(Duration(milliseconds: 250 * (attempt + 1)));
          }
        }
      }

      if (!success) {
        await localDb.recordQueueFailure(
            item.id, lastErr ?? 'Gagal push ke Supabase');
        // Hentikan batch agar urutan FIFO tetap terjaga (mis. produk sebelum transaksi)
        throw Exception(lastErr ?? 'Gagal mengirim antrean sinkronisasi');
      }
    }

    return pushed;
  }

  Future<int> _pullRemoteInternal({DateTime? since}) async {
    int mergedCount = 0;

    final remoteProducts = await remote.fetchProducts(since: since);
    for (final p in remoteProducts) {
      await localDb.saveProduct(p, isSynced: true, respectLocalUnsynced: true);
      mergedCount++;
    }

    if (since != null) {
      final remoteVariants = await remote.fetchUpdatedVariantsSince(since);
      for (final v in remoteVariants) {
        await localDb.saveVariant(v, isSynced: true, respectLocalUnsynced: true);
        mergedCount++;
      }
    }

    final remoteMembers = await remote.fetchMembers(since: since);
    for (final m in remoteMembers) {
      await localDb.saveMember(m, isSynced: true, respectLocalUnsynced: true);
      mergedCount++;
    }

    final remoteVouchers = await remote.fetchVouchers(since: since);
    for (final v in remoteVouchers) {
      await localDb.saveVoucher(v, isSynced: true, respectLocalUnsynced: true);
      mergedCount++;
    }

    final remoteTx = await remote.fetchTransactions(since: since);
    for (final tx in remoteTx) {
      await localDb.saveTransaction(tx,
          isSynced: true, respectLocalUnsynced: true);
      mergedCount++;
    }

    final remoteMutations = await remote.fetchStockMutations(since: since);
    for (final mut in remoteMutations) {
      await localDb.saveStockMutation(mut,
          isSynced: true, respectLocalUnsynced: true);
      mergedCount++;
    }

    final remoteExpenses = await remote.fetchExpenses(since: since);
    for (final exp in remoteExpenses) {
      await localDb.saveExpense(exp,
          isSynced: true, respectLocalUnsynced: true);
      mergedCount++;
    }

    final remoteClosings = await remote.fetchDailyClosings(since: since);
    for (final cl in remoteClosings) {
      await localDb.saveDailyClosing(cl,
          isSynced: true, respectLocalUnsynced: true);
      mergedCount++;
    }

    final remoteStaff = await remote.fetchStaffUsers(since: since);
    for (final u in remoteStaff) {
      await localDb.saveStaffUser(u, isSynced: true, respectLocalUnsynced: true);
      mergedCount++;
    }

    final remoteSettings = await remote.fetchSettings(since: since);
    if (remoteSettings != null) {
      await localDb.saveSettings(remoteSettings,
          isSynced: true, respectLocalUnsynced: true);
      mergedCount++;
    }

    return mergedCount;
  }

  void _notify() {
    if (_disposed) return;
    onStateChanged?.call();
  }

  void dispose() {
    _disposed = true;
    _connSub?.cancel();
    connectivity.dispose();
  }
}
