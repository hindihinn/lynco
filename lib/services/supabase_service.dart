import 'dart:convert';
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import '../config/supabase_config.dart';
import '../models/models.dart';
import 'local_database_service.dart';

class StorageStats {
  final int fileCount;
  final int totalBytes;

  StorageStats({required this.fileCount, required this.totalBytes});

  double get totalMB => totalBytes / (1024 * 1024);
}

/// Service remote Supabase yang sepenuhnya IDEMPOTEN (`upsert` berbasis UUID lokal)
/// dan mendukung Smart Delta Pull (`since`) untuk arsitektur Offline-First.
class SupabaseService {
  final Uuid _uuid = const Uuid();
  final bool supabaseInitialized;
  final SupabaseClient? _clientOverride;

  SupabaseService({
    this.supabaseInitialized = false,
    SupabaseClient? clientOverride,
  }) : _clientOverride = clientOverride;

  bool get isLive => supabaseInitialized && SupabaseConfig.isConfigured;

  SupabaseClient get _client => _clientOverride ?? Supabase.instance.client;

  // =========================================================================
  // SUPABASE STORAGE: UPLOAD FOTO PRODUK & MONITORING PENGGUNAAN STORAGE
  // =========================================================================
  Future<String?> uploadProductImage({
    required Uint8List bytes,
    required String originalFileName,
  }) async {
    if (!isLive) return null;

    final ext = originalFileName.contains('.')
        ? originalFileName.split('.').last.toLowerCase()
        : 'jpg';
    final safeExt = ['jpg', 'jpeg', 'png', 'webp'].contains(ext) ? ext : 'jpg';
    final mime = safeExt == 'png'
        ? 'image/png'
        : safeExt == 'webp'
            ? 'image/webp'
            : 'image/jpeg';

    final filePath =
        'catalog/${DateTime.now().millisecondsSinceEpoch}_${_uuid.v4().substring(0, 8)}.$safeExt';

    await _client.storage.from(SupabaseConfig.productImagesBucket).uploadBinary(
          filePath,
          bytes,
          fileOptions: FileOptions(
            contentType: mime,
            cacheControl: '3600',
            upsert: false,
          ),
        );

    return _client.storage
        .from(SupabaseConfig.productImagesBucket)
        .getPublicUrl(filePath);
  }

  Future<String?> uploadStoreLogo({
    required Uint8List bytes,
    required String originalFileName,
  }) async {
    if (!isLive) return null;

    final ext = originalFileName.contains('.')
        ? originalFileName.split('.').last.toLowerCase()
        : 'png';
    final safeExt = ['jpg', 'jpeg', 'png', 'webp'].contains(ext) ? ext : 'png';
    final mime = safeExt == 'png'
        ? 'image/png'
        : safeExt == 'webp'
            ? 'image/webp'
            : 'image/jpeg';

    final filePath =
        'branding/store_logo_${DateTime.now().millisecondsSinceEpoch}.$safeExt';

    await _client.storage.from(SupabaseConfig.productImagesBucket).uploadBinary(
          filePath,
          bytes,
          fileOptions: FileOptions(
            contentType: mime,
            cacheControl: '3600',
            upsert: true,
          ),
        );

    return _client.storage
        .from(SupabaseConfig.productImagesBucket)
        .getPublicUrl(filePath);
  }

  Future<StorageStats> fetchStorageStats() async {
    if (!isLive) {
      return StorageStats(fileCount: 8, totalBytes: 3420000);
    }
    try {
      int fileCount = 0;
      int totalBytes = 0;
      for (final folder in ['catalog', 'branding', '']) {
        final files = await _client.storage
            .from(SupabaseConfig.productImagesBucket)
            .list(path: folder.isEmpty ? null : folder);
        for (final f in files) {
          final size = f.metadata?['size'];
          if (size is int) {
            fileCount++;
            totalBytes += size;
          }
        }
      }
      return StorageStats(fileCount: fileCount, totalBytes: totalBytes);
    } catch (_) {
      return StorageStats(fileCount: 0, totalBytes: 0);
    }
  }

  /// Mengambil statistik ukuran database PostgreSQL aktual via RPC `get_database_storage_stats`.
  /// Jika offline atau RPC belum dipasang di Supabase, fallback aman ke estimasi lokal.
  Future<DatabaseUsageStats> fetchDatabaseUsageStats({
    required DatabaseUsageStats localFallback,
  }) async {
    if (!isLive) return localFallback;
    const tableLabels = <String, String>{
      'products': 'Produk Master',
      'product_variants': 'Varian & Stok Lantai',
      'transactions': 'Transaksi Penjualan',
      'transaction_items': 'Detail Item Transaksi',
      'stock_mutations': 'Kartu Stok & Mutasi',
      'members': 'Member VIP',
      'vouchers': 'Promo & Voucher',
      'cash_expenses': 'Buku Kas & Petty Cash',
      'daily_closings': 'Laporan Tutup Kasir',
      'staff_users': 'User & Staff Toko',
      'store_settings': 'Pengaturan Toko',
    };
    try {
      final res = await _client.rpc('get_database_storage_stats');
      if (res is Map) {
        final dbBytes = (res['db_size_bytes'] as num?)?.toInt() ?? 0;
        final limitBytes =
            (res['db_limit_bytes'] as num?)?.toInt() ?? (500 * 1024 * 1024);
        final rawTables = (res['tables'] as List?) ?? [];
        final tables = rawTables.map((item) {
          final m = Map<String, dynamic>.from(item as Map);
          final name = m['table_name']?.toString() ?? '';
          return TableStorageMetric(
            tableName: name,
            label: tableLabels[name] ?? name,
            rowCount: (m['row_count'] as num?)?.toInt() ?? 0,
            bytes: (m['total_bytes'] as num?)?.toInt() ?? 0,
          );
        }).toList();
        return DatabaseUsageStats(
          totalBytes: dbBytes,
          limitBytes: limitBytes,
          localSqliteBytes: localFallback.localSqliteBytes,
          isLiveRemoteRpc: true,
          tables: tables.isEmpty ? localFallback.tables : tables,
        );
      }
    } catch (_) {
      // RPC belum dijalankan di SQL Editor Supabase -> fallback aman ke statistik lokal
    }
    return localFallback;
  }

