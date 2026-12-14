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
  bool _followUpPushRequested = false;
  Future<void>? _activeSyncFuture;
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

    if (connectivity.isOnline && remote.isLive) {
      if (_isSyncing) {
        _followUpPushRequested = true;
      } else {
        await pushPendingQueue();
      }
    }
  }

  /// Menjalankan siklus sinkronisasi penuh: Push FIFO -> Smart Delta Pull
  Future<SyncResult> syncNow({bool forcePull = false}) async {
    if (_isSyncing && _activeSyncFuture != null) {
      await _activeSyncFuture;
      if (_disposed) return SyncResult(remainingPending: pendingCount);
      if (!forcePull) {
        pendingCount = await localDb.getPendingQueueCount();
        if (pendingCount == 0 && status != SyncStatus.error) {
          return SyncResult(remainingPending: 0, skippedPullUpToDate: true);
        }
      }
    }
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

    final completer = Completer<void>();
    _activeSyncFuture = completer.future;
    _isSyncing = true;
    _followUpPushRequested = false;
    status = SyncStatus.syncing;
    lastError = null;
    _notify();

    int pushed = 0;
    int pulled = 0;
    bool skippedPull = false;

    try {
      // PHASE 1: PUSH FIFO OUTBOX QUEUE (loop hingga seluruh antrean tuntas)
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
      _activeSyncFuture = null;
      if (!completer.isCompleted) completer.complete();
      _notify();
      if (_followUpPushRequested &&
          connectivity.isOnline &&
          remote.isLive &&
          !_disposed) {
        _followUpPushRequested = false;
        unawaited(pushPendingQueue());
      }
    }
  }

  /// Hanya menjalankan Push Outbox Queue (mis. langsung setelah transaksi online)
  Future<int> pushPendingQueue() async {
    if (_disposed || !connectivity.isOnline || !remote.isLive) return 0;
    if (_isSyncing) {
      _followUpPushRequested = true;
      return 0;
    }
    final completer = Completer<void>();
    _activeSyncFuture = completer.future;
    _isSyncing = true;
    _followUpPushRequested = false;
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
      _activeSyncFuture = null;
      if (!completer.isCompleted) completer.complete();
      _notify();
      if (_followUpPushRequested &&
          connectivity.isOnline &&
          remote.isLive &&
          !_disposed) {
        _followUpPushRequested = false;
        unawaited(pushPendingQueue());
      }
    }
  }

  Future<int> _pushQueueInternal() async {
    int pushed = 0;

    while (!_disposed && connectivity.isOnline && remote.isLive) {
      final queue = await localDb.getPendingQueue();
      if (queue.isEmpty) break;

      for (final item in queue) {
        if (_disposed || !connectivity.isOnline) break;
        bool success = false;
        String? lastErr;

        // Retry ringan (maks 2 percobaan ulang) + self-healing FK (PostgreSQL 23503)
        bool fkHealed = false;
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
            final isFkViolation = lastErr.contains('23503') ||
                lastErr.toLowerCase().contains('foreign key constraint');
            if (isFkViolation && !fkHealed) {
              fkHealed = true;
              final healed = await _healMissingParentsForQueueItem(item);
              if (healed) {
                // Langsung coba ulang push item setelah parent selesai di-upsert ke Supabase
                continue;
              }
            }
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
    }

    return pushed;
  }

  /// Self-Healing untuk PostgreSQL Foreign Key Violation (code 23503):
  /// Jika child record (`product_variants`, `stock_mutations`, `transactions`,
  /// `restock_receipts`, `defect_returns`) gagal dikirim karena parent (`products`
  /// atau `members`) belum ada di Supabase, otomatis push parent dari SQLite lokal dulu.
  Future<bool> _healMissingParentsForQueueItem(SyncQueueItem item) async {
    bool healedAny = false;
    final payload = item.payload;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    // 1. Kumpulkan semua product_id yang direferensikan
    final productIds = <String>{};
    final directPid = payload['product_id']?.toString();
    if (directPid != null && directPid.isNotEmpty) {
      productIds.add(directPid);
    }
    final txItems = payload['_items'];
    if (txItems is List) {
      for (final raw in txItems) {
        if (raw is Map) {
          final pid = raw['product_id']?.toString();
          if (pid != null && pid.isNotEmpty) productIds.add(pid);
        }
      }
    }

    if (productIds.isNotEmpty) {
      final localProducts = await localDb.getProducts();
      for (final pid in productIds) {
        final match = localProducts.where((p) => p.id == pid).firstOrNull;
        if (match == null) continue;
        try {
          final parentItem = SyncQueueItem(
            id: -1,
            entityTable: 'products',
            entityId: match.id,
            action: 'upsert',
            payload: {
              'id': match.id,
              'sku': match.sku,
              'name': match.name,
              'category': match.category,
              'price': match.price,
              'discount_price': match.discountPrice,
              'cost_price': match.costPrice,
              'image_url': match.imageUrl,
              'badge': match.badge,
              'description': match.description,
              'is_active': true,
              'updated_at': nowIso,
              '_variants': match.variants
                  .map((v) => {...v.toJson(), 'updated_at': nowIso})
                  .toList(),
            },
            createdAt: DateTime.now(),
          );
          await remote.pushQueueItem(parentItem);
          healedAny = true;
        } catch (e) {
          debugPrint('FK self-heal product $pid failed: $e');
        }
      }
    }

    // 2. Pastikan member parent juga ada jika direferensikan oleh transaksi
    final memberId = payload['member_id']?.toString();
    if (memberId != null && memberId.isNotEmpty) {
      final localMembers = await localDb.getMembers();
      final mem = localMembers.where((m) => m.id == memberId).firstOrNull;
      if (mem != null) {
        try {
          final memItem = SyncQueueItem(
            id: -2,
            entityTable: 'members',
            entityId: mem.id,
            action: 'upsert',
            payload: {
              'id': mem.id,
              'name': mem.name,
              'phone': mem.phone,
              'email': mem.email,
              'tier': mem.tier,
              'discount_percent': mem.discountPercent,
              'points': mem.points,
              'total_spent': mem.totalSpent,
              'preferences': mem.preferences,
              'updated_at': nowIso,
            },
            createdAt: DateTime.now(),
          );
          await remote.pushQueueItem(memItem);
          healedAny = true;
        } catch (e) {
          debugPrint('FK self-heal member $memberId failed: $e');
        }
      }
    }

    return healedAny;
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

    final remoteRestocks = await remote.fetchRestockReceipts(since: since);
    for (final r in remoteRestocks) {
      await localDb.saveRestockReceipt(r, isSynced: true);
      mergedCount++;
    }

    final remoteDefects = await remote.fetchDefectReturns(since: since);
    for (final d in remoteDefects) {
      await localDb.saveDefectReturn(d, isSynced: true);
      mergedCount++;
    }

    final remoteAudits = await remote.fetchStockOpnameAudits(since: since);
    for (final a in remoteAudits) {
      await localDb.saveStockOpnameAudit(a, isSynced: true);
      mergedCount++;
    }

    final remoteTransfers = await remote.fetchFloorTransfers(since: since);
    for (final t in remoteTransfers) {
      await localDb.saveFloorTransfer(t, isSynced: true);
      mergedCount++;
    }

    final remoteOrders = await remote.fetchRestockOrders(since: since);
    for (final o in remoteOrders) {
      await localDb.saveRestockOrder(o, isSynced: true);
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
