import 'dart:convert';
import 'dart:io' show File, Platform;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import '../models/models.dart';

/// Item antrean Outbox Pattern (FIFO) untuk perubahan saat offline
class SyncQueueItem {
  final int id;
  final String entityTable;
  final String entityId;
  final String action; // create, update, upsert, delete
  final Map<String, dynamic> payload;
  final int retryCount;
  final String? lastError;
  final DateTime createdAt;

  SyncQueueItem({
    required this.id,
    required this.entityTable,
    required this.entityId,
    required this.action,
    required this.payload,
    this.retryCount = 0,
    this.lastError,
    required this.createdAt,
  });

  factory SyncQueueItem.fromRow(Map<String, Object?> row) {
    final rawPayload = row['payload_json']?.toString() ?? '{}';
    return SyncQueueItem(
      id: (row['id'] as num).toInt(),
      entityTable: row['entity_table'].toString(),
      entityId: row['entity_id'].toString(),
      action: row['action'].toString(),
      payload: Map<String, dynamic>.from(jsonDecode(rawPayload) as Map),
      retryCount: (row['retry_count'] as num?)?.toInt() ?? 0,
      lastError: row['last_error']?.toString(),
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

/// Layer Database Lokal SQLite untuk arsitektur Offline-First Ly & Co. POS.
/// Mencerminkan seluruh 10 tabel utama Supabase + metadata sinkronisasi
/// (`is_synced`, `updated_at`, `sync_action`) + `sync_queue` (Outbox) + `sync_meta`.
class LocalDatabaseService {
  static const String _dbName = 'ly_and_co_pos_offline.db';
  static const int _dbVersion = 6;

  final bool inMemory;
  final bool disabled;
  Database? _db;
  String? _resolvedDbPath;
  static bool _ffiInitialized = false;

  LocalDatabaseService({this.inMemory = false, this.disabled = false});

  bool get isSupported => !kIsWeb && !disabled;

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    _db = await _openDb();
    return _db!;
  }

  Future<void> init() async {
    if (!isSupported) return;
    await database;
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }

  bool get _needsFfi {
    if (inMemory) return true;
    if (kIsWeb) return false;
    return Platform.isWindows || Platform.isLinux || Platform.isMacOS;
  }

  Future<Database> _openDb() async {
    if (_needsFfi) {
      if (!_ffiInitialized) {
        sqfliteFfiInit();
        _ffiInitialized = true;
      }
      final factory = databaseFactoryFfi;
      final dbPath = inMemory
          ? inMemoryDatabasePath
          : p.join(await factory.getDatabasesPath(), _dbName);
      _resolvedDbPath = inMemory ? null : dbPath;
      return factory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: _dbVersion,
          onCreate: _onCreate,
          onUpgrade: _onUpgrade,
        ),
      );
    }

    final dbPath = p.join(await getDatabasesPath(), _dbName);
    _resolvedDbPath = dbPath;
    return openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createStaffUsersTable(db);
    }
    if (oldVersion < 3) {
      try {
        await db.execute('ALTER TABLE store_settings ADD COLUMN logo_url TEXT');
      } catch (_) {}
      try {
        await db
            .execute('ALTER TABLE store_settings ADD COLUMN logo_base64 TEXT');
      } catch (_) {}
    }
    if (oldVersion < 4) {
      try {
        await db.execute(
            "ALTER TABLE staff_users ADD COLUMN password TEXT NOT NULL DEFAULT 'lyco1234'");
      } catch (_) {}
    }
    if (oldVersion < 5) {
      for (final sql in [
        'ALTER TABLE products ADD COLUMN discount_price REAL',
        'ALTER TABLE transactions ADD COLUMN product_discount REAL NOT NULL DEFAULT 0',
        "ALTER TABLE transactions ADD COLUMN payment_splits_json TEXT DEFAULT '[]'",
        'ALTER TABLE transactions ADD COLUMN return_supervisor_name TEXT',
        'ALTER TABLE transactions ADD COLUMN return_reason TEXT',
        'ALTER TABLE transactions ADD COLUMN returned_at TEXT',
        "ALTER TABLE store_settings ADD COLUMN cs_contact TEXT DEFAULT ''",
      ]) {
        try {
          await db.execute(sql);
        } catch (_) {}
      }
      await _createExtendedAuditTables(db);
    }
    if (oldVersion < 6) {
      await _createSession2Tables(db);
    }
  }

  Future<void> _createSession2Tables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS floor_transfers (
        id TEXT PRIMARY KEY,
        transfer_no TEXT NOT NULL,
        product_id TEXT NOT NULL,
        product_sku TEXT DEFAULT '',
        product_name TEXT NOT NULL,
        variant_id TEXT NOT NULL,
        variant_label TEXT NOT NULL,
        from_floor TEXT NOT NULL,
        to_floor TEXT NOT NULL,
        qty INTEGER NOT NULL DEFAULT 1,
        reason TEXT DEFAULT '',
        user_name TEXT NOT NULL,
        user_role TEXT NOT NULL DEFAULT 'Kasir',
        created_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'create'
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS restock_orders (
        id TEXT PRIMARY KEY,
        po_number TEXT NOT NULL,
        product_id TEXT NOT NULL,
        product_sku TEXT DEFAULT '',
        product_name TEXT NOT NULL,
        variant_id TEXT NOT NULL,
        variant_label TEXT NOT NULL,
        target_floor TEXT NOT NULL,
        supplier_name TEXT NOT NULL,
        ordered_qty INTEGER NOT NULL DEFAULT 1,
        received_qty INTEGER NOT NULL DEFAULT 0,
        unit_cost REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'Dipesan',
        tracking_no TEXT DEFAULT '',
        note TEXT DEFAULT '',
        ordered_by TEXT NOT NULL,
        ordered_at TEXT NOT NULL,
        expected_date TEXT,
        received_at TEXT,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'create'
      )
    ''');
  }

  Future<void> _createExtendedAuditTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS restock_receipts (
        id TEXT PRIMARY KEY,
        receipt_date TEXT NOT NULL,
        supplier_name TEXT NOT NULL,
        tracking_no TEXT DEFAULT '',
        product_id TEXT NOT NULL,
        product_name TEXT NOT NULL,
        floor TEXT NOT NULL,
        total_qty INTEGER NOT NULL DEFAULT 0,
        note TEXT DEFAULT '',
        actor_name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'create'
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS defect_returns (
        id TEXT PRIMARY KEY,
        return_no TEXT NOT NULL,
        product_id TEXT NOT NULL,
        product_name TEXT NOT NULL,
        variant_id TEXT NOT NULL,
        variant_label TEXT NOT NULL,
        floor TEXT NOT NULL,
        qty INTEGER NOT NULL DEFAULT 1,
        supplier_name TEXT NOT NULL,
        tracking_no_out TEXT DEFAULT '',
        tracking_no_in TEXT DEFAULT '',
        defect_reason TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'Dilaporkan',
        reported_by TEXT NOT NULL,
        reported_at TEXT NOT NULL,
        shipped_at TEXT,
        received_at TEXT,
        resolution_note TEXT DEFAULT '',
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'create'
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_opname_audits (
        id TEXT PRIMARY KEY,
        audit_no TEXT NOT NULL,
        floor TEXT NOT NULL,
        category_filter TEXT NOT NULL DEFAULT 'Semua',
        conducted_by TEXT NOT NULL,
        conducted_role TEXT NOT NULL DEFAULT 'Kasir',
        conducted_at TEXT NOT NULL,
        total_variants_checked INTEGER NOT NULL DEFAULT 0,
        discrepancy_count INTEGER NOT NULL DEFAULT 0,
        total_qty_variance INTEGER NOT NULL DEFAULT 0,
        note TEXT DEFAULT '',
        items_json TEXT NOT NULL DEFAULT '[]',
        audit_status TEXT NOT NULL DEFAULT 'Menunggu Audit',
        audited_by TEXT,
        audited_at TEXT,
        audit_note TEXT,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'create'
      )
    ''');

    await _createSession2Tables(db);
  }

  Future<void> _createStaffUsersTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS staff_users (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        username TEXT NOT NULL,
        role TEXT NOT NULL DEFAULT 'Kasir',
        floor_assignment TEXT NOT NULL DEFAULT 'Lantai 1',
        password TEXT NOT NULL DEFAULT 'lyco1234',
        pin_code TEXT NOT NULL DEFAULT '1234',
        phone TEXT DEFAULT '',
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'upsert'
      )
    ''');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE products (
        id TEXT PRIMARY KEY,
        sku TEXT NOT NULL,
        name TEXT NOT NULL,
        category TEXT NOT NULL,
        price REAL NOT NULL DEFAULT 0,
        discount_price REAL,
        cost_price REAL NOT NULL DEFAULT 0,
        image_url TEXT,
        local_image_base64 TEXT,
        badge TEXT,
        description TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'upsert'
      )
    ''');

    await db.execute('''
      CREATE TABLE product_variants (
        id TEXT PRIMARY KEY,
        product_id TEXT NOT NULL,
        color_name TEXT NOT NULL,
        color_hex TEXT NOT NULL,
        size_label TEXT NOT NULL,
        stock_floor1 INTEGER NOT NULL DEFAULT 0,
        stock_floor2 INTEGER NOT NULL DEFAULT 0,
        sku_variant TEXT,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'upsert'
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_variants_product ON product_variants(product_id)');

    await db.execute('''
      CREATE TABLE members (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        phone TEXT NOT NULL,
        email TEXT,
        tier TEXT NOT NULL,
        discount_percent REAL NOT NULL DEFAULT 5,
        points INTEGER NOT NULL DEFAULT 0,
        total_spent REAL NOT NULL DEFAULT 0,
        preferences TEXT,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'upsert'
      )
    ''');

    await db.execute('''
      CREATE TABLE vouchers (
        id TEXT PRIMARY KEY,
        code TEXT NOT NULL,
        title TEXT NOT NULL,
        discount_type TEXT NOT NULL,
        discount_value REAL NOT NULL DEFAULT 0,
        min_purchase REAL NOT NULL DEFAULT 0,
        is_active INTEGER NOT NULL DEFAULT 1,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'upsert'
      )
    ''');

    await db.execute('''
      CREATE TABLE transactions (
        id TEXT PRIMARY KEY,
        invoice_no TEXT NOT NULL,
        floor TEXT NOT NULL,
        cashier_name TEXT NOT NULL,
        member_id TEXT,
        member_name TEXT NOT NULL,
        subtotal REAL NOT NULL DEFAULT 0,
        product_discount REAL NOT NULL DEFAULT 0,
        member_discount REAL NOT NULL DEFAULT 0,
        voucher_code TEXT,
        voucher_discount REAL NOT NULL DEFAULT 0,
        tax_amount REAL NOT NULL DEFAULT 0,
        total_amount REAL NOT NULL DEFAULT 0,
        payment_method TEXT NOT NULL,
        payment_splits_json TEXT DEFAULT '[]',
        cash_received REAL NOT NULL DEFAULT 0,
        change_amount REAL NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'Selesai',
        return_supervisor_name TEXT,
        return_reason TEXT,
        returned_at TEXT,
        created_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'upsert'
      )
    ''');

    await db.execute('''
      CREATE TABLE transaction_items (
        id TEXT PRIMARY KEY,
        transaction_id TEXT NOT NULL,
        product_id TEXT,
        variant_id TEXT,
        sku TEXT DEFAULT '',
        product_name TEXT NOT NULL,
        category TEXT DEFAULT 'Fashion',
        color_name TEXT NOT NULL,
        size_label TEXT NOT NULL,
        qty INTEGER NOT NULL DEFAULT 1,
        unit_price REAL NOT NULL DEFAULT 0,
        cost_price REAL NOT NULL DEFAULT 0,
        discount_amount REAL NOT NULL DEFAULT 0,
        note TEXT,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'upsert'
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_tx_items_tx ON transaction_items(transaction_id)');

    await db.execute('''
      CREATE TABLE stock_mutations (
        id TEXT PRIMARY KEY,
        product_id TEXT,
        variant_id TEXT,
        product_name TEXT NOT NULL,
        variant_label TEXT NOT NULL,
        floor TEXT NOT NULL,
        mutation_type TEXT NOT NULL,
        qty_change INTEGER NOT NULL DEFAULT 0,
        stock_before INTEGER NOT NULL DEFAULT 0,
        stock_after INTEGER NOT NULL DEFAULT 0,
        note TEXT,
        actor_name TEXT NOT NULL,
        created_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'upsert'
      )
    ''');

    await db.execute('''
      CREATE TABLE cash_expenses (
        id TEXT PRIMARY KEY,
        receipt_no TEXT DEFAULT '',
        title TEXT NOT NULL,
        category TEXT NOT NULL,
        amount REAL NOT NULL DEFAULT 0,
        source TEXT NOT NULL,
        note TEXT,
        created_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'upsert'
      )
    ''');

    await db.execute('''
      CREATE TABLE daily_closings (
        id TEXT PRIMARY KEY,
        document_no TEXT NOT NULL,
        report_date TEXT NOT NULL,
        floor TEXT NOT NULL,
        shift_name TEXT NOT NULL,
        cashier_name TEXT NOT NULL,
        supervisor_name TEXT NOT NULL,
        opening_float REAL NOT NULL DEFAULT 1000000,
        gross_sales REAL NOT NULL DEFAULT 0,
        total_discount REAL NOT NULL DEFAULT 0,
        net_sales REAL NOT NULL DEFAULT 0,
        cash_sales REAL NOT NULL DEFAULT 0,
        cash_expenses REAL NOT NULL DEFAULT 0,
        expected_cash REAL NOT NULL DEFAULT 0,
        denominations_json TEXT NOT NULL,
        actual_cash REAL NOT NULL DEFAULT 0,
        cash_difference REAL NOT NULL DEFAULT 0,
        reconciliation_status TEXT NOT NULL,
        deposit_to_owner REAL NOT NULL DEFAULT 0,
        cashier_notes TEXT DEFAULT '',
        created_at TEXT NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'upsert'
      )
    ''');

    await db.execute('''
      CREATE TABLE store_settings (
        id INTEGER PRIMARY KEY,
        store_name TEXT NOT NULL,
        tagline TEXT NOT NULL,
        address TEXT NOT NULL,
        instagram TEXT NOT NULL,
        phone TEXT NOT NULL,
        cs_contact TEXT DEFAULT '',
        tax_rate REAL NOT NULL DEFAULT 11,
        supervisor_pin TEXT NOT NULL,
        default_supervisor TEXT NOT NULL,
        owner_name TEXT NOT NULL,
        default_opening_float REAL NOT NULL DEFAULT 1000000,
        receipt_footer TEXT NOT NULL,
        logo_url TEXT,
        logo_base64 TEXT,
        is_synced INTEGER NOT NULL DEFAULT 1,
        updated_at TEXT NOT NULL,
        sync_action TEXT NOT NULL DEFAULT 'upsert'
      )
    ''');

    // Outbox Pattern FIFO Queue
    await db.execute('''
      CREATE TABLE sync_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entity_table TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        action TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
        'CREATE INDEX idx_sync_queue_entity ON sync_queue(entity_table, entity_id)');

    // Smart Sync Metadata (last_synced_at, has_seeded_local, etc.)
    await db.execute('''
      CREATE TABLE sync_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');

    await _createStaffUsersTable(db);
    await _createExtendedAuditTables(db);
  }

  // ===========================================================================
  // SYNC META & QUEUE HELPERS
  // ===========================================================================
  static const String _prefsMetaPrefix = 'lyco_meta_';

  bool get _canUseSharedPrefs => !disabled && !inMemory;

  Future<String?> getMeta(String key) async {
    if (disabled) return null;
    if (isSupported) {
      final db = await database;
      final rows =
          await db.query('sync_meta', where: 'key = ?', whereArgs: [key]);
      if (rows.isNotEmpty) {
        final v = rows.first['value']?.toString();
        if (v != null && v.isNotEmpty) return v;
      }
    }
    if (_canUseSharedPrefs) {
      try {
        final prefs = await SharedPreferences.getInstance();
        return prefs.getString('$_prefsMetaPrefix$key');
      } catch (_) {}
    }
    return null;
  }

  Future<void> setMeta(String key, String value) async {
    if (disabled) return;
    if (isSupported) {
      final db = await database;
      await db.insert(
        'sync_meta',
        {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    if (_canUseSharedPrefs) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('$_prefsMetaPrefix$key', value);
      } catch (_) {}
    }
  }

  Future<void> deleteMeta(String key) async {
    if (disabled) return;
    if (isSupported) {
      final db = await database;
      await db.delete('sync_meta', where: 'key = ?', whereArgs: [key]);
    }
    if (_canUseSharedPrefs) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('$_prefsMetaPrefix$key');
      } catch (_) {}
    }
  }

  Future<DateTime?> getLastSyncedAt() async {
    final raw = await getMeta('last_synced_at');
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> setLastSyncedAt(DateTime time) async {
    await setMeta('last_synced_at', time.toUtc().toIso8601String());
  }

  Future<bool> hasLocalProducts() async {
    if (!isSupported) return false;
    final db = await database;
    final res = await db.rawQuery('SELECT COUNT(*) AS cnt FROM products');
    return ((res.first['cnt'] as num?)?.toInt() ?? 0) > 0;
  }

  /// Menambahkan / memperbarui antrean Outbox secara FIFO.
  /// Jika entity_table + entity_id yang sama sudah ada di antrean (mis. update stok/toggle voucher),
  /// payload-nya diperbarui agar tidak mengirim operasi usang secara berulang.
  Future<void> enqueueSync({
    required String entityTable,
    required String entityId,
    required String action,
    required Map<String, dynamic> payload,
  }) async {
    if (!isSupported) return;
    final db = await database;
    final existing = await db.query(
      'sync_queue',
      where: 'entity_table = ? AND entity_id = ?',
      whereArgs: [entityTable, entityId],
    );
    final nowIso = DateTime.now().toUtc().toIso8601String();
    if (existing.isNotEmpty) {
      await db.update(
        'sync_queue',
        {
          'action': action,
          'payload_json': jsonEncode(payload),
          'last_error': null,
        },
        where: 'id = ?',
        whereArgs: [existing.first['id']],
      );
    } else {
      await db.insert('sync_queue', {
        'entity_table': entityTable,
        'entity_id': entityId,
        'action': action,
        'payload_json': jsonEncode(payload),
        'retry_count': 0,
        'last_error': null,
        'created_at': nowIso,
      });
    }
  }

  Future<List<SyncQueueItem>> getPendingQueue() async {
    if (!isSupported) return [];
    final db = await database;
    final rows = await db.query('sync_queue', orderBy: 'id ASC');
    return rows.map(SyncQueueItem.fromRow).toList();
  }

  Future<int> getPendingQueueCount() async {
    if (!isSupported) return 0;
    final db = await database;
    final res = await db.rawQuery('SELECT COUNT(*) AS cnt FROM sync_queue');
    return (res.first['cnt'] as num?)?.toInt() ?? 0;
  }

  Future<void> removeQueueItem(int queueId) async {
    if (!isSupported) return;
    final db = await database;
    await db.delete('sync_queue', where: 'id = ?', whereArgs: [queueId]);
  }

  Future<void> recordQueueFailure(int queueId, String errorMsg) async {
    if (!isSupported) return;
    final db = await database;
    await db.rawUpdate(
      'UPDATE sync_queue SET retry_count = retry_count + 1, last_error = ? WHERE id = ?',
      [errorMsg, queueId],
    );
  }

  Future<void> markEntitySynced(String table, String entityId) async {
    if (!isSupported) return;
    final db = await database;
    if (table == 'store_settings') {
      await db.update(
        'store_settings',
        {'is_synced': 1},
        where: 'id = ?',
        whereArgs: [1],
      );
      return;
    }
    const allowedTables = {
      'products',
      'product_variants',
      'members',
      'vouchers',
      'transactions',
      'transaction_items',
      'stock_mutations',
      'cash_expenses',
      'daily_closings',
      'staff_users',
      'restock_receipts',
      'defect_returns',
      'stock_opname_audits',
      'floor_transfers',
      'restock_orders',
    };
    if (!allowedTables.contains(table)) return;
    await db.update(
      table,
      {'is_synced': 1},
      where: 'id = ?',
      whereArgs: [entityId],
    );
    if (table == 'transactions') {
      await db.update(
        'transaction_items',
        {'is_synced': 1},
        where: 'transaction_id = ?',
        whereArgs: [entityId],
      );
    }
  }

  Future<bool> _isLocallyUnsynced(Database db, String table, Object id) async {
    final rows = await db.query(
      table,
      columns: ['is_synced'],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) return false;
    return ((rows.first['is_synced'] as num?)?.toInt() ?? 1) == 0;
  }

  // ===========================================================================
  // READ ALL LOCAL DATA (CACHE-FIRST)
  // ===========================================================================
  Future<List<Product>> getProducts() async {
    if (!isSupported) return [];
    final db = await database;
    final pRows = await db.query(
      'products',
      where: 'is_active = ?',
      whereArgs: [1],
      orderBy: 'created_at DESC',
    );
    final vRows = await db.query('product_variants');

    final variantsByProduct = <String, List<ProductVariant>>{};
    for (final vr in vRows) {
      final pid = vr['product_id'].toString();
      variantsByProduct.putIfAbsent(pid, () => []).add(
            ProductVariant(
              id: vr['id'].toString(),
              productId: pid,
              colorName: vr['color_name']?.toString() ?? 'Default',
              colorHex: vr['color_hex']?.toString() ?? '#3A2A20',
              sizeLabel: vr['size_label']?.toString() ?? 'All Size',
              stockFloor1: (vr['stock_floor1'] as num?)?.toInt() ?? 0,
              stockFloor2: (vr['stock_floor2'] as num?)?.toInt() ?? 0,
              skuVariant: vr['sku_variant']?.toString(),
            ),
          );
    }

    return pRows.map((pr) {
      final pid = pr['id'].toString();
      final b64 = pr['local_image_base64']?.toString();
      Uint8List? localBytes;
      if (b64 != null && b64.isNotEmpty) {
        try {
          localBytes = base64Decode(b64);
        } catch (_) {}
      }
      final basePrice = (pr['price'] as num?)?.toDouble() ?? 0;
      final discPrice = (pr['discount_price'] as num?)?.toDouble();
      return Product(
        id: pid,
        sku: pr['sku']?.toString() ?? '',
        name: pr['name']?.toString() ?? '',
        category: pr['category']?.toString() ?? 'Fashion',
        price: basePrice,
        discountPrice:
            (discPrice != null && discPrice > 0 && discPrice < basePrice)
                ? discPrice
                : null,
        costPrice: (pr['cost_price'] as num?)?.toDouble() ?? 0,
        imageUrl: pr['image_url']?.toString(),
        localImageBytes: localBytes,
        badge: pr['badge']?.toString(),
        description: pr['description']?.toString(),
        variants: variantsByProduct[pid] ?? [],
      );
    }).toList();
  }

  Future<List<Member>> getMembers() async {
    if (!isSupported) return [];
    final db = await database;
    final rows = await db.query('members', orderBy: 'total_spent DESC');
    return rows
        .map((r) => Member(
              id: r['id'].toString(),
              name: r['name']?.toString() ?? '',
              phone: r['phone']?.toString() ?? '',
              email: r['email']?.toString(),
              tier: r['tier']?.toString() ?? 'Classic',
              discountPercent: (r['discount_percent'] as num?)?.toDouble() ?? 5,
              points: (r['points'] as num?)?.toInt() ?? 0,
              totalSpent: (r['total_spent'] as num?)?.toDouble() ?? 0,
              preferences: r['preferences']?.toString(),
            ))
        .toList();
  }

  Future<List<Voucher>> getVouchers() async {
    if (!isSupported) return [];
    final db = await database;
    final rows = await db.query('vouchers', orderBy: 'updated_at DESC');
    return rows
        .map((r) => Voucher(
              id: r['id'].toString(),
              code: r['code']?.toString() ?? '',
              title: r['title']?.toString() ?? '',
              discountType: r['discount_type']?.toString() ?? 'percent',
              discountValue: (r['discount_value'] as num?)?.toDouble() ?? 0,
              minPurchase: (r['min_purchase'] as num?)?.toDouble() ?? 0,
              isActive: ((r['is_active'] as num?)?.toInt() ?? 1) == 1,
            ))
        .toList();
  }

  Future<List<TransactionRecord>> getTransactions() async {
    if (!isSupported) return [];
    final db = await database;
    final txRows =
        await db.query('transactions', orderBy: 'created_at DESC', limit: 5000);
    final itemRows = await db.query('transaction_items');

    final itemsByTx = <String, List<TransactionItemRecord>>{};
    for (final ir in itemRows) {
      final tid = ir['transaction_id'].toString();
      itemsByTx.putIfAbsent(tid, () => []).add(
            TransactionItemRecord(
              productId: ir['product_id']?.toString() ?? '',
              variantId: ir['variant_id']?.toString() ?? '',
              sku: ir['sku']?.toString() ?? '',
              productName: ir['product_name']?.toString() ?? '',
              category: ir['category']?.toString() ?? 'Fashion',
              colorName: ir['color_name']?.toString() ?? '',
              sizeLabel: ir['size_label']?.toString() ?? '',
              qty: (ir['qty'] as num?)?.toInt() ?? 1,
              unitPrice: (ir['unit_price'] as num?)?.toDouble() ?? 0,
              costPrice: (ir['cost_price'] as num?)?.toDouble() ?? 0,
              discountAmount: (ir['discount_amount'] as num?)?.toDouble() ?? 0,
              note: ir['note']?.toString(),
            ),
          );
    }

    return txRows.map((r) {
      final tid = r['id'].toString();
      List<PaymentSplit> splits = const [];
      final rawSplitsStr = r['payment_splits_json']?.toString();
      if (rawSplitsStr != null && rawSplitsStr.isNotEmpty) {
        try {
          final decoded = jsonDecode(rawSplitsStr) as List;
          splits = decoded
              .map((e) => PaymentSplit.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        } catch (_) {}
      }
      return TransactionRecord(
        id: tid,
        invoiceNo: r['invoice_no']?.toString() ?? '',
        floor: r['floor']?.toString() ?? 'Lantai 1',
        cashierName: r['cashier_name']?.toString() ?? 'Alya Putri',
        memberId: r['member_id']?.toString(),
        memberName: r['member_name']?.toString() ?? 'Pelanggan Umum (Walk-In)',
        subtotal: (r['subtotal'] as num?)?.toDouble() ?? 0,
        productDiscount: (r['product_discount'] as num?)?.toDouble() ?? 0,
        memberDiscount: (r['member_discount'] as num?)?.toDouble() ?? 0,
        voucherCode: r['voucher_code']?.toString(),
        voucherDiscount: (r['voucher_discount'] as num?)?.toDouble() ?? 0,
        taxAmount: (r['tax_amount'] as num?)?.toDouble() ?? 0,
        totalAmount: (r['total_amount'] as num?)?.toDouble() ?? 0,
        paymentMethod: r['payment_method']?.toString() ?? 'QRIS',
        paymentSplits: splits,
        cashReceived: (r['cash_received'] as num?)?.toDouble() ?? 0,
        changeAmount: (r['change_amount'] as num?)?.toDouble() ?? 0,
        status: r['status']?.toString() ?? 'Selesai',
        returnSupervisorName: r['return_supervisor_name']?.toString(),
        returnReason: r['return_reason']?.toString(),
        returnedAt: DateTime.tryParse(r['returned_at']?.toString() ?? ''),
        createdAt: DateTime.tryParse(r['created_at']?.toString() ?? '') ??
            DateTime.now(),
        items: itemsByTx[tid] ?? [],
      );
    }).toList();
  }

  Future<List<StockMutation>> getStockMutations() async {
    if (!isSupported) return [];
    final db = await database;
    final rows = await db.query('stock_mutations',
        orderBy: 'created_at DESC', limit: 5000);
    return rows
        .map((r) => StockMutation(
              id: r['id'].toString(),
              productName: r['product_name']?.toString() ?? '',
              variantLabel: r['variant_label']?.toString() ?? '',
              floor: r['floor']?.toString() ?? 'Lantai 1',
              mutationType: r['mutation_type']?.toString() ?? 'Stok Masuk',
              qtyChange: (r['qty_change'] as num?)?.toInt() ?? 0,
              stockBefore: (r['stock_before'] as num?)?.toInt() ?? 0,
              stockAfter: (r['stock_after'] as num?)?.toInt() ?? 0,
              note: r['note']?.toString() ?? '',
              actorName: r['actor_name']?.toString() ?? 'Alya Putri',
              createdAt: DateTime.tryParse(r['created_at']?.toString() ?? '') ??
                  DateTime.now(),
            ))
        .toList();
  }

  Future<List<CashExpense>> getExpenses() async {
    if (!isSupported) return [];
    final db = await database;
    final rows = await db.query('cash_expenses', orderBy: 'created_at DESC');
    return rows
        .map((r) => CashExpense(
              id: r['id'].toString(),
              receiptNo: r['receipt_no']?.toString() ?? '',
              title: r['title']?.toString() ?? '',
              category: r['category']?.toString() ?? 'Operasional',
              amount: (r['amount'] as num?)?.toDouble() ?? 0,
              source: r['source']?.toString() ?? 'Kas Tunai',
              note: r['note']?.toString() ?? '',
              createdAt: DateTime.tryParse(r['created_at']?.toString() ?? '') ??
                  DateTime.now(),
            ))
        .toList();
  }

  Future<List<DailyClosingReport>> getDailyClosings() async {
    if (!isSupported) return [];
    final db = await database;
    final rows =
        await db.query('daily_closings', orderBy: 'created_at DESC', limit: 365);
    return rows.map((r) {
      final rawDenom =
          jsonDecode(r['denominations_json']?.toString() ?? '{}') as Map;
      final denomMap = <int, int>{};
      for (final d in DailyClosingReport.standardDenominations) {
        denomMap[d] = (rawDenom[d.toString()] as num?)?.toInt() ?? 0;
      }
      return DailyClosingReport(
        id: r['id'].toString(),
        documentNo: r['document_no']?.toString() ?? '',
        reportDate: DateTime.tryParse(r['report_date']?.toString() ?? '') ??
            DateTime.now(),
        floor: r['floor']?.toString() ?? 'Semua',
        shiftName: r['shift_name']?.toString() ?? 'Full Day (10.00 - 21.00)',
        cashierName: r['cashier_name']?.toString() ?? 'Alya Putri',
        supervisorName: r['supervisor_name']?.toString() ?? 'Dewi Lestari',
        openingFloat: (r['opening_float'] as num?)?.toDouble() ?? 1000000,
        grossSales: (r['gross_sales'] as num?)?.toDouble() ?? 0,
        totalDiscount: (r['total_discount'] as num?)?.toDouble() ?? 0,
        netSales: (r['net_sales'] as num?)?.toDouble() ?? 0,
        cashSales: (r['cash_sales'] as num?)?.toDouble() ?? 0,
        cashExpenses: (r['cash_expenses'] as num?)?.toDouble() ?? 0,
        expectedCash: (r['expected_cash'] as num?)?.toDouble() ?? 0,
        denominations: denomMap,
        actualCash: (r['actual_cash'] as num?)?.toDouble() ?? 0,
        cashDifference: (r['cash_difference'] as num?)?.toDouble() ?? 0,
        reconciliationStatus:
            r['reconciliation_status']?.toString() ?? 'BALANCE (SESUAI)',
        depositToOwner: (r['deposit_to_owner'] as num?)?.toDouble() ?? 0,
        cashierNotes: r['cashier_notes']?.toString() ?? '',
        createdAt: DateTime.tryParse(r['created_at']?.toString() ?? '') ??
            DateTime.now(),
      );
    }).toList();
  }

  Future<StoreSettings?> getSettings() async {
    if (!isSupported) return null;
    final db = await database;
    final rows =
        await db.query('store_settings', where: 'id = ?', whereArgs: [1]);
    if (rows.isEmpty) return null;
    final r = rows.first;
    Uint8List? logoBytes;
    final b64 = r['logo_base64']?.toString();
    if (b64 != null && b64.isNotEmpty) {
      try {
        logoBytes = base64Decode(b64);
      } catch (_) {}
    }
    return StoreSettings(
      storeName: r['store_name']?.toString() ?? 'Ly & Co.',
      tagline: r['tagline']?.toString() ?? 'FASHION • BAGS • SHOES',
      address: r['address']?.toString() ?? 'Jl. A. Yani KM 4.5, Banjarmasin',
      instagram: r['instagram']?.toString() ?? '@lyandco.official',
      phone: r['phone']?.toString() ?? '(0511) 325-8890',
      csContact: (r['cs_contact']?.toString().trim().isNotEmpty ?? false)
          ? r['cs_contact'].toString()
          : (r['phone']?.toString() ?? '0811-5000-2026 (WhatsApp CS)'),
      taxRate: (r['tax_rate'] as num?)?.toDouble() ?? 11,
      supervisorPin: r['supervisor_pin']?.toString() ?? '1234',
      defaultSupervisor: r['default_supervisor']?.toString() ?? 'Dewi Lestari',
      ownerName: r['owner_name']?.toString() ?? 'Owner Ly & Co. Boutique',
      defaultOpeningFloat:
          (r['default_opening_float'] as num?)?.toDouble() ?? 1000000,
      receiptFooter: r['receipt_footer']?.toString() ?? '',
      logoUrl: r['logo_url']?.toString(),
      logoBytes: logoBytes,
    );
  }

  // ===========================================================================
  // WRITE LOCAL ENTITIES (IS_SYNCED = 0 FOR LOCAL WRITES, 1 FOR REMOTE MERGES)
  // ===========================================================================
  Future<void> saveProduct(
    Product product, {
    required bool isSynced,
    String syncAction = 'upsert',
    bool respectLocalUnsynced = false,
  }) async {
    if (!isSupported) return;
    final db = await database;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    if (respectLocalUnsynced &&
        await _isLocallyUnsynced(db, 'products', product.id)) {
      return;
    }

    await db.insert(
      'products',
      {
        'id': product.id,
        'sku': product.sku,
        'name': product.name,
        'category': product.category,
        'price': product.price,
        'discount_price': product.discountPrice,
        'cost_price': product.costPrice,
        'image_url': product.imageUrl,
        'local_image_base64': product.localImageBytes != null
            ? base64Encode(product.localImageBytes!)
            : null,
        'badge': product.badge,
        'description': product.description,
        'is_active': 1,
        'created_at': nowIso,
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    for (final v in product.variants) {
      await saveVariant(
        v,
        isSynced: isSynced,
        syncAction: syncAction,
        respectLocalUnsynced: respectLocalUnsynced,
      );
    }
  }

  Future<void> updateProductImageUrl(String productId, String imageUrl) async {
    if (!isSupported) return;
    final db = await database;
    await db.update(
      'products',
      {
        'image_url': imageUrl,
        'local_image_base64': null,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [productId],
    );
  }

  Future<void> saveVariant(
    ProductVariant v, {
    required bool isSynced,
    String syncAction = 'upsert',
    bool respectLocalUnsynced = false,
  }) async {
    if (!isSupported) return;
    final db = await database;
    if (respectLocalUnsynced &&
        await _isLocallyUnsynced(db, 'product_variants', v.id)) {
      return;
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'product_variants',
      {
        'id': v.id,
        'product_id': v.productId,
        'color_name': v.colorName,
        'color_hex': v.colorHex,
        'size_label': v.sizeLabel,
        'stock_floor1': v.stockFloor1,
        'stock_floor2': v.stockFloor2,
        'sku_variant': v.skuVariant,
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveMember(
    Member m, {
    required bool isSynced,
    String syncAction = 'upsert',
    bool respectLocalUnsynced = false,
  }) async {
    if (!isSupported) return;
    final db = await database;
    if (respectLocalUnsynced && await _isLocallyUnsynced(db, 'members', m.id)) {
      return;
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'members',
      {
        'id': m.id,
        'name': m.name,
        'phone': m.phone,
        'email': m.email,
        'tier': m.tier,
        'discount_percent': m.discountPercent,
        'points': m.points,
        'total_spent': m.totalSpent,
        'preferences': m.preferences,
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveVoucher(
    Voucher v, {
    required bool isSynced,
    String syncAction = 'upsert',
    bool respectLocalUnsynced = false,
  }) async {
    if (!isSupported) return;
    final db = await database;
    if (respectLocalUnsynced &&
        await _isLocallyUnsynced(db, 'vouchers', v.id)) {
      return;
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'vouchers',
      {
        'id': v.id,
        'code': v.code,
        'title': v.title,
        'discount_type': v.discountType,
        'discount_value': v.discountValue,
        'min_purchase': v.minPurchase,
        'is_active': v.isActive ? 1 : 0,
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveTransaction(
    TransactionRecord tx, {
    required bool isSynced,
    String syncAction = 'upsert',
    bool respectLocalUnsynced = false,
  }) async {
    if (!isSupported) return;
    final db = await database;
    if (respectLocalUnsynced &&
        await _isLocallyUnsynced(db, 'transactions', tx.id)) {
      return;
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'transactions',
      {
        'id': tx.id,
        'invoice_no': tx.invoiceNo,
        'floor': tx.floor,
        'cashier_name': tx.cashierName,
        'member_id': tx.memberId,
        'member_name': tx.memberName,
        'subtotal': tx.subtotal,
        'product_discount': tx.productDiscount,
        'member_discount': tx.memberDiscount,
        'voucher_code': tx.voucherCode,
        'voucher_discount': tx.voucherDiscount,
        'tax_amount': tx.taxAmount,
        'total_amount': tx.totalAmount,
        'payment_method': tx.paymentMethod,
        'payment_splits_json':
            jsonEncode(tx.paymentSplits.map((e) => e.toJson()).toList()),
        'cash_received': tx.cashReceived,
        'change_amount': tx.changeAmount,
        'status': tx.status,
        'return_supervisor_name': tx.returnSupervisorName,
        'return_reason': tx.returnReason,
        'returned_at': tx.returnedAt?.toIso8601String(),
        'created_at': tx.createdAt.toIso8601String(),
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    await db.delete(
      'transaction_items',
      where: 'transaction_id = ?',
      whereArgs: [tx.id],
    );
    for (int i = 0; i < tx.items.length; i++) {
      final item = tx.items[i];
      await db.insert(
        'transaction_items',
        {
          'id': '${tx.id}_item_$i',
          'transaction_id': tx.id,
          'product_id': item.productId,
          'variant_id': item.variantId,
          'sku': item.sku,
          'product_name': item.productName,
          'category': item.category,
          'color_name': item.colorName,
          'size_label': item.sizeLabel,
          'qty': item.qty,
          'unit_price': item.unitPrice,
          'cost_price': item.costPrice,
          'discount_amount': item.discountAmount,
          'note': item.note,
          'is_synced': isSynced ? 1 : 0,
          'updated_at': nowIso,
          'sync_action': syncAction,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<void> saveStockMutation(
    StockMutation m, {
    String? productId,
    String? variantId,
    required bool isSynced,
    String syncAction = 'create',
    bool respectLocalUnsynced = false,
  }) async {
    if (!isSupported) return;
    final db = await database;
    if (respectLocalUnsynced &&
        await _isLocallyUnsynced(db, 'stock_mutations', m.id)) {
      return;
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'stock_mutations',
      {
        'id': m.id,
        'product_id': productId,
        'variant_id': variantId,
        'product_name': m.productName,
        'variant_label': m.variantLabel,
        'floor': m.floor,
        'mutation_type': m.mutationType,
        'qty_change': m.qtyChange,
        'stock_before': m.stockBefore,
        'stock_after': m.stockAfter,
        'note': m.note,
        'actor_name': m.actorName,
        'created_at': m.createdAt.toIso8601String(),
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveExpense(
    CashExpense e, {
    required bool isSynced,
    String syncAction = 'create',
    bool respectLocalUnsynced = false,
  }) async {
    if (!isSupported) return;
    final db = await database;
    if (respectLocalUnsynced &&
        await _isLocallyUnsynced(db, 'cash_expenses', e.id)) {
      return;
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'cash_expenses',
      {
        'id': e.id,
        'receipt_no': e.receiptNo,
        'title': e.title,
        'category': e.category,
        'amount': e.amount,
        'source': e.source,
        'note': e.note,
        'created_at': e.createdAt.toIso8601String(),
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveDailyClosing(
    DailyClosingReport r, {
    required bool isSynced,
    String syncAction = 'upsert',
    bool respectLocalUnsynced = false,
  }) async {
    if (!isSupported) return;
    final db = await database;
    if (respectLocalUnsynced &&
        await _isLocallyUnsynced(db, 'daily_closings', r.id)) {
      return;
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'daily_closings',
      {
        'id': r.id,
        'document_no': r.documentNo,
        'report_date': r.reportDate.toIso8601String().split('T').first,
        'floor': r.floor,
        'shift_name': r.shiftName,
        'cashier_name': r.cashierName,
        'supervisor_name': r.supervisorName,
        'opening_float': r.openingFloat,
        'gross_sales': r.grossSales,
        'total_discount': r.totalDiscount,
        'net_sales': r.netSales,
        'cash_sales': r.cashSales,
        'cash_expenses': r.cashExpenses,
        'expected_cash': r.expectedCash,
        'denominations_json': jsonEncode(
          r.denominations.map((k, v) => MapEntry(k.toString(), v)),
        ),
        'actual_cash': r.actualCash,
        'cash_difference': r.cashDifference,
        'reconciliation_status': r.reconciliationStatus,
        'deposit_to_owner': r.depositToOwner,
        'cashier_notes': r.cashierNotes,
        'created_at': r.createdAt.toIso8601String(),
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveSettings(
    StoreSettings s, {
    required bool isSynced,
    String syncAction = 'upsert',
    bool respectLocalUnsynced = false,
  }) async {
    if (!isSupported) return;
    final db = await database;
    if (respectLocalUnsynced &&
        await _isLocallyUnsynced(db, 'store_settings', 1)) {
      return;
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'store_settings',
      {
        'id': 1,
        'store_name': s.storeName,
        'tagline': s.tagline,
        'address': s.address,
        'instagram': s.instagram,
        'phone': s.phone,
        'cs_contact': s.csContact,
        'tax_rate': s.taxRate,
        'supervisor_pin': s.supervisorPin,
        'default_supervisor': s.defaultSupervisor,
        'owner_name': s.ownerName,
        'default_opening_float': s.defaultOpeningFloat,
        'receipt_footer': s.receiptFooter,
        'logo_url': s.logoUrl,
        'logo_base64': s.logoBytes != null ? base64Encode(s.logoBytes!) : null,
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> updateStoreLogoUrl(String logoUrl) async {
    if (!isSupported) return;
    final db = await database;
    await db.update(
      'store_settings',
      {
        'logo_url': logoUrl,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [1],
    );
  }

  Future<List<StaffUser>> getStaffUsers() async {
    if (!isSupported) return [];
    final db = await database;
    final rows = await db.query('staff_users', orderBy: 'created_at ASC');
    return rows.map((r) => StaffUser.fromJson(r)).toList();
  }

  Future<void> saveStaffUser(
    StaffUser u, {
    required bool isSynced,
    String syncAction = 'upsert',
    bool respectLocalUnsynced = false,
  }) async {
    if (!isSupported) return;
    final db = await database;
    if (respectLocalUnsynced &&
        await _isLocallyUnsynced(db, 'staff_users', u.id)) {
      return;
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'staff_users',
      {
        'id': u.id,
        'name': u.name,
        'username': u.username,
        'role': u.role,
        'floor_assignment': u.floorAssignment,
        'password': u.password,
        'pin_code': u.pinCode,
        'phone': u.phone,
        'is_active': u.isActive ? 1 : 0,
        'created_at': u.createdAt.toIso8601String(),
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> deleteStaffUser(String id) async {
    if (!isSupported) return;
    final db = await database;
    await db.delete('staff_users', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteMember(String id) async {
    if (!isSupported) return;
    final db = await database;
    await db.delete('members', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteVoucher(String id) async {
    if (!isSupported) return;
    final db = await database;
    await db.delete('vouchers', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<RestockReceipt>> getRestockReceipts() async {
    if (!isSupported) return [];
    final db = await database;
    final rows = await db.query('restock_receipts',
        orderBy: 'created_at DESC', limit: 1000);
    return rows.map((r) => RestockReceipt.fromJson(r)).toList();
  }

  Future<void> saveRestockReceipt(
    RestockReceipt r, {
    required bool isSynced,
    String syncAction = 'create',
  }) async {
    if (!isSupported) return;
    final db = await database;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'restock_receipts',
      {
        ...r.toJson(),
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<DefectReturnRecord>> getDefectReturns() async {
    if (!isSupported) return [];
    final db = await database;
    final rows = await db.query('defect_returns',
        orderBy: 'reported_at DESC', limit: 500);
    return rows.map((r) => DefectReturnRecord.fromJson(r)).toList();
  }

  Future<void> saveDefectReturn(
    DefectReturnRecord d, {
    required bool isSynced,
    String syncAction = 'upsert',
  }) async {
    if (!isSupported) return;
    final db = await database;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'defect_returns',
      {
        ...d.toJson(),
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<StockOpnameAuditRecord>> getStockOpnameAudits() async {
    if (!isSupported) return [];
    final db = await database;
    final rows = await db.query(
      'stock_opname_audits',
      orderBy: 'conducted_at DESC',
      limit: 500,
    );
    return rows.map((r) {
      List<dynamic> parsedItems = const [];
      try {
        parsedItems = jsonDecode(r['items_json']?.toString() ?? '[]') as List;
      } catch (_) {}
      return StockOpnameAuditRecord.fromJson({
        ...r,
        'items': parsedItems,
      });
    }).toList();
  }

  Future<void> saveStockOpnameAudit(
    StockOpnameAuditRecord a, {
    required bool isSynced,
    String syncAction = 'upsert',
  }) async {
    if (!isSupported) return;
    final db = await database;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final map = a.toJson();
    final items = map.remove('items');
    await db.insert(
      'stock_opname_audits',
      {
        ...map,
        'items_json': jsonEncode(items ?? []),
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<FloorTransferRecord>> getFloorTransfers() async {
    if (!isSupported) return [];
    final db = await database;
    final rows = await db.query(
      'floor_transfers',
      orderBy: 'created_at DESC',
      limit: 1000,
    );
    return rows.map((r) => FloorTransferRecord.fromJson(r)).toList();
  }

  Future<void> saveFloorTransfer(
    FloorTransferRecord t, {
    required bool isSynced,
    String syncAction = 'create',
  }) async {
    if (!isSupported) return;
    final db = await database;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'floor_transfers',
      {
        ...t.toJson(),
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<RestockOrderRecord>> getRestockOrders() async {
    if (!isSupported) return [];
    final db = await database;
    final rows = await db.query(
      'restock_orders',
      orderBy: 'ordered_at DESC',
      limit: 500,
    );
    return rows.map((r) => RestockOrderRecord.fromJson(r)).toList();
  }

  Future<void> saveRestockOrder(
    RestockOrderRecord o, {
    required bool isSynced,
    String syncAction = 'upsert',
  }) async {
    if (!isSupported) return;
    final db = await database;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.insert(
      'restock_orders',
      {
        ...o.toJson(),
        'is_synced': isSynced ? 1 : 0,
        'updated_at': nowIso,
        'sync_action': syncAction,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Menghitung ukuran file SQLite lokal + rincian jumlah baris & estimasi ukuran per tabel
  Future<DatabaseUsageStats> getLocalDatabaseUsageStats() async {
    const tableLabels = <String, String>{
      'products': 'Produk Master',
      'product_variants': 'Varian & Stok Lantai',
      'transactions': 'Transaksi Penjualan',
      'transaction_items': 'Detail Item Transaksi',
      'stock_mutations': 'Kartu Stok & Mutasi',
      'restock_receipts': 'Penerimaan / Restock Supplier',
      'defect_returns': 'Retur Produk Cacat',
      'stock_opname_audits': 'Audit Stock Opname',
      'floor_transfers': 'Historical Transfer Lantai',
      'restock_orders': 'Monitoring Pemesanan Restock',
      'members': 'Member VIP',
      'vouchers': 'Promo & Voucher',
      'cash_expenses': 'Buku Kas & Petty Cash',
      'daily_closings': 'Laporan Tutup Kasir',
      'staff_users': 'User & Staff Toko',
      'store_settings': 'Pengaturan Toko',
    };

    if (!isSupported) {
      return DatabaseUsageStats(totalBytes: 0, tables: const []);
    }

    final db = await database;
    final metrics = <TableStorageMetric>[];
    int estimatedTotalBytes = 0;

    for (final entry in tableLabels.entries) {
      final res = await db.rawQuery('SELECT COUNT(*) AS cnt FROM ${entry.key}');
      final cnt = (res.first['cnt'] as num?)?.toInt() ?? 0;
      // Estimasi overhead PostgreSQL (table + index + row tuple ~ 640B/row + 16KB base)
      final estBytes = cnt == 0 ? 8192 : (16384 + cnt * 720);
      estimatedTotalBytes += estBytes;
      metrics.add(TableStorageMetric(
        tableName: entry.key,
        label: entry.value,
        rowCount: cnt,
        bytes: estBytes,
      ));
    }

    int localFileBytes = 0;
    if (_resolvedDbPath != null) {
      try {
        final f = File(_resolvedDbPath!);
        if (await f.exists()) {
          localFileBytes = await f.length();
        }
      } catch (_) {}
    }

    metrics.sort((a, b) => b.bytes.compareTo(a.bytes));
    return DatabaseUsageStats(
      totalBytes: estimatedTotalBytes,
      limitBytes: 500 * 1024 * 1024,
      localSqliteBytes: localFileBytes,
      isLiveRemoteRpc: false,
      tables: metrics,
    );
  }

  /// Seed data lokal sekali jika database lokal masih benar-benar kosong
  Future<void> seedIfEmpty({
    required List<Product> products,
    required List<Member> members,
    required List<Voucher> vouchers,
    required List<TransactionRecord> transactions,
    required List<StockMutation> mutations,
    required List<CashExpense> expenses,
    required StoreSettings settings,
    List<StaffUser> staffUsers = const [],
  }) async {
    if (!isSupported) return;
    if (await hasLocalProducts()) return;
    for (final prod in products) {
      await saveProduct(prod, isSynced: true);
    }
    for (final m in members) {
      await saveMember(m, isSynced: true);
    }
    for (final v in vouchers) {
      await saveVoucher(v, isSynced: true);
    }
    for (final t in transactions) {
      await saveTransaction(t, isSynced: true);
    }
    for (final mut in mutations) {
      await saveStockMutation(mut, isSynced: true);
    }
    for (final e in expenses) {
      await saveExpense(e, isSynced: true);
    }
    for (final u in staffUsers) {
      await saveStaffUser(u, isSynced: true);
    }
    await saveSettings(settings, isSynced: true);
    await setMeta('has_seeded_local', '1');
  }
}