  Future<List<StaffUser>> fetchStaffUsers({DateTime? since}) async {
    if (!isLive) return since == null ? seedStaffUsers() : [];
    try {
      var query = _client.from('staff_users').select();
      if (since != null) {
        query = query.gt('updated_at', since.toUtc().toIso8601String());
      }
      final res = await query.order('created_at', ascending: true);
      final list = (res as List)
          .map((e) => StaffUser.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (since == null && list.isEmpty) return seedStaffUsers();
      return list;
    } catch (_) {
      return since == null ? seedStaffUsers() : [];
    }
  }

  // =========================================================================
  // SMART PULL / DELTA FETCH (MENDUKUNG PARAMETER `since` AGAR HEMAT BANDWIDTH)
  // =========================================================================
  Future<List<Product>> fetchProducts({DateTime? since}) async {
    if (!isLive) return since == null ? seedProducts() : [];
    var query = _client
        .from('products')
        .select('*, product_variants(*)')
        .eq('is_active', true);
    if (since != null) {
      query = query.gt('updated_at', since.toUtc().toIso8601String());
    }
    final res = await query.order('created_at', ascending: false);
    final list = (res as List)
        .map((e) => Product.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    if (since == null && list.isEmpty) {
      final seeds = seedProducts();
      await _upsertSeedProductsToCloud(seeds);
      return seeds;
    }
    return list;
  }

  /// Jika tabel `products` di Supabase masih kosong pada sinkronisasi awal,
  /// dorong katalog awal + variannya ke cloud agar foreign key `product_variants`
  /// & `stock_mutations` selalu valid saat ada mutasi stok / transaksi.
  Future<void> _upsertSeedProductsToCloud(List<Product> seeds) async {
    if (!isLive || seeds.isEmpty) return;
    try {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final pRows = seeds
          .map((p) => {
                'id': p.id,
                'sku': p.sku,
                'name': p.name,
                'category': p.category,
                'price': p.price,
                'discount_price': p.discountPrice,
                'cost_price': p.costPrice,
                'image_url': p.imageUrl,
                'badge': p.badge,
                'description': p.description,
                'is_active': true,
                'updated_at': nowIso,
              })
          .toList();
      await _client.from('products').upsert(pRows, onConflict: 'id');

      final vRows = <Map<String, dynamic>>[];
      for (final p in seeds) {
        for (final v in p.variants) {
          vRows.add({
            ...v.toJson(),
            'updated_at': nowIso,
          });
        }
      }
      if (vRows.isNotEmpty) {
        await _client.from('product_variants').upsert(vRows, onConflict: 'id');
      }
    } catch (_) {
      // Abaikan jika gagal (mis. koneksi terputus); self-healing FK tetap aktif saat push
    }
  }

  Future<List<ProductVariant>> fetchUpdatedVariantsSince(DateTime since) async {
    if (!isLive) return [];
    final res = await _client
        .from('product_variants')
        .select()
        .gt('updated_at', since.toUtc().toIso8601String());
    return (res as List)
        .map((e) => ProductVariant.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<Member>> fetchMembers({DateTime? since}) async {
    if (!isLive) return since == null ? seedMembers() : [];
    var query = _client.from('members').select();
    if (since != null) {
      query = query.gt('created_at', since.toUtc().toIso8601String());
    }
    final res = await query.order('total_spent', ascending: false);
    final list = (res as List)
        .map((e) => Member.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    if (since == null && list.isEmpty) return seedMembers();
    return list;
  }

  Future<List<Voucher>> fetchVouchers({DateTime? since}) async {
    if (!isLive) return since == null ? seedVouchers() : [];
    var query = _client.from('vouchers').select();
    if (since != null) {
      query = query.gt('created_at', since.toUtc().toIso8601String());
    }
    final res = await query.order('created_at', ascending: false);
    final list = (res as List)
        .map((e) => Voucher.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    if (since == null && list.isEmpty) return seedVouchers();
    return list;
  }

  Future<List<TransactionRecord>> fetchTransactions({DateTime? since}) async {
    if (!isLive) return since == null ? seedTransactions() : [];
    const pageSize = 500;
    const maxRows = 5000;
    final all = <TransactionRecord>[];
    for (int offset = 0; offset < maxRows; offset += pageSize) {
      var query = _client.from('transactions').select('*, transaction_items(*)');
      if (since != null) {
        query = query.gt('created_at', since.toUtc().toIso8601String());
      }
      final res = await query
          .order('created_at', ascending: false)
          .range(offset, offset + pageSize - 1);
      final batch = (res as List)
          .map((e) => TransactionRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      all.addAll(batch);
      if (batch.length < pageSize) break;
    }
    return all;
  }

  Future<List<StockMutation>> fetchStockMutations({DateTime? since}) async {
    if (!isLive) return since == null ? seedMutations() : [];
    const pageSize = 500;
    const maxRows = 5000;
    final all = <StockMutation>[];
    for (int offset = 0; offset < maxRows; offset += pageSize) {
      var query = _client.from('stock_mutations').select();
      if (since != null) {
        query = query.gt('created_at', since.toUtc().toIso8601String());
      }
      final res = await query
          .order('created_at', ascending: false)
          .range(offset, offset + pageSize - 1);
      final batch = (res as List)
          .map((e) => StockMutation.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      all.addAll(batch);
      if (batch.length < pageSize) break;
    }
    return all;
  }

  Future<List<CashExpense>> fetchExpenses({DateTime? since}) async {
    if (!isLive) return since == null ? seedExpenses() : [];
    var query = _client.from('cash_expenses').select();
    if (since != null) {
      query = query.gt('created_at', since.toUtc().toIso8601String());
    }
    final res = await query.order('created_at', ascending: false);
    return (res as List)
        .map((e) => CashExpense.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<DailyClosingReport>> fetchDailyClosings({DateTime? since}) async {
    if (!isLive) return [];
    try {
      var query = _client.from('daily_closings').select();
      if (since != null) {
        query = query.gt('created_at', since.toUtc().toIso8601String());
      }
      final res = await query.order('created_at', ascending: false).limit(365);
      return (res as List)
          .map((e) => DailyClosingReport.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<StoreSettings?> fetchSettings({DateTime? since}) async {
    if (!isLive) return since == null ? StoreSettings() : null;
    var query = _client.from('store_settings').select().eq('id', 1);
    if (since != null) {
      query = query.gt('updated_at', since.toUtc().toIso8601String());
    }
    final res = await query.maybeSingle();
    if (res == null) return null;
    return StoreSettings.fromJson(Map<String, dynamic>.from(res));
  }

  Future<List<RestockReceipt>> fetchRestockReceipts({DateTime? since}) async {
    if (!isLive) return [];
    try {
      var query = _client.from('restock_receipts').select();
      if (since != null) {
        query = query.gt('created_at', since.toUtc().toIso8601String());
      }
      final res = await query.order('created_at', ascending: false).limit(500);
      return (res as List)
          .map((e) => RestockReceipt.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<DefectReturnRecord>> fetchDefectReturns({DateTime? since}) async {
    if (!isLive) return [];
    try {
      var query = _client.from('defect_returns').select();
      if (since != null) {
        query = query.gt('updated_at', since.toUtc().toIso8601String());
      }
      final res = await query.order('reported_at', ascending: false).limit(500);
      return (res as List)
          .map((e) => DefectReturnRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<StockOpnameAuditRecord>> fetchStockOpnameAudits(
      {DateTime? since}) async {
    if (!isLive) return [];
    try {
      var query = _client.from('stock_opname_audits').select();
      if (since != null) {
        query = query.gt('updated_at', since.toUtc().toIso8601String());
      }
      final res =
          await query.order('conducted_at', ascending: false).limit(500);
      return (res as List)
          .map((e) =>
              StockOpnameAuditRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<FloorTransferRecord>> fetchFloorTransfers(
      {DateTime? since}) async {
    if (!isLive) return [];
    try {
      var query = _client.from('floor_transfers').select();
      if (since != null) {
        query = query.gt('created_at', since.toUtc().toIso8601String());
      }
      final res = await query.order('created_at', ascending: false).limit(1000);
      return (res as List)
          .map((e) => FloorTransferRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<RestockOrderRecord>> fetchRestockOrders({DateTime? since}) async {
    if (!isLive) return [];
    try {
      var query = _client.from('restock_orders').select();
      if (since != null) {
        query = query.gt('updated_at', since.toUtc().toIso8601String());
      }
      final res = await query.order('ordered_at', ascending: false).limit(500);
      return (res as List)
          .map((e) => RestockOrderRecord.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // =========================================================================
  // IDEMPOTENT OUTBOX QUEUE DISPATCHER (PUSH TO SUPABASE)
  // Mengembalikan optional URL gambar jika ada deferred image upload
  // =========================================================================
  Future<String?> pushQueueItem(SyncQueueItem item) async {
    if (!isLive) {
      throw StateError('Supabase belum dikonfigurasi.');
    }
    final p = Map<String, dynamic>.from(item.payload);

    switch (item.entityTable) {
      case 'products':
        String? uploadedUrl;
        final imgB64 = p.remove('_pending_image_base64')?.toString();
        final imgName = p.remove('_pending_image_name')?.toString();
        final variantsList = p.remove('_variants') as List?;

        if (imgB64 != null && imgB64.isNotEmpty && imgName != null) {
          uploadedUrl = await uploadProductImage(
            bytes: base64Decode(imgB64),
            originalFileName: imgName,
          );
          if (uploadedUrl != null) {
            p['image_url'] = uploadedUrl;
          }
        }

        await _client.from('products').upsert(p, onConflict: 'id');
        if (variantsList != null && variantsList.isNotEmpty) {
          final vRows = variantsList
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          await _client.from('product_variants').upsert(vRows, onConflict: 'id');
        }
        return uploadedUrl;

      case 'product_variants':
        await _client.from('product_variants').upsert(p, onConflict: 'id');
        return null;

      case 'members':
        if (item.action == 'delete') {
          await _client.from('members').delete().eq('id', item.entityId);
        } else {
          await _client.from('members').upsert(p, onConflict: 'id');
        }
        return null;

      case 'vouchers':
        if (item.action == 'delete') {
          await _client.from('vouchers').delete().eq('id', item.entityId);
        } else {
          await _client.from('vouchers').upsert(p, onConflict: 'id');
        }
        return null;

      case 'transactions':
        final itemsList = p.remove('_items') as List?;
        await _client.from('transactions').upsert(p, onConflict: 'id');
        if (itemsList != null && itemsList.isNotEmpty) {
          // Idempoten: hapus item transaksi lama milik tx ini lalu insert ulang
          await _client
              .from('transaction_items')
              .delete()
              .eq('transaction_id', item.entityId);
          final iRows = itemsList
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          await _client.from('transaction_items').insert(iRows);
        }
        return null;

      case 'transaction_status':
        final updateMap = <String, dynamic>{
          'status': p['status'],
          if (p['return_supervisor_name'] != null)
            'return_supervisor_name': p['return_supervisor_name'],
          if (p['return_reason'] != null) 'return_reason': p['return_reason'],
          if (p['returned_at'] != null) 'returned_at': p['returned_at'],
        };
        await _client
            .from('transactions')
            .update(updateMap)
            .eq('id', item.entityId);
        return null;

      case 'restock_receipts':
        await _client.from('restock_receipts').upsert(p, onConflict: 'id');
        return null;

      case 'defect_returns':
        await _client.from('defect_returns').upsert(p, onConflict: 'id');
        return null;

      case 'stock_opname_audits':
        await _client.from('stock_opname_audits').upsert(p, onConflict: 'id');
        return null;

      case 'floor_transfers':
        await _client.from('floor_transfers').upsert(p, onConflict: 'id');
        return null;

      case 'restock_orders':
        await _client.from('restock_orders').upsert(p, onConflict: 'id');
        return null;

      case 'stock_mutations':
        await _client.from('stock_mutations').upsert(p, onConflict: 'id');
        return null;

      case 'cash_expenses':
        await _client.from('cash_expenses').upsert(p, onConflict: 'id');
        return null;

      case 'daily_closings':
        await _client.from('daily_closings').upsert(p, onConflict: 'id');
        return null;

      case 'store_settings':
        String? uploadedLogoUrl;
        final logoB64 = p.remove('_pending_logo_base64')?.toString();
        final logoName = p.remove('_pending_logo_name')?.toString();
        if (logoB64 != null && logoB64.isNotEmpty && logoName != null) {
          uploadedLogoUrl = await uploadStoreLogo(
            bytes: base64Decode(logoB64),
            originalFileName: logoName,
          );
          if (uploadedLogoUrl != null) {
            p['logo_url'] = uploadedLogoUrl;
          }
        }
        await _client.from('store_settings').upsert(p, onConflict: 'id');
        return uploadedLogoUrl;

      case 'staff_users':
        if (item.action == 'delete') {
          await _client.from('staff_users').delete().eq('id', item.entityId);
        } else {
          await _client.from('staff_users').upsert(p, onConflict: 'id');
        }
        return null;

      default:
        return null;
    }
  }

  // =========================================================================
  // SEED DATA LOKAL (DENGAN VALID UUID DETERMINISTIK)
  // =========================================================================
  static String _seedUuid(int group, int seq) {
    final g = group.toString().padLeft(4, '0');
    final s = seq.toString().padLeft(12, '0');
    return '00000000-$g-4000-8000-$s';
  }

  List<Product> seedProducts() {
    List<ProductVariant> makeMatrix(
      int prodIndex,
      String skuPrefix,
      List<Map<String, String>> colors,
      List<String> sizes,
      List<int> f1Pattern,
      List<int> f2Pattern,
    ) {
      final pid = _seedUuid(1, prodIndex);
      final list = <ProductVariant>[];
      int idx = 0;
      for (final c in colors) {
        for (final s in sizes) {
          final colCode = c['name']!.length >= 2
              ? c['name']!.substring(0, 2).toUpperCase()
              : c['name']!.toUpperCase();
          list.add(ProductVariant(
            id: _seedUuid(2, prodIndex * 100 + idx),
            productId: pid,
            colorName: c['name']!,
            colorHex: c['hex']!,
            sizeLabel: s,
            stockFloor1: f1Pattern[idx % f1Pattern.length],
            stockFloor2: f2Pattern[idx % f2Pattern.length],
            skuVariant: '$skuPrefix-$colCode-$s',
          ));
          idx++;
        }
      }
      return list;
    }

    return [
      Product(
        id: _seedUuid(1, 1),
        sku: 'LY-DRS-001',
        name: 'Aurelia Pleated Midi Dress',
        category: 'Fashion',
        price: 785000,
        costPrice: 410000,
        badge: 'Best Seller',
        imageUrl:
            'https://images.unsplash.com/photo-1595777457583-95e059d581b8?auto=format&fit=crop&w=600&q=80',
        variants: makeMatrix(
          1,
          'LY-DRS-001',
          [
            {'name': 'Dusty Rose', 'hex': '#C58E8A'},
            {'name': 'Champagne', 'hex': '#E6D5BE'},
            {'name': 'Espresso', 'hex': '#3A2A20'},
          ],
          ['XS', 'S', 'M', 'L', 'XL'],
          [3, 4, 2, 1, 0, 2, 3, 2, 1, 1],
          [2, 2, 1, 2, 1, 1, 2, 0, 2, 1],
        ),
      ),
      Product(
        id: _seedUuid(1, 2),
        sku: 'LY-BLZ-002',
        name: 'Camille Tailored Linen Blazer',
        category: 'Fashion',
        price: 890000,
        costPrice: 465000,
        badge: 'New Arrival',
        imageUrl:
            'https://images.unsplash.com/photo-1591047139829-d91aecb6caea?auto=format&fit=crop&w=600&q=80',
        variants: makeMatrix(
          2,
          'LY-BLZ-002',
          [
            {'name': 'Warm Oat', 'hex': '#D8C7B2'},
            {'name': 'Caramel', 'hex': '#A37652'},
            {'name': 'Charcoal', 'hex': '#33302E'},
          ],
          ['S', 'M', 'L', 'XL'],
          [3, 4, 2, 1, 2, 3, 1, 0],
          [1, 2, 2, 1, 2, 1, 1, 1],
        ),
      ),
      Product(
        id: _seedUuid(1, 3),
        sku: 'LY-TOP-003',
        name: 'Eloise Bow-Tie Silk Blouse',
        category: 'Fashion',
        price: 545000,
        costPrice: 280000,
        badge: 'Best Seller',
        imageUrl:
            'https://images.unsplash.com/photo-1551163943-3f6a855d1153?auto=format&fit=crop&w=600&q=80',
        variants: makeMatrix(
          3,
          'LY-TOP-003',
          [
            {'name': 'Ivory Cream', 'hex': '#F5EFE6'},
            {'name': 'Blush Pink', 'hex': '#E3B9B5'},
          ],
          ['XS', 'S', 'M', 'L'],
          [2, 4, 3, 2, 1, 3, 2, 0],
          [1, 2, 2, 1, 2, 1, 1, 1],
        ),
      ),
      Product(
        id: _seedUuid(1, 4),
        sku: 'LY-PNT-004',
        name: 'Margaux High-Waist Trousers',
        category: 'Fashion',
        price: 620000,
        costPrice: 315000,
        badge: 'New Arrival',
        imageUrl:
            'https://images.unsplash.com/photo-1594633312681-425c7b97ccd1?auto=format&fit=crop&w=600&q=80',
        variants: makeMatrix(
          4,
          'LY-PNT-004',
          [
            {'name': 'Mocha', 'hex': '#6E5544'},
            {'name': 'Alabaster', 'hex': '#EFE7DC'},
            {'name': 'Sage', 'hex': '#8B9A8B'},
          ],
          ['S', 'M', 'L', 'XL'],
          [2, 3, 1, 0, 2, 2, 1, 1],
          [1, 1, 2, 1, 1, 2, 1, 0],
        ),
      ),
      Product(
        id: _seedUuid(1, 5),
        sku: 'LY-BAG-005',
        name: 'Seraphina Structured Top-Handle Bag',
        category: 'Bags',
        price: 1290000,
        costPrice: 680000,
        badge: 'Best Seller',
        imageUrl:
            'https://images.unsplash.com/photo-1584917865442-de89df76afd3?auto=format&fit=crop&w=600&q=80',
        variants: makeMatrix(
          5,
          'LY-BAG-005',
          [
            {'name': 'Espresso', 'hex': '#3A2A20'},
            {'name': 'Dusty Rose', 'hex': '#C58E8A'},
            {'name': 'Cream', 'hex': '#F1E6D6'},
          ],
          ['Mini', 'Medium'],
          [2, 3, 2, 1, 1, 1],
          [1, 2, 1, 1, 2, 1],
        ),
      ),
      Product(
        id: _seedUuid(1, 6),
        sku: 'LY-BAG-006',
        name: 'Colette Quilted Chain Shoulder Bag',
        category: 'Bags',
        price: 1150000,
        costPrice: 590000,
        badge: 'Limited',
        imageUrl:
            'https://images.unsplash.com/photo-1566150905458-1bf1fc113f0d?auto=format&fit=crop&w=600&q=80',
        variants: makeMatrix(
          6,
          'LY-BAG-006',
          [
            {'name': 'Champagne', 'hex': '#DEC9A6'},
            {'name': 'Noir', 'hex': '#231F20'},
          ],
          ['All Size'],
          [3, 2],
          [2, 1],
        ),
      ),
      Product(
        id: _seedUuid(1, 7),
        sku: 'LY-SHO-007',
        name: 'Celeste Pointed Slingback Heels',
        category: 'Shoes',
        price: 740000,
        costPrice: 380000,
        badge: 'Best Seller',
        imageUrl:
            'https://images.unsplash.com/photo-1543163521-1bf539c55dd2?auto=format&fit=crop&w=600&q=80',
        variants: makeMatrix(
          7,
          'LY-SHO-007',
          [
            {'name': 'Nude Beige', 'hex': '#DFC4AA'},
            {'name': 'Espresso', 'hex': '#3A2A20'},
          ],
          ['36', '37', '38', '39', '40'],
          [2, 3, 2, 1, 0, 1, 2, 2, 1, 0],
          [1, 1, 2, 1, 1, 1, 1, 1, 0, 1],
        ),
      ),
      Product(
        id: _seedUuid(1, 8),
        sku: 'LY-SHO-008',
        name: 'Vivienne Satin Block Heels',
        category: 'Shoes',
        price: 695000,
        costPrice: 350000,
        badge: 'Best Seller',
        imageUrl:
            'https://images.unsplash.com/photo-1535043934128-cf0b28d52f95?auto=format&fit=crop&w=600&q=80',
        variants: makeMatrix(
          8,
          'LY-SHO-008',
          [
            {'name': 'Champagne', 'hex': '#E2CFB4'},
            {'name': 'Rose Gold', 'hex': '#D2A5A1'},
          ],
          ['36', '37', '38', '39', '40'],
          [1, 2, 3, 2, 1, 2, 1, 0, 1, 1],
          [1, 1, 1, 2, 0, 1, 2, 1, 1, 0],
        ),
      ),
    ];
  }

  List<Member> seedMembers() => [
        Member(
          id: _seedUuid(3, 1),
          name: 'Clarissa Wijaya',
          phone: '0812-3456-7890',
          email: 'clarissa@mail.com',
          tier: 'Platinum VIP',
          discountPercent: 15,
          points: 1450,
          totalSpent: 18500000,
          preferences: 'Dress size S, warna Dusty Rose & Cream',
        ),
        Member(
          id: _seedUuid(3, 2),
          name: 'Nadia Prameswari',
          phone: '0813-9876-5432',
          email: 'nadia.p@mail.com',
          tier: 'Gold VIP',
          discountPercent: 10,
          points: 820,
          totalSpent: 9450000,
          preferences: 'Tas struktur & Heels size 38',
        ),
        Member(
          id: _seedUuid(3, 3),
          name: 'Siti Rahmawati',
          phone: '0852-1122-3344',
          email: 'siti.r@mail.com',
          tier: 'Classic',
          discountPercent: 5,
          points: 290,
          totalSpent: 3150000,
          preferences: 'Blouse silk size M, warna netral',
        ),
      ];

  List<Voucher> seedVouchers() => [
        Voucher(
          id: _seedUuid(4, 1),
          code: 'LYCO10',
          title: 'Diskon Butik 10%',
          discountType: 'percent',
          discountValue: 10,
          minPurchase: 300000,
        ),
        Voucher(
          id: _seedUuid(4, 2),
          code: 'OPENING50K',
          title: 'Potongan Opening Rp 50rb',
          discountType: 'fixed',
          discountValue: 50000,
          minPurchase: 500000,
        ),
        Voucher(
          id: _seedUuid(4, 3),
          code: 'VIP15',
          title: 'Eksklusif VIP 15%',
          discountType: 'percent',
          discountValue: 15,
          minPurchase: 1000000,
        ),
      ];

  List<TransactionRecord> seedTransactions() {
    final now = DateTime.now();
    final todayBase = DateTime(now.year, now.month, now.day, 10, 15);
    return [
      TransactionRecord(
        id: _seedUuid(5, 1),
        invoiceNo: 'INV-261208-001',
        floor: 'Lantai 1',
        cashierName: 'Alya Putri',
        memberName: 'Pelanggan Umum (Walk-In)',
        subtotal: 890000,
        memberDiscount: 0,
        voucherDiscount: 0,
        taxAmount: 0,
        totalAmount: 890000,
        paymentMethod: 'Tunai',
        cashReceived: 900000,
        changeAmount: 10000,
        status: 'Selesai',
        createdAt: todayBase,
        items: [
          TransactionItemRecord(
            productId: _seedUuid(1, 2),
            variantId: _seedUuid(2, 201),
            sku: 'LY-BLZ-002',
            productName: 'Camille Tailored Linen Blazer',
            category: 'Fashion',
            colorName: 'Warm Oat',
            sizeLabel: 'M',
            qty: 1,
            unitPrice: 890000,
            costPrice: 465000,
            discountAmount: 0,
          ),
        ],
      ),
      TransactionRecord(
        id: _seedUuid(5, 2),
        invoiceNo: 'INV-261208-002',
        floor: 'Lantai 1',
        cashierName: 'Alya Putri',
        memberId: _seedUuid(3, 1),
        memberName: 'Clarissa Wijaya',
        subtotal: 2075000,
        memberDiscount: 311250,
        voucherDiscount: 0,
        taxAmount: 194013,
        totalAmount: 1957763,
        paymentMethod: 'QRIS',
        cashReceived: 1957763,
        changeAmount: 0,
        status: 'Selesai',
        createdAt: todayBase.add(const Duration(hours: 1, minutes: 20)),
        items: [
          TransactionItemRecord(
            productId: _seedUuid(1, 1),
            variantId: _seedUuid(2, 101),
            sku: 'LY-DRS-001',
            productName: 'Aurelia Pleated Midi Dress',
            category: 'Fashion',
            colorName: 'Dusty Rose',
            sizeLabel: 'S',
            qty: 1,
            unitPrice: 785000,
            costPrice: 410000,
            discountAmount: 117750,
          ),
          TransactionItemRecord(
            productId: _seedUuid(1, 5),
            variantId: _seedUuid(2, 500),
            sku: 'LY-BAG-005',
            productName: 'Seraphina Structured Top-Handle Bag',
            category: 'Bags',
            colorName: 'Espresso',
            sizeLabel: 'Mini',
            qty: 1,
            unitPrice: 1290000,
            costPrice: 680000,
            discountAmount: 193500,
          ),
        ],
      ),
      TransactionRecord(
        id: _seedUuid(5, 3),
        invoiceNo: 'INV-261208-003',
        floor: 'Lantai 2',
        cashierName: 'Rina Kusuma',
        memberId: _seedUuid(3, 2),
        memberName: 'Nadia Prameswari',
        subtotal: 1285000,
        memberDiscount: 128500,
        voucherCode: 'OPENING50K',
        voucherDiscount: 50000,
        taxAmount: 121715,
        totalAmount: 1228215,
        paymentMethod: 'Kartu EDC',
        cashReceived: 1228215,
        changeAmount: 0,
        status: 'Selesai',
        createdAt: todayBase.add(const Duration(hours: 2, minutes: 45)),
        items: [
          TransactionItemRecord(
            productId: _seedUuid(1, 3),
            variantId: _seedUuid(2, 302),
            sku: 'LY-TOP-003',
            productName: 'Eloise Bow-Tie Silk Blouse',
            category: 'Fashion',
            colorName: 'Ivory Cream',
            sizeLabel: 'M',
            qty: 1,
            unitPrice: 545000,
            costPrice: 280000,
            discountAmount: 75700,
          ),
          TransactionItemRecord(
            productId: _seedUuid(1, 7),
            variantId: _seedUuid(2, 702),
            sku: 'LY-SHO-007',
            productName: 'Celeste Pointed Slingback Heels',
            category: 'Shoes',
            colorName: 'Nude Beige',
            sizeLabel: '38',
            qty: 1,
            unitPrice: 740000,
            costPrice: 380000,
            discountAmount: 102800,
          ),
        ],
      ),
      TransactionRecord(
        id: _seedUuid(5, 4),
        invoiceNo: 'INV-261208-004',
        floor: 'Lantai 2',
        cashierName: 'Alya Putri',
        memberName: 'Pelanggan Umum (Walk-In)',
        subtotal: 695000,
        memberDiscount: 0,
        voucherDiscount: 0,
        taxAmount: 0,
        totalAmount: 695000,
        paymentMethod: 'Tunai',
        cashReceived: 700000,
        changeAmount: 5000,
        status: 'Selesai',
        createdAt: todayBase.add(const Duration(hours: 4, minutes: 10)),
        items: [
          TransactionItemRecord(
            productId: _seedUuid(1, 8),
            variantId: _seedUuid(2, 801),
            sku: 'LY-SHO-008',
            productName: 'Vivienne Satin Block Heels',
            category: 'Shoes',
            colorName: 'Champagne',
            sizeLabel: '37',
            qty: 1,
            unitPrice: 695000,
            costPrice: 350000,
            discountAmount: 0,
          ),
        ],
      ),
      TransactionRecord(
        id: _seedUuid(5, 5),
        invoiceNo: 'INV-261208-005',
        floor: 'Lantai 1',
        cashierName: 'Alya Putri',
        memberId: _seedUuid(3, 3),
        memberName: 'Siti Rahmawati',
        subtotal: 1150000,
        memberDiscount: 57500,
        voucherDiscount: 0,
        taxAmount: 120175,
        totalAmount: 1212675,
        paymentMethod: 'Transfer Bank',
        cashReceived: 1212675,
        changeAmount: 0,
        status: 'Selesai',
        createdAt: todayBase.add(const Duration(hours: 5, minutes: 35)),
        items: [
          TransactionItemRecord(
            productId: _seedUuid(1, 6),
            variantId: _seedUuid(2, 600),
            sku: 'LY-BAG-006',
            productName: 'Colette Quilted Chain Shoulder Bag',
            category: 'Bags',
            colorName: 'Champagne',
            sizeLabel: 'All Size',
            qty: 1,
            unitPrice: 1150000,
            costPrice: 590000,
            discountAmount: 57500,
          ),
        ],
      ),
    ];
  }

  List<StockMutation> seedMutations() {
    final now = DateTime.now();
    return [
      StockMutation(
        id: _seedUuid(6, 1),
        productName: 'Aurelia Pleated Midi Dress',
        variantLabel: 'Dusty Rose • S',
        floor: 'Lantai 1',
        mutationType: 'Penjualan',
        qtyChange: -1,
        stockBefore: 5,
        stockAfter: 4,
        note: 'Transaksi #INV-261208-002',
        actorName: 'Alya Putri',
        createdAt: now.subtract(const Duration(hours: 2)),
      ),
      StockMutation(
        id: _seedUuid(6, 2),
        productName: 'Celeste Pointed Slingback Heels',
        variantLabel: 'Nude Beige • 38',
        floor: 'Lantai 2',
        mutationType: 'Stok Masuk',
        qtyChange: 4,
        stockBefore: 1,
        stockAfter: 5,
        note: 'Restock mingguan gudang pusat',
        actorName: 'Alya Putri',
        createdAt: now.subtract(const Duration(hours: 6)),
      ),
      StockMutation(
        id: _seedUuid(6, 3),
        productName: 'Seraphina Structured Top-Handle Bag',
        variantLabel: 'Espresso • Medium',
        floor: 'Lantai 1',
        mutationType: 'Stok Masuk',
        qtyChange: 3,
        stockBefore: 2,
        stockAfter: 5,
        note: 'Penambahan stok display Lantai 1',
        actorName: 'Dewi Lestari',
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      StockMutation(
        id: _seedUuid(6, 4),
        productName: 'Margaux High-Waist Trousers',
        variantLabel: '12 Varian (Fashion)',
        floor: 'Lantai 1 & 2',
        mutationType: 'Produk Baru',
        qtyChange: 24,
        stockBefore: 0,
        stockAfter: 24,
        note: 'Produk masuk baru (LY-PNT-004) • Lt.1: 14 pcs, Lt.2: 10 pcs',
        actorName: 'Admin Ly & Co.',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
    ];
  }

  List<CashExpense> seedExpenses() {
    final now = DateTime.now();
    final todayBase = DateTime(now.year, now.month, now.day, 11, 25);
    return [
      CashExpense(
        id: _seedUuid(7, 1),
        receiptNo: 'PC-261208-01',
        title: 'Pembelian paper bag & pita packaging Ly & Co.',
        category: 'Perlengkapan Toko',
        amount: 85000,
        source: 'Kas Tunai',
        note: 'Restock kantong butik & pita satin',
        createdAt: todayBase,
      ),
      CashExpense(
        id: _seedUuid(7, 2),
        receiptNo: 'PC-261208-02',
        title: 'Isi ulang air mineral galon & kopi pantry toko',
        category: 'Konsumsi & Pantry',
        amount: 35000,
        source: 'Kas Tunai',
        note: 'Kebutuhan lounge & pantry staf',
        createdAt: todayBase.add(const Duration(hours: 1, minutes: 40)),
      ),
      CashExpense(
        id: _seedUuid(7, 3),
        receiptNo: 'PC-261208-03',
        title: 'Beli 2 roll kertas thermal struk mesin kasir',
        category: 'ATK & Kasir',
        amount: 30000,
        source: 'Kas Tunai',
        note: 'Stok printer kasir Lantai 1',
        createdAt: todayBase.add(const Duration(hours: 4, minutes: 15)),
      ),
      CashExpense(
        id: _seedUuid(7, 4),
        receiptNo: 'PC-261208-04',
        title: 'Biaya parkir & tip kurir pengiriman ekspedisi',
        category: 'Operasional',
        amount: 15000,
        source: 'Kas Tunai',
        note: 'Pickup paket pelanggan VIP',
        createdAt: todayBase.add(const Duration(hours: 6, minutes: 45)),
      ),
      CashExpense(
        id: _seedUuid(7, 5),
        receiptNo: 'BK-261205-01',
        title: 'Listrik & AC Butik Bulanan',
        category: 'Utilitas',
        amount: 1650000,
        source: 'Rekening BCA',
        note: 'Pembayaran tagihan bulan berjalan',
        createdAt: now.subtract(const Duration(days: 3)),
      ),
    ];
  }

  List<StaffUser> seedStaffUsers() {
    final now = DateTime.now();
    return [
      StaffUser(
        id: _seedUuid(8, 1),
        name: 'Admin Ly & Co.',
        username: 'admin@lyandco.id',
        role: StaffRoles.admin,
        floorAssignment: 'Semua Lantai',
        password: 'admin123',
        pinCode: '1234',
        phone: '0811-5000-2026',
        isActive: true,
        createdAt: now.subtract(const Duration(days: 30)),
      ),
      StaffUser(
        id: _seedUuid(8, 2),
        name: 'Dewi Lestari',
        username: 'manager@lyandco.id',
        role: StaffRoles.manager,
        floorAssignment: 'Semua Lantai',
        password: 'manager123',
        pinCode: '2345',
        phone: '0812-8800-1122',
        isActive: true,
        createdAt: now.subtract(const Duration(days: 25)),
      ),
      StaffUser(
        id: _seedUuid(8, 3),
        name: 'Alya Putri',
        username: 'alya@lyandco.id',
        role: StaffRoles.kasir,
        floorAssignment: 'Lantai 1',
        password: 'alya123',
        pinCode: '1111',
        phone: '0813-4455-6677',
        isActive: true,
        createdAt: now.subtract(const Duration(days: 20)),
      ),
      StaffUser(
        id: _seedUuid(8, 4),
        name: 'Rina Kusuma',
        username: 'rina@lyandco.id',
        role: StaffRoles.kasir,
        floorAssignment: 'Lantai 2',
        password: 'rina123',
        pinCode: '2222',
        phone: '0852-9988-7766',
        isActive: true,
        createdAt: now.subtract(const Duration(days: 15)),
      ),
    ];
  }
}
