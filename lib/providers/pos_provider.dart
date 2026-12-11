import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../models/models.dart';
import '../services/connectivity_service.dart';
import '../services/local_database_service.dart';
import '../services/supabase_service.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';

enum AppMenu {
  pos,
  transactions,
  catalog, // Stock Barang (SKU Baru & Katalog)
  stock, // Penambahan Stock (SKU Existing, Transfer Lantai & Monitoring Restock)
  stockOpname, // Stock Opname Fisik & Audit Opname
  members,
  vouchers,
  finance,
  cashbook,
  settings,
}

class PosProvider extends ChangeNotifier {
  final SupabaseService _remote;
  final LocalDatabaseService localDb;
  final ConnectivityService connectivity;
  late final SyncService syncService;
  final Uuid _uuid = const Uuid();

  bool isLoading = true;
  bool _disposed = false;

  AppMenu activeMenu = AppMenu.pos;
  String activeFloor = 'Lantai 1'; // Lantai 1, Lantai 2, Semua
  String selectedCategory =
      'Semua'; // Semua, Fashion, Bags, Shoes, New Arrival, Best Seller
  String searchQuery = '';
  String activeCashier = 'Alya Putri';
  String activeShift = 'Full Day (10.00 - 21.00)';
  String activeSupervisor = 'Dewi Lestari';
  double openingCashFloat = 1000000;

  // Opname Kas Fisik (Pecahan Uang Rupiah -> Jumlah Lembar)
  final Map<int, int> cashOpnameCounts = {
    100000: 0,
    50000: 0,
    20000: 0,
    10000: 0,
    5000: 0,
    2000: 0,
    1000: 0,
  };
  String closingNotes =
      'Semua transaksi QRIS, Kartu EDC, dan Transfer Bank telah dicocokkan dengan struk settlement EDC serta mutasi rekening toko.';

  final List<String> shiftOptions = [
    'Full Day (10.00 - 21.00)',
    'Shift Pagi (10.00 - 15.30)',
    'Shift Sore (15.30 - 21.00)',
  ];

  List<Product> products = [];
  List<Member> members = [];
  List<Voucher> vouchers = [];
  List<TransactionRecord> transactions = [];
  List<StockMutation> mutations = [];
  List<CashExpense> expenses = [];
  List<DailyClosingReport> dailyClosings = [];
  List<StaffUser> staffUsers = [];
  List<RestockReceipt> restockReceipts = [];
  List<DefectReturnRecord> defectReturns = [];
  List<StockOpnameAuditRecord> stockOpnameAudits = [];
  List<FloorTransferRecord> floorTransfers = [];
  List<RestockOrderRecord> restockOrders = [];
  PrinterConfig printerConfig = PrinterConfig();
  StaffUser? currentUser;

  // Device Cache Login User Terakhir (diisi otomatis pada LoginScreen)
  String? cachedLastLoginUsername;
  String? cachedLastLoginName;
  String? cachedLastLoginRole;
  String? cachedLastLoginShift;

  Map<String, RolePermissionConfig> rolePermissions = {
    StaffRoles.admin: RolePermissionConfig.defaultsFor(StaffRoles.admin),
    StaffRoles.manager: RolePermissionConfig.defaultsFor(StaffRoles.manager),
    StaffRoles.kasir: RolePermissionConfig.defaultsFor(StaffRoles.kasir),
  };
  StoreSettings settings = StoreSettings();
  StorageStats storageStats = StorageStats(fileCount: 0, totalBytes: 0);
  DatabaseUsageStats dbUsageStats =
      DatabaseUsageStats(totalBytes: 0, tables: const []);
  bool isRefreshingCapacity = false;

  // =========================================================================
  // AUTH & ROLE-BASED ACCESS CONTROL (RBAC: ADMIN, MANAGER, KASIR)
  // =========================================================================
  bool get isLoggedIn => currentUser != null;
  String get currentRole => currentUser?.normalizedRole ?? StaffRoles.kasir;
  bool get isCurrentUserAdmin => currentUser?.isAdmin ?? false;
  bool get isCurrentUserManager => currentUser?.isManager ?? false;
  bool get isCurrentUserKasir => currentUser?.isKasir ?? true;

  RolePermissionConfig permissionsForRole(String role) {
    final norm = StaffRoles.normalize(role);
    return rolePermissions[norm] ?? RolePermissionConfig.defaultsFor(norm);
  }

  RolePermissionConfig get activePermissions => permissionsForRole(currentRole);

  bool get canCheckAndUpdateStock => activePermissions.canCheckStock;
  bool get canManageProducts => activePermissions.canManageProducts;
  bool get canViewProfitLoss => activePermissions.canViewProfitLoss;
  bool get canAuthorizeReturVoid => activePermissions.canAuthorizeReturVoid;
  bool get canManageUsers => activePermissions.canManageUsers;
  bool get canViewDbMonitoring => activePermissions.canViewDbMonitoring;
  bool get canManageStoreSettings => activePermissions.canManageStoreSettings;

  /// Khusus Supervisor/Manager & Owner/Admin (Sesi 2 Item 2 & Item 3)
  bool get canMonitorRestockOrders =>
      isCurrentUserAdmin ||
      isCurrentUserManager ||
      activePermissions.canManageProducts;

  bool get canExportInventoryExcel =>
      isCurrentUserAdmin ||
      isCurrentUserManager ||
      activePermissions.canManageProducts;

  bool canAccessMenu(AppMenu menu) {
    final p = activePermissions;
    return switch (menu) {
      AppMenu.pos => p.canPos,
      AppMenu.transactions => p.canPos,
      AppMenu.catalog => p.canViewCatalog || p.canManageProducts,
      AppMenu.stock => p.canCheckStock,
      AppMenu.stockOpname => p.canCheckStock,
      AppMenu.members => p.canManageMembers,
      AppMenu.vouchers => p.canManageVouchers,
      AppMenu.finance => p.canDailyClosing || p.canViewProfitLoss,
      AppMenu.cashbook => p.canManageCashbook,
      AppMenu.settings =>
        p.canManageUsers || p.canViewDbMonitoring || p.canManageStoreSettings,
    };
  }

  List<AppMenu> get allowedMenus =>
      AppMenu.values.where(canAccessMenu).toList();

  bool canAssignRole(String targetRole) {
    if (isCurrentUserAdmin) return true;
    if (isCurrentUserManager && activePermissions.canManageUsers) {
      return StaffRoles.normalize(targetRole) == StaffRoles.kasir;
    }
    return false;
  }

  bool canEditStaffUser(StaffUser target) {
    if (isCurrentUserAdmin) return true;
    if (isCurrentUserManager && activePermissions.canManageUsers) {
      return target.isKasir;
    }
    return false;
  }

  List<String> get staffList {
    final activeNames =
        staffUsers.where((u) => u.isActive).map((u) => u.name).toList();
    if (activeNames.isEmpty) return ['Alya Putri', 'Rina Kusuma'];
    if (!activeNames.contains(activeCashier)) {
      activeNames.insert(0, activeCashier);
    }
    return activeNames;
  }

  // Cart State
  List<CartItem> cart = [];
  List<HeldOrder> heldOrders = [];
  Member? selectedMember;
  Voucher? appliedVoucher;

  // Offline-First Sync Getters
  bool get isOnline => syncService.isOnline;
  bool get isSyncing => syncService.isSyncing;
  SyncStatus get syncStatus => syncService.status;
  int get pendingSyncCount => syncService.pendingCount;
  DateTime? get lastSyncedAt => syncService.lastSyncedAt;
  String? get syncError => syncService.lastError;
  bool get isSupabaseLive => _remote.isLive && syncService.isOnline;

  String get syncStatusLabel {
    if (isSyncing) {
      return pendingSyncCount > 0
          ? 'Menyinkronkan $pendingSyncCount data...'
          : 'Menyinkronkan data...';
    }
    if (!isOnline) {
      return pendingSyncCount > 0
          ? 'Mode Offline • $pendingSyncCount antrean tersimpan'
          : 'Mode Offline • Tersimpan di Perangkat';
    }
    if (!_remote.isLive) {
      return 'Mode Lokal • SQLite Aktif';
    }
    if (pendingSyncCount > 0) {
      return 'Online • $pendingSyncCount menunggu sinkron';
    }
    return 'Online • Supabase Tersinkron';
  }

  String get floorSubtitle => switch (activeFloor) {
        'Lantai 1' => 'Lantai 1 • Display & Kasir',
        'Lantai 2' => 'Lantai 2 • Koleksi & Lounge',
        _ => 'Semua Lantai • Lt. 1 & 2',
      };

  PosProvider({
    bool supabaseInitialized = false,
    bool autoLoad = true,
    bool autoLoginAsAdmin = true,
    LocalDatabaseService? localDatabase,
    ConnectivityService? connectivityService,
    SupabaseService? supabaseService,
  })  : _remote = supabaseService ??
            SupabaseService(supabaseInitialized: supabaseInitialized),
        localDb = localDatabase ?? LocalDatabaseService(),
        connectivity = connectivityService ??
            ConnectivityService(
              mockMode: !autoLoad,
              initialOnline: false,
            ) {
    syncService = SyncService(
      localDb: localDb,
      remote: _remote,
      connectivity: connectivity,
      onStateChanged: _safeNotify,
      onRemoteDataMerged: _reloadFromLocalDb,
    );

    if (autoLoad) {
      loadInitialData();
    } else {
      _loadLocalSeedMemoryOnly(autoLoginAsAdmin: autoLoginAsAdmin);
      isLoading = false;
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    syncService.dispose();
    super.dispose();
  }

  void _loadLocalSeedMemoryOnly({bool autoLoginAsAdmin = false}) {
    products = _remote.seedProducts();
    members = _remote.seedMembers();
    vouchers = _remote.seedVouchers();
    transactions = _remote.seedTransactions();
    mutations = _remote.seedMutations();
    expenses = _remote.seedExpenses();
    dailyClosings = [];
    staffUsers = _remote.seedStaffUsers();
    settings = StoreSettings();
    activeSupervisor = settings.defaultSupervisor;
    openingCashFloat = settings.defaultOpeningFloat;
    storageStats = StorageStats(fileCount: products.length, totalBytes: 3420000);
    dbUsageStats = _estimateMemoryDbUsage();
    if (autoLoginAsAdmin && staffUsers.isNotEmpty) {
      final admin = staffUsers.where((u) => u.isAdmin).firstOrNull ??
          staffUsers.first;
      currentUser = admin;
      activeCashier = admin.name;
    } else {
      currentUser = null;
    }
  }

  DatabaseUsageStats _estimateMemoryDbUsage() {
    final variantCount = products.fold<int>(0, (s, p) => s + p.variants.length);
    final txItemCount = transactions.fold<int>(0, (s, t) => s + t.items.length);
    final tables = [
      TableStorageMetric(
          tableName: 'products',
          label: 'Produk Master',
          rowCount: products.length,
          bytes: 16384 + products.length * 720),
      TableStorageMetric(
          tableName: 'product_variants',
          label: 'Varian & Stok Lantai',
          rowCount: variantCount,
          bytes: 16384 + variantCount * 640),
      TableStorageMetric(
          tableName: 'transactions',
          label: 'Transaksi Penjualan',
          rowCount: transactions.length,
          bytes: 16384 + transactions.length * 800),
      TableStorageMetric(
          tableName: 'transaction_items',
          label: 'Detail Item Transaksi',
          rowCount: txItemCount,
          bytes: 16384 + txItemCount * 640),
      TableStorageMetric(
          tableName: 'stock_mutations',
          label: 'Kartu Stok & Mutasi',
          rowCount: mutations.length,
          bytes: 16384 + mutations.length * 640),
      TableStorageMetric(
          tableName: 'members',
          label: 'Member VIP',
          rowCount: members.length,
          bytes: 16384 + members.length * 640),
      TableStorageMetric(
          tableName: 'vouchers',
          label: 'Promo & Voucher',
          rowCount: vouchers.length,
          bytes: 16384 + vouchers.length * 512),
      TableStorageMetric(
          tableName: 'cash_expenses',
          label: 'Buku Kas & Petty Cash',
          rowCount: expenses.length,
          bytes: 16384 + expenses.length * 512),
      TableStorageMetric(
          tableName: 'daily_closings',
          label: 'Laporan Tutup Kasir',
          rowCount: dailyClosings.length,
          bytes: dailyClosings.isEmpty ? 8192 : 16384 + dailyClosings.length * 1024),
      TableStorageMetric(
          tableName: 'staff_users',
          label: 'User & Staff Toko',
          rowCount: staffUsers.length,
          bytes: 16384 + staffUsers.length * 512),
      const TableStorageMetric(
          tableName: 'store_settings',
          label: 'Pengaturan Toko',
          rowCount: 1,
          bytes: 16384),
    ]..sort((a, b) => b.bytes.compareTo(a.bytes));

    final totalBytes = tables.fold<int>(0, (s, t) => s + t.bytes);
    return DatabaseUsageStats(
      totalBytes: totalBytes,
      limitBytes: 500 * 1024 * 1024,
      isLiveRemoteRpc: false,
      tables: tables,
    );
  }

  /// CACHE-FIRST INITIAL LOAD:
  /// 1. Baca langsung dari SQLite lokal -> tampil instan (meski offline!).
  /// 2. Mulai monitor koneksi & jalankan Smart Sync di background bila online.
  Future<void> loadInitialData() async {
    isLoading = true;
    currentUser = null; // Pastikan setiap sesi baru selalu masuk ke halaman Login terlebih dahulu
    notifyListeners();

    try {
      await syncService.initialize();

      // Seed lokal jika database SQLite masih benar-benar kosong
      if (localDb.isSupported) {
        final hasLocal = await localDb.hasLocalProducts();
        if (!hasLocal && (!connectivity.isOnline || !_remote.isLive)) {
          await localDb.seedIfEmpty(
            products: _remote.seedProducts(),
            members: _remote.seedMembers(),
            vouchers: _remote.seedVouchers(),
            transactions: _remote.seedTransactions(),
            mutations: _remote.seedMutations(),
            expenses: _remote.seedExpenses(),
            staffUsers: _remote.seedStaffUsers(),
            settings: StoreSettings(),
          );
        }
        await _reloadFromLocalDb();
      } else {
        _loadLocalSeedMemoryOnly(autoLoginAsAdmin: false);
        await _restoreCachedDeviceMeta();
      }
    } catch (e) {
      debugPrint('Local DB init fallback: $e');
      if (products.isEmpty) {
        _loadLocalSeedMemoryOnly(autoLoginAsAdmin: false);
      }
      await _restoreCachedDeviceMeta();
    } finally {
      isLoading = false;
      notifyListeners();
    }

    // Background Smart Sync jika online & Supabase aktif
    if (connectivity.isOnline && _remote.isLive) {
      unawaited(_runBackgroundInitialSync());
    }
  }

  Future<void> _runBackgroundInitialSync() async {
    await syncService.syncNow(forcePull: false);
    if (localDb.isSupported && !(await localDb.hasLocalProducts())) {
      // Jika Supabase kosong sama sekali, seed lokal agar POS tetap siap dipakai
      await localDb.seedIfEmpty(
        products: _remote.seedProducts(),
        members: _remote.seedMembers(),
        vouchers: _remote.seedVouchers(),
        transactions: _remote.seedTransactions(),
        mutations: _remote.seedMutations(),
        expenses: _remote.seedExpenses(),
        staffUsers: _remote.seedStaffUsers(),
        settings: StoreSettings(),
      );
      await _reloadFromLocalDb();
    }
    await refreshCapacityStats();
  }

  Future<void> _reloadFromLocalDb() async {
    if (!localDb.isSupported) return;
    products = await localDb.getProducts();
    members = await localDb.getMembers();
    vouchers = await localDb.getVouchers();
    transactions = await localDb.getTransactions();
    mutations = await localDb.getStockMutations();
    expenses = await localDb.getExpenses();
    dailyClosings = await localDb.getDailyClosings();
    restockReceipts = await localDb.getRestockReceipts();
    defectReturns = await localDb.getDefectReturns();
    stockOpnameAudits = await localDb.getStockOpnameAudits();
    floorTransfers = await localDb.getFloorTransfers();
    restockOrders = await localDb.getRestockOrders();
    staffUsers = await localDb.getStaffUsers();
    if (staffUsers.isEmpty) {
      final seededUsers = _remote.seedStaffUsers();
      for (final u in seededUsers) {
        await localDb.saveStaffUser(u, isSynced: true);
      }
      staffUsers = seededUsers;
    }
    final savedSettings = await localDb.getSettings();
    if (savedSettings != null) {
      settings = savedSettings;
      activeSupervisor = settings.defaultSupervisor;
      openingCashFloat = settings.defaultOpeningFloat;
    }

    // Load metadata perangkat (role permissions, cache login, auto-restore sesi & printer config)
    await _restoreCachedDeviceMeta();

    dbUsageStats = await localDb.getLocalDatabaseUsageStats();
    storageStats = StorageStats(fileCount: products.length, totalBytes: 3420000);
    _safeNotify();
  }

  /// Memulihkan metadata perangkat (termasuk auto-login dari cache sesi aktif)
  /// Bekerja baik di Android/iOS/Desktop (SQLite + SharedPreferences) maupun Web (localStorage).
  Future<void> _restoreCachedDeviceMeta() async {
    // 1. Load saved role permission matrix
    final savedRolePermsRaw = await localDb.getMeta('role_permissions_json');
    if (savedRolePermsRaw != null && savedRolePermsRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedRolePermsRaw) as Map<String, dynamic>;
        for (final r in StaffRoles.all) {
          if (decoded[r] is Map) {
            rolePermissions[r] = RolePermissionConfig.fromJson(
              Map<String, dynamic>.from(decoded[r] as Map),
            );
          }
        }
      } catch (_) {}
    }

    // 2. Load cached last login user info (untuk pre-fill saat user Logout)
    final savedLoginCache = await localDb.getMeta('last_login_cache_json');
    if (savedLoginCache != null && savedLoginCache.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedLoginCache) as Map<String, dynamic>;
        cachedLastLoginUsername = decoded['username']?.toString();
        cachedLastLoginName = decoded['name']?.toString();
        cachedLastLoginRole = decoded['role']?.toString();
        cachedLastLoginShift = decoded['shift']?.toString();
      } catch (_) {}
    }

    // 3. Load saved printer config (BT / Wi-Fi / Paper size)
    final savedPrinterRaw = await localDb.getMeta('printer_config_json');
    if (savedPrinterRaw != null && savedPrinterRaw.isNotEmpty) {
      try {
        printerConfig = PrinterConfig.fromJson(
          Map<String, dynamic>.from(jsonDecode(savedPrinterRaw) as Map),
        );
      } catch (_) {}
    }

    // 4. Refresh currentUser bila sudah login, atau AUTO-LOGIN dari cache sesi aktif perangkat
    if (currentUser != null) {
      final refreshed = staffUsers
          .where((u) => u.id == currentUser!.id && u.isActive)
          .firstOrNull;
      currentUser = refreshed;
      if (refreshed != null) {
        activeCashier = refreshed.name;
        _ensureAllowedMenu();
      }
      return;
    }

    final savedSessionRaw = await localDb.getMeta('active_session_json');
    if (savedSessionRaw != null && savedSessionRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(savedSessionRaw) as Map<String, dynamic>;
        final savedId = decoded['user_id']?.toString() ?? '';
        final savedUsername =
            (decoded['username']?.toString() ?? '').trim().toLowerCase();
        final matched = staffUsers.where((u) {
          if (!u.isActive) return false;
          if (savedId.isNotEmpty && u.id == savedId) return true;
          if (savedUsername.isNotEmpty &&
              u.username.trim().toLowerCase() == savedUsername) {
            return true;
          }
          return false;
        }).firstOrNull;

        if (matched != null) {
          currentUser = matched;
          activeCashier = matched.name;
          if (matched.isManager) {
            activeSupervisor = matched.name;
          }
          final savedShift = decoded['shift']?.toString();
          if (savedShift != null && savedShift.isNotEmpty) {
            activeShift = savedShift;
          }
          final savedFloor = decoded['floor']?.toString() ?? matched.floorAssignment;
          if (savedFloor == 'Lantai 1' || savedFloor == 'Lantai 2') {
            activeFloor = savedFloor;
          } else {
            activeFloor = 'Semua';
          }
          _ensureAllowedMenu();
        }
      } catch (_) {}
    }
  }

  void _ensureAllowedMenu() {
    if (!canAccessMenu(activeMenu)) {
      final allowed = allowedMenus;
      if (allowed.isNotEmpty) {
        activeMenu = allowed.first;
      }
    }
  }

  /// Menyegarkan metrik kapasitas Database PostgreSQL Supabase & Bucket Storage
  Future<void> refreshCapacityStats() async {
    if (isRefreshingCapacity) return;
    isRefreshingCapacity = true;
    _safeNotify();
    try {
      final localStats = localDb.isSupported
          ? await localDb.getLocalDatabaseUsageStats()
          : _estimateMemoryDbUsage();
      if (connectivity.isOnline && _remote.isLive) {
        dbUsageStats =
            await _remote.fetchDatabaseUsageStats(localFallback: localStats);
        storageStats = await _remote.fetchStorageStats();
      } else {
        dbUsageStats = localStats;
      }
    } catch (e) {
      debugPrint('Error refreshing capacity stats: $e');
    } finally {
      isRefreshingCapacity = false;
      _safeNotify();
    }
  }

  /// Manual Sync dari UI (Sidebar / Halaman Pengaturan)
  Future<SyncResult> manualSync({bool forcePull = false}) async {
    final res = await syncService.syncNow(forcePull: forcePull);
    await refreshCapacityStats();
    return res;
  }

  Future<void> refreshData() => manualSync(forcePull: true);

  void setMenu(AppMenu menu) {
    if (!canAccessMenu(menu)) return;
    activeMenu = menu;
    notifyListeners();
  }

  // =========================================================================
  // LOGIN, LOGOUT & MANAJEMEN ROLE (OFFLINE-FIRST)
  // =========================================================================
  Future<String?> loginWithCredentials({
    required String usernameOrName,
    required String password,
    String? shift,
    String? floor,
    bool saveToDeviceCache = true,
  }) async {
    final cleanInput = usernameOrName.trim().toLowerCase();
    final cleanPassword = password.trim();
    if (cleanInput.isEmpty) return 'Masukkan username / email terlebih dahulu.';
    if (cleanPassword.length < 4) {
      return 'Masukkan password minimal 4 karakter.';
    }

    final matched = staffUsers.where((u) {
      final uLower = u.username.toLowerCase();
      final nLower = u.name.toLowerCase();
      final shortUser = uLower.split('@').first;
      return uLower == cleanInput ||
          shortUser == cleanInput ||
          nLower == cleanInput;
    }).firstOrNull;

    if (matched == null) {
      return 'Username atau password tidak sesuai.';
    }
    return _completeLogin(
      matched,
      cleanPassword,
      shift: shift,
      floor: floor,
      saveToDeviceCache: saveToDeviceCache,
    );
  }

  Future<String?> _completeLogin(
    StaffUser user,
    String cleanPassword, {
    String? shift,
    String? floor,
    bool saveToDeviceCache = true,
  }) async {
    if (!user.isActive) {
      return 'Akun ${user.name} sedang dinonaktifkan. Hubungi Admin/Manager.';
    }
    if (user.password.trim() != cleanPassword) {
      return 'Username atau password tidak sesuai.';
    }

    currentUser = user;
    activeCashier = user.name;
    if (user.isManager) {
      activeSupervisor = user.name;
    }
    if (shift != null && shift.isNotEmpty) {
      activeShift = shift;
    }
    final assignedFloor = floor ?? user.floorAssignment;
    if (assignedFloor == 'Lantai 1' || assignedFloor == 'Lantai 2') {
      activeFloor = assignedFloor;
    } else {
      activeFloor = 'Semua';
    }
    activeMenu = AppMenu.pos;
    _ensureAllowedMenu();

    // Simpan cache login & sesi aktif di perangkat agar tidak perlu login ulang
    if (saveToDeviceCache) {
      cachedLastLoginUsername = user.username;
      cachedLastLoginName = user.name;
      cachedLastLoginRole = user.normalizedRole;
      cachedLastLoginShift = activeShift;
      await localDb.setMeta(
        'last_login_cache_json',
        jsonEncode({
          'username': user.username,
          'name': user.name,
          'role': user.normalizedRole,
          'shift': activeShift,
        }),
      );
      await localDb.setMeta(
        'active_session_json',
        jsonEncode({
          'user_id': user.id,
          'username': user.username,
          'name': user.name,
          'role': user.normalizedRole,
          'shift': activeShift,
          'floor': activeFloor,
          'saved_at': DateTime.now().toUtc().toIso8601String(),
        }),
      );
    } else {
      await localDb.deleteMeta('active_session_json');
    }

    _safeNotify();
    return null;
  }

  Future<void> clearLoginCache() async {
    cachedLastLoginUsername = null;
    cachedLastLoginName = null;
    cachedLastLoginRole = null;
    cachedLastLoginShift = null;
    await localDb.deleteMeta('last_login_cache_json');
    await localDb.deleteMeta('active_session_json');
    _safeNotify();
  }

  Future<void> updatePrinterConfig(PrinterConfig cfg) async {
    printerConfig = cfg;
    await localDb.setMeta('printer_config_json', jsonEncode(cfg.toJson()));
    _safeNotify();
  }

  Future<void> logout() async {
    currentUser = null;
    await localDb.deleteMeta('active_session_user_id');
    await localDb.deleteMeta('active_session_json');
    _safeNotify();
  }

  Future<void> updateRolePermission(
    String role,
    void Function(RolePermissionConfig cfg) mutate,
  ) async {
    if (!isCurrentUserAdmin) return;
    final norm = StaffRoles.normalize(role);
    final cfg = rolePermissions[norm] ?? RolePermissionConfig.defaultsFor(norm);
    mutate(cfg);
    // Safeguard: Admin selalu mempertahankan akses manajemen user, toko & POS
    if (norm == StaffRoles.admin) {
      cfg.canPos = true;
      cfg.canManageUsers = true;
      cfg.canManageStoreSettings = true;
    }
    rolePermissions[norm] = cfg;
    _ensureAllowedMenu();
    await _persistRolePermissions();
    _safeNotify();
  }

  Future<void> resetRolePermissionsToDefault() async {
    if (!isCurrentUserAdmin) return;
    rolePermissions = {
      StaffRoles.admin: RolePermissionConfig.defaultsFor(StaffRoles.admin),
      StaffRoles.manager: RolePermissionConfig.defaultsFor(StaffRoles.manager),
      StaffRoles.kasir: RolePermissionConfig.defaultsFor(StaffRoles.kasir),
    };
    _ensureAllowedMenu();
    await _persistRolePermissions();
    _safeNotify();
  }

  Future<void> _persistRolePermissions() async {
    final map = <String, dynamic>{
      for (final e in rolePermissions.entries) e.key: e.value.toJson(),
    };
    await localDb.setMeta('role_permissions_json', jsonEncode(map));
  }

  void setFloor(String floor) {
    activeFloor = floor;
    notifyListeners();
  }

  void setCategory(String category) {
    selectedCategory = category;
    notifyListeners();
  }

  void setSearch(String query) {
    searchQuery = query;
    notifyListeners();
  }

  void setActiveCashier(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    activeCashier = trimmed;
    notifyListeners();
  }

  // =========================================================================
  // MANAJEMEN USER / STAFF BUTIK (OFFLINE-FIRST CRUD)
  // =========================================================================
  /// Mengembalikan nama Supervisor / Manager / Admin pemilik PIN otorisasi retur/audit
  String? resolveSupervisorNameForPin(String pin) {
    final clean = pin.trim();
    if (clean.isEmpty) return null;
    final matched = staffUsers
        .where((u) =>
            u.isActive &&
            u.canAuthorizeSupervisor &&
            (u.pinCode == clean || u.password == clean))
        .firstOrNull;
    if (matched != null) return matched.name;
    if (clean == settings.supervisorPin) {
      return activeSupervisor.isNotEmpty
          ? activeSupervisor
          : settings.defaultSupervisor;
    }
    return null;
  }

  bool isAuthorizedSupervisorPin(String pin) =>
      resolveSupervisorNameForPin(pin) != null;

  Future<String?> addStaffUser({
    required String name,
    required String username,
    required String role,
    required String floorAssignment,
    String? password,
    String pinCode = '1234',
    required String phone,
  }) async {
    final normRole = StaffRoles.normalize(role);
    if (!canAssignRole(normRole)) {
      return 'Role $currentRole tidak memiliki izin menambah akun dengan role $normRole.';
    }
    final cleanName = name.trim();
    final cleanUser = username.trim().toLowerCase();
    final cleanPassword = (password ?? pinCode).trim();
    final cleanPin = pinCode.trim().isNotEmpty ? pinCode.trim() : cleanPassword;
    if (cleanName.isEmpty) return 'Nama lengkap user wajib diisi.';
    if (cleanUser.isEmpty) return 'Username / email wajib diisi.';
    if (cleanPassword.length < 4) return 'Password minimal 4 karakter.';
    if (staffUsers.any((u) => u.username.toLowerCase() == cleanUser)) {
      return 'Username "$cleanUser" sudah digunakan.';
    }

    final user = StaffUser(
      id: _uuid.v4(),
      name: cleanName,
      username: cleanUser,
      role: normRole,
      floorAssignment: floorAssignment,
      password: cleanPassword,
      pinCode: cleanPin,
      phone: phone.trim(),
      isActive: true,
      createdAt: DateTime.now(),
    );

    staffUsers.add(user);
    await localDb.saveStaffUser(user, isSynced: false, syncAction: 'create');
    await localDb.enqueueSync(
      entityTable: 'staff_users',
      entityId: user.id,
      action: 'create',
      payload: {
        ...user.toJson(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
    _safeNotify();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  Future<String?> updateStaffUser(StaffUser updated) async {
    final idx = staffUsers.indexWhere((u) => u.id == updated.id);
    if (idx < 0) return 'User tidak ditemukan.';
    if (!canEditStaffUser(staffUsers[idx]) || !canAssignRole(updated.role)) {
      return 'Role $currentRole tidak memiliki izin mengubah akun ini.';
    }
    if (updated.name.trim().isEmpty) return 'Nama user wajib diisi.';
    if (updated.password.trim().length < 4) {
      return 'Password minimal 4 karakter.';
    }
    final dup = staffUsers.any(
      (u) =>
          u.id != updated.id &&
          u.username.toLowerCase() == updated.username.trim().toLowerCase(),
    );
    if (dup) return 'Username "${updated.username}" sudah dipakai user lain.';

    final oldName = staffUsers[idx].name;
    staffUsers[idx] = updated;
    if (activeCashier == oldName) {
      activeCashier = updated.name;
    }
    if (currentUser?.id == updated.id) {
      currentUser = updated;
    }

    await localDb.saveStaffUser(updated, isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'staff_users',
      entityId: updated.id,
      action: 'update',
      payload: {
        ...updated.toJson(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
    _safeNotify();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  Future<String?> toggleStaffUserActive(String id) async {
    final idx = staffUsers.indexWhere((u) => u.id == id);
    if (idx < 0) return 'User tidak ditemukan.';
    final target = staffUsers[idx];
    if (!canEditStaffUser(target)) {
      return 'Role $currentRole tidak memiliki izin menonaktifkan akun ${target.role}.';
    }
    if (target.isActive) {
      final activeCount = staffUsers.where((u) => u.isActive).length;
      if (activeCount <= 1) {
        return 'Minimal harus ada 1 user aktif di sistem.';
      }
      if (target.id == currentUser?.id) {
        return 'Tidak dapat menonaktifkan akun yang sedang login.';
      }
      if (target.name == activeCashier) {
        return 'Ganti kasir shift aktif terlebih dahulu sebelum menonaktifkan ${target.name}.';
      }
    }

    target.isActive = !target.isActive;
    await localDb.saveStaffUser(target, isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'staff_users',
      entityId: target.id,
      action: 'update',
      payload: {
        ...target.toJson(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
    _safeNotify();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  Future<String?> deleteStaffUser(String id) async {
    final idx = staffUsers.indexWhere((u) => u.id == id);
    if (idx < 0) return 'User tidak ditemukan.';
    final target = staffUsers[idx];
    if (!canEditStaffUser(target)) {
      return 'Role $currentRole tidak memiliki izin menghapus akun ${target.role}.';
    }
    if (staffUsers.length <= 1) {
      return 'Tidak dapat menghapus user terakhir di sistem.';
    }
    if (target.id == currentUser?.id) {
      return 'Tidak dapat menghapus akun yang sedang login.';
    }
    if (target.name == activeCashier) {
      return 'Tidak dapat menghapus kasir yang sedang bertugas aktif.';
    }

    staffUsers.removeAt(idx);
    await localDb.deleteStaffUser(target.id);
    await localDb.enqueueSync(
      entityTable: 'staff_users',
      entityId: target.id,
      action: 'delete',
      payload: {'id': target.id},
    );
    _safeNotify();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  void setShiftConfig({
    String? shift,
    String? supervisor,
    double? openingFloat,
    String? cashier,
  }) {
    if (shift != null && shift.trim().isNotEmpty) {
      activeShift = shift.trim();
    }
    if (supervisor != null && supervisor.trim().isNotEmpty) {
      activeSupervisor = supervisor.trim();
    }
    if (openingFloat != null && openingFloat >= 0) {
      openingCashFloat = openingFloat;
    }
    if (cashier != null && cashier.trim().isNotEmpty) {
      setActiveCashier(cashier);
      return;
    }
    notifyListeners();
  }

  // =========================================================================
  // OPNAME KAS FISIK & TUTUP KASIR HARIAN (DAILY CLOSING REPORT)
  // =========================================================================
  double get actualCashTotal {
    double total = 0;
    cashOpnameCounts.forEach((denom, qty) {
      total += denom * qty;
    });
    return total;
  }

  void setCashDenominationCount(int denom, int count) {
    cashOpnameCounts[denom] = count < 0 ? 0 : count;
    notifyListeners();
  }

  void resetCashOpname() {
    for (final d in DailyClosingReport.standardDenominations) {
      cashOpnameCounts[d] = 0;
    }
    notifyListeners();
  }

  void autoFillOpnameFromExpected(double expectedCash) {
    int remaining = expectedCash.round().clamp(0, 999999999);
    for (final d in DailyClosingReport.standardDenominations) {
      final qty = remaining ~/ d;
      cashOpnameCounts[d] = qty;
      remaining -= qty * d;
    }
    notifyListeners();
  }

  void setClosingNotes(String notes) {
    closingNotes = notes;
    notifyListeners();
  }

  String generateClosingDocumentNo(DateTime date) {
    final y = date.year.toString();
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final sameDayCount = dailyClosings
        .where((c) =>
            c.reportDate.year == date.year &&
            c.reportDate.month == date.month &&
            c.reportDate.day == date.day)
        .length;
    final seq = (sameDayCount + 1).toString().padLeft(2, '0');
    return 'LKH-LYCO-$y$m$d-$seq';
  }

  String suggestExpenseReceiptNo(DateTime date) {
    final yy = (date.year % 100).toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    final sameDayCount = expenses
        .where((e) =>
            e.createdAt.year == date.year &&
            e.createdAt.month == date.month &&
            e.createdAt.day == date.day)
        .length;
    final seq = (sameDayCount + 1).toString().padLeft(2, '0');
    return 'PC-$yy$m$d-$seq';
  }

  Future<DailyClosingReport> saveDailyClosingReport({
    required DateTime reportDate,
    required String floorFilter,
    required double grossSales,
    required double totalDiscount,
    required double netSales,
    required double cashSales,
    required double cashExpenses,
    required String notes,
  }) async {
    final expectedCash = openingCashFloat + cashSales - cashExpenses;
    final actualCash = actualCashTotal;
    final diff = actualCash - expectedCash;
    final status = DailyClosingReport.computeStatus(diff);
    final deposit =
        (actualCash - openingCashFloat).clamp(0, double.infinity).toDouble();

    final report = DailyClosingReport(
      id: _uuid.v4(),
      documentNo: generateClosingDocumentNo(reportDate),
      reportDate: DateTime(reportDate.year, reportDate.month, reportDate.day),
      floor: floorFilter,
      shiftName: activeShift,
      cashierName: activeCashier,
      supervisorName: activeSupervisor,
      openingFloat: openingCashFloat,
      grossSales: grossSales,
      totalDiscount: totalDiscount,
      netSales: netSales,
      cashSales: cashSales,
      cashExpenses: cashExpenses,
      expectedCash: expectedCash,
      denominations: Map<int, int>.from(cashOpnameCounts),
      actualCash: actualCash,
      cashDifference: diff,
      reconciliationStatus: status,
      depositToOwner: deposit,
      cashierNotes: notes.trim(),
      createdAt: DateTime.now(),
    );

    closingNotes = notes.trim();
    dailyClosings.insert(0, report);
    notifyListeners();

    // 1. Write-Local-First + Outbox Queue
    await localDb.saveDailyClosing(report, isSynced: false, syncAction: 'upsert');
    await localDb.enqueueSync(
      entityTable: 'daily_closings',
      entityId: report.id,
      action: 'upsert',
      payload: report.toJson(),
    );

    // 2. Auto-push jika online
    unawaited(syncService.notifyLocalMutation());
    return report;
  }

  String buildDailyClosingCsv({
    required DateTime reportDate,
    required String floorFilter,
    required List<TransactionRecord> dayTx,
    required List<CashExpense> dayCashExpenses,
  }) {
    final dfDate = DateFormat('dd MMM yyyy');
    final dfTime = DateFormat('HH:mm');
    final docNo = generateClosingDocumentNo(reportDate);

    final grossSales = dayTx.fold<double>(0, (s, t) => s + t.subtotal);
    final totalDiscount = dayTx.fold<double>(0, (s, t) => s + t.totalDiscount);
    final netSales = dayTx.fold<double>(0, (s, t) => s + t.netBeforeTax);
    final cashSales = dayTx
        .where((t) => t.paymentMethod == 'Tunai')
        .fold<double>(0, (s, t) => s + t.totalAmount);
    final pettyCashTotal =
        dayCashExpenses.fold<double>(0, (s, e) => s + e.amount);
    final expectedCash = openingCashFloat + cashSales - pettyCashTotal;
    final actualCash = actualCashTotal;
    final diff = actualCash - expectedCash;
    final deposit =
        (actualCash - openingCashFloat).clamp(0, double.infinity).toDouble();

    String esc(String s) => '"${s.replaceAll('"', '""')}"';

    final buf = StringBuffer();
    buf.writeln(
        '${esc(settings.storeName.toUpperCase())},LAPORAN KEUANGAN & PENUTUPAN KASIR HARIAN');
    buf.writeln(
        '${esc(settings.address)},${esc('IG: ${settings.instagram} | Telp: ${settings.phone}')}');
    buf.writeln(
        'Tanggal,${esc(dfDate.format(reportDate))},No. Dokumen,${esc(docNo)},Lantai,${esc(floorFilter)}');
    buf.writeln(
        'Shift,${esc(activeShift)},Kasir,${esc(activeCashier)},Supervisor,${esc(activeSupervisor)}');
    buf.writeln('Modal Awal Kas (Float),${openingCashFloat.round()}');
    buf.writeln('');
    buf.writeln('1. RINCIAN TRANSAKSI PENJUALAN HARIAN');
    buf.writeln(
        'No,Waktu,No. Struk,Kode SKU,Nama Produk & Varian,Kategori,Qty,Harga Satuan,Diskon,Subtotal Bersih,Metode Bayar');
    int rowNo = 1;
    for (final tx in dayTx) {
      for (final item in tx.items) {
        buf.writeln([
          rowNo++,
          dfTime.format(tx.createdAt),
          esc(tx.invoiceNo),
          esc(item.sku),
          esc('${item.productName} - ${item.colorName} (${item.sizeLabel})'),
          esc(item.category),
          item.qty,
          item.unitPrice.round(),
          item.discountAmount.round(),
          item.netTotal.round(),
          esc(tx.paymentMethod),
        ].join(','));
      }
    }
    buf.writeln(
        'TOTAL PENJUALAN,,,,,,${dayTx.fold<int>(0, (s, t) => s + t.items.fold(0, (a, i) => a + i.qty))},,${totalDiscount.round()},${netSales.round()},${dayTx.length} Transaksi');
    buf.writeln('');
    buf.writeln('2. RINCIAN PENGELUARAN KASIR (PETTY CASH)');
    buf.writeln(
        'No,Waktu,No. Bukti,Keterangan Pengeluaran,Kategori Biaya,Nominal (Rp),Sumber Dana');
    for (int i = 0; i < dayCashExpenses.length; i++) {
      final e = dayCashExpenses[i];
      buf.writeln([
        i + 1,
        dfTime.format(e.createdAt),
        esc(e.receiptNo.isEmpty ? '-' : e.receiptNo),
        esc(e.title),
        esc(e.category),
        e.amount.round(),
        esc(e.source),
      ].join(','));
    }
    buf.writeln(
        'TOTAL PENGELUARAN KASIR,,,,,${pettyCashTotal.round()},${dayCashExpenses.length} Item');
    buf.writeln('');
    buf.writeln('3. OPNAME KAS FISIK & REKONSILIASI LACI KASIR');
    buf.writeln('Pecahan Uang,Jml Lembar,Subtotal Fisik (Rp)');
    for (final d in DailyClosingReport.standardDenominations) {
      final qty = cashOpnameCounts[d] ?? 0;
      buf.writeln('$d,$qty,${d * qty}');
    }
    buf.writeln('TOTAL UANG FISIK (ACTUAL),,${actualCash.round()}');
    buf.writeln('Modal Awal Kas (Opening Float),,${openingCashFloat.round()}');
    buf.writeln('Penjualan Tunai Hari Ini,,${cashSales.round()}');
    buf.writeln('Pengeluaran Kas Tunai,,-${pettyCashTotal.round()}');
    buf.writeln(
        'Saldo Kas Seharusnya (Expected Cash),,${expectedCash.round()}');
    buf.writeln('Selisih Kas (Actual - Expected),,${diff.round()}');
    buf.writeln(
        'Status Rekonsiliasi,,${esc(DailyClosingReport.computeStatus(diff))}');
    buf.writeln('Total Uang Disetor ke Owner / Bank,,${deposit.round()}');
    buf.writeln('');
    buf.writeln('Penjualan Kotor,${grossSales.round()}');
    buf.writeln('Catatan Kasir,${esc(closingNotes)}');
    return buf.toString();
  }

  String buildDailyClosingSummaryText({
    required DateTime reportDate,
    required String floorFilter,
    required List<TransactionRecord> dayTx,
    required List<CashExpense> dayCashExpenses,
  }) {
    final dfDate = DateFormat('dd MMM yyyy');
    final grossSales = dayTx.fold<double>(0, (s, t) => s + t.subtotal);
    final totalDiscount = dayTx.fold<double>(0, (s, t) => s + t.totalDiscount);
    final netSales = dayTx.fold<double>(0, (s, t) => s + t.netBeforeTax);
    final cashSales = dayTx.fold<double>(
        0, (s, t) => s + (t.paymentBreakdown['Tunai'] ?? 0));
    final qrisSales = dayTx.fold<double>(
        0, (s, t) => s + (t.paymentBreakdown['QRIS'] ?? 0));
    final edcSales = dayTx.fold<double>(
        0, (s, t) => s + (t.paymentBreakdown['Kartu EDC'] ?? 0));
    final bankSales = dayTx.fold<double>(
        0, (s, t) => s + (t.paymentBreakdown['Transfer Bank'] ?? 0));
    final pettyCash = dayCashExpenses.fold<double>(0, (s, e) => s + e.amount);
    final expectedCash = openingCashFloat + cashSales - pettyCash;
    final actualCash = actualCashTotal;
    final diff = actualCash - expectedCash;
    final deposit =
        (actualCash - openingCashFloat).clamp(0, double.infinity).toDouble();

    return '''
*${settings.storeName.toUpperCase()} — LAPORAN TUTUP KASIR HARIAN*
No. Dok: ${generateClosingDocumentNo(reportDate)}
Tanggal: ${dfDate.format(reportDate)} ($floorFilter)
Shift: $activeShift
Kasir: $activeCashier | Supervisor: $activeSupervisor

*RINGKASAN PENJUALAN*
• Penjualan Kotor: ${LyFormat.rupiah(grossSales)}
• Diskon / Promo: -${LyFormat.rupiah(totalDiscount)}
• Penjualan Bersih: ${LyFormat.rupiah(netSales)} (${dayTx.length} Trx)

*METODE PEMBAYARAN*
• Tunai: ${LyFormat.rupiah(cashSales)}
• QRIS: ${LyFormat.rupiah(qrisSales)}
• Kartu EDC: ${LyFormat.rupiah(edcSales)}
• Transfer Bank: ${LyFormat.rupiah(bankSales)}

*REKONSILIASI KAS LACI*
• Modal Awal (Float): ${LyFormat.rupiah(openingCashFloat)}
• (+) Penjualan Tunai: ${LyFormat.rupiah(cashSales)}
• (-) Petty Cash Tunai: -${LyFormat.rupiah(pettyCash)}
• (=) Kas Seharusnya: ${LyFormat.rupiah(expectedCash)}
• Uang Fisik (Opname): ${LyFormat.rupiah(actualCash)}
• Selisih: ${LyFormat.rupiah(diff)} (${DailyClosingReport.computeStatus(diff)})
• *Setoran ke Owner/Bank: ${LyFormat.rupiah(deposit)}*

Catatan: ${closingNotes.isEmpty ? '-' : closingNotes}
'''.trim();
  }

  Product? findExactProductBySku(String input) {
    final q = input.trim().toLowerCase();
    if (q.isEmpty) return null;
    for (final p in products) {
      if (p.sku.toLowerCase() == q) return p;
      if (p.variants.any((v) => (v.skuVariant ?? '').toLowerCase() == q)) {
        return p;
      }
    }
    return null;
  }

  List<Product> get filteredProducts {
    return products.where((p) {
      final matchesCat = switch (selectedCategory) {
        'Semua' => true,
        'New Arrival' => p.badge == 'New Arrival',
        'Best Seller' => p.badge == 'Best Seller',
        _ => p.category == selectedCategory,
      };
      if (!matchesCat) return false;
      if (searchQuery.trim().isEmpty) return true;
      final q = searchQuery.trim().toLowerCase();
      final inName = p.name.toLowerCase().contains(q);
      final inSku = p.sku.toLowerCase().contains(q);
      final inCat = p.category.toLowerCase().contains(q);
      final inVar = p.variants.any(
        (v) =>
            v.colorName.toLowerCase().contains(q) ||
            v.sizeLabel.toLowerCase().contains(q) ||
            (v.skuVariant ?? '').toLowerCase().contains(q),
      );
      return inName || inSku || inCat || inVar;
    }).toList();
  }

  int get lowStockVariantCount {
    int count = 0;
    for (final p in products) {
      for (final v in p.variants) {
        if (v.stockFloor1 <= 2 || v.stockFloor2 <= 2) count++;
      }
    }
    return count;
  }

  List<StockMutation> get incomingProductHistory => mutations
      .where((m) =>
          m.mutationType == 'Produk Baru' ||
          m.mutationType == 'Stok Masuk' ||
          m.mutationType == 'Transfer Masuk')
      .toList();

  List<StockMutation> get newProductHistory =>
      mutations.where((m) => m.mutationType == 'Produk Baru').toList();

  List<StockMutation> get restockHistory =>
      mutations.where((m) => m.mutationType == 'Stok Masuk').toList();

  // =========================================================================
  // CART & CHECKOUT LOGIC (OFFLINE-FIRST WRITE)
  // =========================================================================
  int get cartItemCount => cart.fold(0, (sum, i) => sum + i.qty);

  /// Subtotal harga awal sebelum diskon produk/hangtag
  double get cartGrossSubtotal =>
      cart.fold(0, (sum, i) => sum + i.originalLineTotal);

  /// Total diskon langsung dari harga diskon produk/hangtag
  double get cartProductDiscount =>
      cart.fold(0, (sum, i) => sum + i.productDiscountTotal);

  /// Subtotal efektif setelah diskon produk (basis diskon member/voucher)
  double get cartSubtotal => cart.fold(0, (sum, i) => sum + i.lineTotal);

  double get memberDiscountAmount {
    if (selectedMember == null) return 0;
    return cartSubtotal * (selectedMember!.discountPercent / 100);
  }

  double get voucherDiscountAmount {
    if (appliedVoucher == null) return 0;
    if (!appliedVoucher!.isActive) return 0;
    if (cartSubtotal < appliedVoucher!.minPurchase) return 0;
    if (appliedVoucher!.discountType == 'percent') {
      return (cartSubtotal - memberDiscountAmount) *
          (appliedVoucher!.discountValue / 100);
    }
    return appliedVoucher!.discountValue;
  }

  double get taxableAmount {
    final v = cartSubtotal - memberDiscountAmount - voucherDiscountAmount;
    return v < 0 ? 0 : v;
  }

  double get taxAmount => taxableAmount * (settings.taxRate / 100);

  double get grandTotal => taxableAmount + taxAmount;

  String get nextInvoicePreview {
    final now = DateTime.now();
    final y = now.year.toString();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    final seq = (transactions.length + 1).toString().padLeft(3, '0');
    return 'INV-$y$m$d-$seq';
  }

  String _generateUniqueInvoiceNo() {
    final now = DateTime.now();
    final yy = (now.year % 100).toString().padLeft(2, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    final tail =
        (now.millisecondsSinceEpoch % 10000).toString().padLeft(4, '0');
    var candidate = 'INV-$yy$m$d-$tail';
    int bump = 1;
    while (transactions.any((t) => t.invoiceNo == candidate)) {
      candidate = 'INV-$yy$m$d-$tail-$bump';
      bump++;
    }
    return candidate;
  }

  int _totalVariantQtyInCart(String variantId) {
    return cart
        .where((c) => c.variant.id == variantId)
        .fold(0, (s, c) => s + c.qty);
  }

  String? addToCart(
    Product product,
    ProductVariant variant, {
    int qty = 1,
    String? note,
    String? floorOverride,
  }) {
    if (qty <= 0) return 'Jumlah item minimal 1 pcs.';
    final floorToCheck =
        floorOverride ?? (activeFloor == 'Semua' ? 'Lantai 1' : activeFloor);
    final available = variant.stockForFloor(floorToCheck);
    final totalAlreadyInCart = _totalVariantQtyInCart(variant.id);

    if (totalAlreadyInCart + qty > available) {
      return 'Stok $floorToCheck hanya tersedia $available pcs untuk ${variant.label} (di keranjang: $totalAlreadyInCart pcs).';
    }

    final cleanNote = (note ?? '').trim();
    final existingIdx = cart.indexWhere(
      (c) => c.variant.id == variant.id && (c.note ?? '') == cleanNote,
    );

    if (existingIdx >= 0) {
      cart[existingIdx].qty += qty;
    } else {
      cart.add(
        CartItem(
          product: product,
          variant: variant,
          qty: qty,
          note: cleanNote.isEmpty ? null : cleanNote,
        ),
      );
    }
    notifyListeners();
    return null;
  }

  String? updateCartQty(int index, int delta) {
    if (index < 0 || index >= cart.length) return null;
    final item = cart[index];
    final nextQty = item.qty + delta;
    if (nextQty <= 0) {
      cart.removeAt(index);
      notifyListeners();
      return null;
    }

    final floorToCheck = activeFloor == 'Semua' ? 'Lantai 1' : activeFloor;
    final available = item.variant.stockForFloor(floorToCheck);
    final otherSameVariantQty =
        _totalVariantQtyInCart(item.variant.id) - item.qty;

    if (otherSameVariantQty + nextQty > available) {
      return 'Maksimal stok $floorToCheck untuk ${item.variant.label} adalah $available pcs.';
    }

    item.qty = nextQty;
    notifyListeners();
    return null;
  }

  void clearCart() {
    cart.clear();
    selectedMember = null;
    appliedVoucher = null;
    notifyListeners();
  }

  void selectMember(Member? m) {
    selectedMember = m;
    notifyListeners();
  }

  void removeVoucher() {
    appliedVoucher = null;
    notifyListeners();
  }

  String? applyVoucherCode(String code) {
    final clean = code.trim().toUpperCase();
    if (clean.isEmpty) {
      appliedVoucher = null;
      notifyListeners();
      return null;
    }
    final match = vouchers
        .where((v) => v.code.toUpperCase() == clean && v.isActive)
        .toList();
    if (match.isEmpty) {
      return 'Kode voucher "$clean" tidak ditemukan atau tidak aktif.';
    }
    if (cartSubtotal < match.first.minPurchase) {
      return 'Minimal belanja ${LyFormat.rupiah(match.first.minPurchase)} untuk voucher ${match.first.code}.';
    }
    appliedVoucher = match.first;
    notifyListeners();
    return null;
  }

  void holdCurrentCart(String label) {
    if (cart.isEmpty) return;
    heldOrders.insert(
      0,
      HeldOrder(
        id: _uuid.v4(),
        label: label.trim().isEmpty
            ? 'Fitting Room #${heldOrders.length + 1}'
            : label.trim(),
        heldAt: DateTime.now(),
        items: cart
            .map((c) => CartItem(
                  product: c.product,
                  variant: c.variant,
                  qty: c.qty,
                  note: c.note,
                ))
            .toList(),
        memberId: selectedMember?.id,
        voucherCode: appliedVoucher?.code,
      ),
    );
    clearCart();
  }

  void resumeHeldOrder(String id) {
    final idx = heldOrders.indexWhere((h) => h.id == id);
    if (idx < 0) return;
    final held = heldOrders.removeAt(idx);
    cart = List<CartItem>.from(held.items);
    selectedMember = held.memberId == null
        ? null
        : members.where((m) => m.id == held.memberId).firstOrNull;
    appliedVoucher = held.voucherCode == null
        ? null
        : vouchers
            .where((v) => v.code == held.voucherCode && v.isActive)
            .firstOrNull;
    notifyListeners();
  }

  void deleteHeldOrder(String id) {
    heldOrders.removeWhere((h) => h.id == id);
    notifyListeners();
  }

  Future<TransactionRecord> checkout({
    required String paymentMethod,
    required double cashReceived,
    List<PaymentSplit>? paymentSplits,
  }) async {
    if (cart.isEmpty) {
      throw StateError('Keranjang masih kosong.');
    }

    final total = grandTotal;
    final splits = (paymentSplits ?? const <PaymentSplit>[])
        .where((s) => s.amount > 0)
        .toList();
    final isSplit = splits.length >= 2;

    double effectiveCashReceived = cashReceived;
    double change = 0.0;
    String finalMethodLabel = paymentMethod;

    if (isSplit) {
      final splitTotal = splits.fold<double>(0, (s, e) => s + e.amount);
      if (splitTotal + 0.5 < total) {
        throw StateError(
          'Total pembayaran split kurang ${LyFormat.rupiah(total - splitTotal)}.',
        );
      }
      finalMethodLabel =
          'Split (${splits.map((e) => e.method).toSet().join(' + ')})';
      final cashSplit = splits
          .where((e) => e.method == 'Tunai')
          .fold<double>(0, (s, e) => s + e.amount);
      effectiveCashReceived = cashReceived > 0 ? cashReceived : cashSplit;
      if (cashSplit > 0 && effectiveCashReceived > cashSplit) {
        change = (effectiveCashReceived - cashSplit).clamp(0, double.infinity);
      } else if (splitTotal > total) {
        change = (splitTotal - total).clamp(0, double.infinity);
      }
    } else {
      if (paymentMethod == 'Tunai' && cashReceived < total) {
        throw StateError(
          'Uang tunai kurang ${LyFormat.rupiah(total - cashReceived)}.',
        );
      }
      change = paymentMethod == 'Tunai'
          ? (cashReceived - total).clamp(0, double.infinity).toDouble()
          : 0.0;
      effectiveCashReceived = paymentMethod == 'Tunai' ? cashReceived : total;
    }

    final floorUsed = activeFloor == 'Semua' ? 'Lantai 1' : activeFloor;
    final invNo = _generateUniqueInvoiceNo();

    final grossSubtotalVal = cartGrossSubtotal;
    final productDiscVal = cartProductDiscount;
    final netAfterProdDisc = cartSubtotal;
    final extraDiscVal = memberDiscountAmount + voucherDiscountAmount;
    final cartSnapshot = List<CartItem>.from(cart);
    final memberSnapshot = selectedMember;

    final txItems = cartSnapshot.map((c) {
      final share =
          netAfterProdDisc > 0 ? (c.lineTotal / netAfterProdDisc) : 0.0;
      final itemDisc =
          (c.productDiscountTotal + (extraDiscVal * share)).roundToDouble();
      return TransactionItemRecord(
        productId: c.product.id,
        variantId: c.variant.id,
        sku: c.product.sku,
        productName: c.product.name,
        category: c.product.category,
        colorName: c.variant.colorName,
        sizeLabel: c.variant.sizeLabel,
        qty: c.qty,
        unitPrice: c.product.price,
        costPrice: c.product.costPrice,
        discountAmount: itemDisc,
        note: c.note,
      );
    }).toList();

    final tx = TransactionRecord(
      id: _uuid.v4(),
      invoiceNo: invNo,
      floor: floorUsed,
      cashierName: activeCashier,
      memberId: memberSnapshot?.id,
      memberName: memberSnapshot?.name ?? 'Pelanggan Umum (Walk-In)',
      subtotal: grossSubtotalVal,
      productDiscount: productDiscVal,
      memberDiscount: memberDiscountAmount,
      voucherCode: appliedVoucher?.code,
      voucherDiscount: voucherDiscountAmount,
      taxAmount: taxAmount,
      totalAmount: total,
      paymentMethod: finalMethodLabel,
      paymentSplits: isSplit ? splits : const [],
      cashReceived: effectiveCashReceived,
      changeAmount: change,
      status: 'Selesai',
      createdAt: DateTime.now(),
      items: txItems,
    );

    // 1. Update state in-memory & persist locally FIRST (is_synced = 0)
    for (final c in cartSnapshot) {
      final before = c.variant.stockForFloor(floorUsed);
      if (floorUsed == 'Lantai 1') {
        c.variant.stockFloor1 = (c.variant.stockFloor1 - c.qty).clamp(0, 9999);
      } else {
        c.variant.stockFloor2 = (c.variant.stockFloor2 - c.qty).clamp(0, 9999);
      }
      final after = c.variant.stockForFloor(floorUsed);

      await localDb.saveVariant(c.variant, isSynced: false, syncAction: 'update');
      await localDb.enqueueSync(
        entityTable: 'product_variants',
        entityId: c.variant.id,
        action: 'update',
        payload: {
          ...c.variant.toJson(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
      );

      final mut = StockMutation(
        id: _uuid.v4(),
        productName: c.product.name,
        variantLabel: c.variant.label,
        floor: floorUsed,
        mutationType: 'Penjualan',
        qtyChange: -c.qty,
        stockBefore: before,
        stockAfter: after,
        note: 'Transaksi #$invNo',
        actorName: activeCashier,
        createdAt: DateTime.now(),
      );
      mutations.insert(0, mut);
      await localDb.saveStockMutation(
        mut,
        productId: c.product.id,
        variantId: c.variant.id,
        isSynced: false,
        syncAction: 'create',
      );
      await localDb.enqueueSync(
        entityTable: 'stock_mutations',
        entityId: mut.id,
        action: 'create',
        payload: _mutationPayload(mut,
            productId: c.product.id, variantId: c.variant.id),
      );
    }

    if (memberSnapshot != null) {
      memberSnapshot.totalSpent += total;
      memberSnapshot.points += (total / 10000).floor();
      await localDb.saveMember(memberSnapshot,
          isSynced: false, syncAction: 'update');
      await localDb.enqueueSync(
        entityTable: 'members',
        entityId: memberSnapshot.id,
        action: 'update',
        payload: _memberPayload(memberSnapshot),
      );
    }

    transactions.insert(0, tx);
    await localDb.saveTransaction(tx, isSynced: false, syncAction: 'create');
    await localDb.enqueueSync(
      entityTable: 'transactions',
      entityId: tx.id,
      action: 'create',
      payload: _transactionPayload(tx),
    );

    clearCart();

    // 2. Push ke Supabase di background jika online
    unawaited(syncService.notifyLocalMutation());
    return tx;
  }

  Future<bool> returnOrVoidTransaction(
    String txId,
    String newStatus,
    String pin, {
    String reason = '',
  }) async {
    final supervisorName = resolveSupervisorNameForPin(pin);
    if (supervisorName == null) return false;
    final idx = transactions.indexWhere((t) => t.id == txId);
    if (idx < 0) return false;
    final tx = transactions[idx];
    if (tx.status != 'Selesai') return false;

    final now = DateTime.now();
    tx.status = newStatus;
    tx.returnSupervisorName = supervisorName;
    tx.returnReason = reason.trim().isEmpty ? null : reason.trim();
    tx.returnedAt = now;
    await localDb.saveTransaction(tx, isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'transaction_status',
      entityId: tx.id,
      action: 'update',
      payload: {
        'id': tx.id,
        'status': newStatus,
        'return_supervisor_name': supervisorName,
        'return_reason': tx.returnReason,
        'returned_at': now.toUtc().toIso8601String(),
      },
    );

    for (final item in tx.items) {
      for (final p in products) {
        final vMatch = p.variants.where((v) => v.id == item.variantId).toList();
        if (vMatch.isNotEmpty) {
          final v = vMatch.first;
          final before = v.stockForFloor(tx.floor);
          if (tx.floor == 'Lantai 1') {
            v.stockFloor1 += item.qty;
          } else {
            v.stockFloor2 += item.qty;
          }
          final after = v.stockForFloor(tx.floor);

          await localDb.saveVariant(v, isSynced: false, syncAction: 'update');
          await localDb.enqueueSync(
            entityTable: 'product_variants',
            entityId: v.id,
            action: 'update',
            payload: {
              ...v.toJson(),
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            },
          );

          final mut = StockMutation(
            id: _uuid.v4(),
            productName: item.productName,
            variantLabel: '${item.colorName} • ${item.sizeLabel}',
            floor: tx.floor,
            mutationType: 'Retur',
            qtyChange: item.qty,
            stockBefore: before,
            stockAfter: after,
            note:
                '$newStatus #${tx.invoiceNo} • Kasir: ${tx.cashierName} • Spv: $supervisorName${reason.trim().isNotEmpty ? ' (${reason.trim()})' : ''}',
            actorName: supervisorName,
            createdAt: DateTime.now(),
          );
          mutations.insert(0, mut);
          await localDb.saveStockMutation(
            mut,
            productId: p.id,
            variantId: v.id,
            isSynced: false,
            syncAction: 'create',
          );
          await localDb.enqueueSync(
            entityTable: 'stock_mutations',
            entityId: mut.id,
            action: 'create',
            payload: _mutationPayload(mut, productId: p.id, variantId: v.id),
          );
        }
      }
    }

    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return true;
  }

  // =========================================================================
  // VARIANT MATRIX STOCK MANAGEMENT & PRODUCT CREATION (OFFLINE-FIRST)
  // =========================================================================
  Future<int> applyVariantStockMatrix({
    required Product product,
    required String floor,
    required Map<String, int> additionsByVariantId,
    required String note,
    DateTime? receiptDate,
    String supplierName = '',
    String trackingNo = '',
  }) async {
    int totalAdded = 0;
    final cleanSupplier = supplierName.trim();
    final cleanTracking = trackingNo.trim();
    final when = receiptDate ?? DateTime.now();
    final metaParts = <String>[
      if (cleanSupplier.isNotEmpty) 'Supplier: $cleanSupplier',
      if (cleanTracking.isNotEmpty) 'Resi: $cleanTracking',
      if (note.trim().isNotEmpty) note.trim(),
    ];
    final combinedNote =
        metaParts.isEmpty ? 'Restock Matriks Varian' : metaParts.join(' • ');

    for (final v in product.variants) {
      final addQty = additionsByVariantId[v.id] ?? 0;
      if (addQty <= 0) continue;
      final before = v.stockForFloor(floor);
      if (floor == 'Lantai 1') {
        v.stockFloor1 += addQty;
      } else {
        v.stockFloor2 += addQty;
      }
      final after = v.stockForFloor(floor);
      totalAdded += addQty;

      await localDb.saveVariant(v, isSynced: false, syncAction: 'update');
      await localDb.enqueueSync(
        entityTable: 'product_variants',
        entityId: v.id,
        action: 'update',
        payload: {
          ...v.toJson(),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
      );

      final mut = StockMutation(
        id: _uuid.v4(),
        productName: product.name,
        variantLabel: v.label,
        floor: floor,
        mutationType: 'Stok Masuk',
        qtyChange: addQty,
        stockBefore: before,
        stockAfter: after,
        note: combinedNote,
        actorName: activeCashier,
        createdAt: when,
      );
      mutations.insert(0, mut);
      await localDb.saveStockMutation(
        mut,
        productId: product.id,
        variantId: v.id,
        isSynced: false,
        syncAction: 'create',
      );
      await localDb.enqueueSync(
        entityTable: 'stock_mutations',
        entityId: mut.id,
        action: 'create',
        payload: _mutationPayload(mut, productId: product.id, variantId: v.id),
      );
    }

    if (totalAdded > 0) {
      final receipt = RestockReceipt(
        id: _uuid.v4(),
        receiptDate: when,
        supplierName: cleanSupplier.isEmpty ? 'Supplier Internal' : cleanSupplier,
        trackingNo: cleanTracking,
        productId: product.id,
        productName: product.name,
        floor: floor,
        totalQty: totalAdded,
        note: note.trim(),
        actorName: activeCashier,
        createdAt: DateTime.now(),
      );
      restockReceipts.insert(0, receipt);
      await localDb.saveRestockReceipt(receipt,
          isSynced: false, syncAction: 'create');
      await localDb.enqueueSync(
        entityTable: 'restock_receipts',
        entityId: receipt.id,
        action: 'create',
        payload: receipt.toJson(),
      );
    }

    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return totalAdded;
  }

  /// Retur Produk Cacat ke Supplier (potong stok display + masuk pengawasan sampai pengganti diterima)
  Future<String?> reportDefectReturn({
    required Product product,
    required ProductVariant variant,
    required String floor,
    required int qty,
    required String supplierName,
    String trackingNoOut = '',
    required String defectReason,
  }) async {
    if (qty <= 0) return 'Jumlah produk cacat minimal 1 pcs.';
    if (supplierName.trim().isEmpty) return 'Nama supplier / toko wajib diisi.';
    if (defectReason.trim().isEmpty) return 'Keterangan cacat produk wajib diisi.';

    final available = variant.stockForFloor(floor);
    if (qty > available) {
      return 'Stok $floor untuk ${variant.label} hanya $available pcs.';
    }

    final before = available;
    if (floor == 'Lantai 1') {
      variant.stockFloor1 -= qty;
    } else {
      variant.stockFloor2 -= qty;
    }
    final after = variant.stockForFloor(floor);

    await localDb.saveVariant(variant, isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'product_variants',
      entityId: variant.id,
      action: 'update',
      payload: {
        ...variant.toJson(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );

    final now = DateTime.now();
    final dateTag = DateFormat('yyMMdd').format(now);
    final seq = (defectReturns.length + 1).toString().padLeft(2, '0');
    final cleanTrackOut = trackingNoOut.trim();
    final initialStatus =
        cleanTrackOut.isNotEmpty ? 'Dikirim ke Supplier' : 'Dilaporkan';

    final record = DefectReturnRecord(
      id: _uuid.v4(),
      returnNo: 'RTR-CCT-$dateTag-$seq',
      productId: product.id,
      productName: product.name,
      variantId: variant.id,
      variantLabel: variant.label,
      floor: floor,
      qty: qty,
      supplierName: supplierName.trim(),
      trackingNoOut: cleanTrackOut,
      defectReason: defectReason.trim(),
      status: initialStatus,
      reportedBy: activeCashier,
      reportedAt: now,
      shippedAt: cleanTrackOut.isNotEmpty ? now : null,
    );

    defectReturns.insert(0, record);
    await localDb.saveDefectReturn(record,
        isSynced: false, syncAction: 'create');
    await localDb.enqueueSync(
      entityTable: 'defect_returns',
      entityId: record.id,
      action: 'create',
      payload: record.toJson(),
    );

    final mut = StockMutation(
      id: _uuid.v4(),
      productName: product.name,
      variantLabel: variant.label,
      floor: floor,
      mutationType: 'Retur',
      qtyChange: -qty,
      stockBefore: before,
      stockAfter: after,
      note:
          'Retur Cacat ${record.returnNo} ke ${record.supplierName} (${record.defectReason})',
      actorName: activeCashier,
      createdAt: now,
    );
    mutations.insert(0, mut);
    await localDb.saveStockMutation(
      mut,
      productId: product.id,
      variantId: variant.id,
      isSynced: false,
      syncAction: 'create',
    );
    await localDb.enqueueSync(
      entityTable: 'stock_mutations',
      entityId: mut.id,
      action: 'create',
      payload:
          _mutationPayload(mut, productId: product.id, variantId: variant.id),
    );

    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  /// Update status pengawasan produk cacat (Dilaporkan -> Dikirim -> Pengganti Dikirim -> Diterima Kembali)
  Future<String?> updateDefectReturnStatus({
    required String id,
    required String newStatus,
    String? trackingNoOut,
    String? trackingNoIn,
    String? resolutionNote,
  }) async {
    final idx = defectReturns.indexWhere((d) => d.id == id);
    if (idx < 0) return 'Data retur cacat tidak ditemukan.';
    final rec = defectReturns[idx];
    final wasCompleted = rec.isCompleted;
    final now = DateTime.now();

    if (trackingNoOut != null && trackingNoOut.trim().isNotEmpty) {
      rec.trackingNoOut = trackingNoOut.trim();
    }
    if (trackingNoIn != null && trackingNoIn.trim().isNotEmpty) {
      rec.trackingNoIn = trackingNoIn.trim();
    }
    if (resolutionNote != null && resolutionNote.trim().isNotEmpty) {
      rec.resolutionNote = resolutionNote.trim();
    }
    rec.status = newStatus;
    if (newStatus == 'Dikirim ke Supplier' && rec.shippedAt == null) {
      rec.shippedAt = now;
    }
    if (newStatus == 'Diterima Kembali' && !wasCompleted) {
      rec.receivedAt = now;
      // Otomatis kembalikan stok pengganti ke lantai asal
      final prod = products.where((p) => p.id == rec.productId).firstOrNull;
      final variant =
          prod?.variants.where((v) => v.id == rec.variantId).firstOrNull;
      if (prod != null && variant != null) {
        final before = variant.stockForFloor(rec.floor);
        if (rec.floor == 'Lantai 1') {
          variant.stockFloor1 += rec.qty;
        } else {
          variant.stockFloor2 += rec.qty;
        }
        final after = variant.stockForFloor(rec.floor);

        await localDb.saveVariant(variant, isSynced: false, syncAction: 'update');
        await localDb.enqueueSync(
          entityTable: 'product_variants',
          entityId: variant.id,
          action: 'update',
          payload: {
            ...variant.toJson(),
            'updated_at': now.toUtc().toIso8601String(),
          },
        );

        final mut = StockMutation(
          id: _uuid.v4(),
          productName: prod.name,
          variantLabel: variant.label,
          floor: rec.floor,
          mutationType: 'Stok Masuk',
          qtyChange: rec.qty,
          stockBefore: before,
          stockAfter: after,
          note:
              'Pengganti Retur Cacat ${rec.returnNo} diterima (${rec.supplierName}${rec.trackingNoIn.isNotEmpty ? ' • Resi: ${rec.trackingNoIn}' : ''})',
          actorName: activeCashier,
          createdAt: now,
        );
        mutations.insert(0, mut);
        await localDb.saveStockMutation(
          mut,
          productId: prod.id,
          variantId: variant.id,
          isSynced: false,
          syncAction: 'create',
        );
        await localDb.enqueueSync(
          entityTable: 'stock_mutations',
          entityId: mut.id,
          action: 'create',
          payload: _mutationPayload(mut, productId: prod.id, variantId: variant.id),
        );
      }
    }

    await localDb.saveDefectReturn(rec, isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'defect_returns',
      entityId: rec.id,
      action: 'update',
      payload: {
        ...rec.toJson(),
        'updated_at': now.toUtc().toIso8601String(),
      },
    );

    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  Future<String?> transferVariantStock({
    required Product product,
    required ProductVariant variant,
    required String fromFloor,
    required String toFloor,
    required int qty,
    required String note,
  }) async {
    if (fromFloor == toFloor) return 'Lantai asal dan tujuan tidak boleh sama.';
    if (qty <= 0) return 'Jumlah transfer minimal 1 pcs.';
    final sourceStock = variant.stockForFloor(fromFloor);
    if (qty > sourceStock) {
      return 'Stok $fromFloor hanya $sourceStock pcs.';
    }

    final beforeFrom = variant.stockForFloor(fromFloor);
    final beforeTo = variant.stockForFloor(toFloor);

    if (fromFloor == 'Lantai 1') {
      variant.stockFloor1 -= qty;
      variant.stockFloor2 += qty;
    } else {
      variant.stockFloor2 -= qty;
      variant.stockFloor1 += qty;
    }

    await localDb.saveVariant(variant, isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'product_variants',
      entityId: variant.id,
      action: 'update',
      payload: {
        ...variant.toJson(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );

    final now = DateTime.now();
    final cleanReason = note.trim().isEmpty
        ? 'Pemindahan display $fromFloor ke $toFloor'
        : note.trim();

    final dateTag = DateFormat('yyMMdd').format(now);
    final seq = (floorTransfers.length + 1).toString().padLeft(2, '0');
    final transferRecord = FloorTransferRecord(
      id: _uuid.v4(),
      transferNo: 'TRF-LYCO-$dateTag-$seq',
      productId: product.id,
      productSku: product.sku,
      productName: product.name,
      variantId: variant.id,
      variantLabel: variant.label,
      fromFloor: fromFloor,
      toFloor: toFloor,
      qty: qty,
      reason: cleanReason,
      userName: activeCashier,
      userRole: currentRole,
      createdAt: now,
    );
    floorTransfers.insert(0, transferRecord);
    await localDb.saveFloorTransfer(
      transferRecord,
      isSynced: false,
      syncAction: 'create',
    );
    await localDb.enqueueSync(
      entityTable: 'floor_transfers',
      entityId: transferRecord.id,
      action: 'create',
      payload: {
        ...transferRecord.toJson(),
        'updated_at': now.toUtc().toIso8601String(),
      },
    );

    final outMut = StockMutation(
      id: _uuid.v4(),
      productName: product.name,
      variantLabel: variant.label,
      floor: fromFloor,
      mutationType: 'Transfer Keluar',
      qtyChange: -qty,
      stockBefore: beforeFrom,
      stockAfter: variant.stockForFloor(fromFloor),
      note: 'Transfer ke $toFloor ($cleanReason)',
      actorName: activeCashier,
      createdAt: now,
    );
    final inMut = StockMutation(
      id: _uuid.v4(),
      productName: product.name,
      variantLabel: variant.label,
      floor: toFloor,
      mutationType: 'Transfer Masuk',
      qtyChange: qty,
      stockBefore: beforeTo,
      stockAfter: variant.stockForFloor(toFloor),
      note: 'Dari $fromFloor ($cleanReason)',
      actorName: activeCashier,
      createdAt: now,
    );

    mutations.insertAll(0, [inMut, outMut]);
    for (final m in [outMut, inMut]) {
      await localDb.saveStockMutation(
        m,
        productId: product.id,
        variantId: variant.id,
        isSynced: false,
        syncAction: 'create',
      );
      await localDb.enqueueSync(
        entityTable: 'stock_mutations',
        entityId: m.id,
        action: 'create',
        payload:
            _mutationPayload(m, productId: product.id, variantId: variant.id),
      );
    }

    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  /// Rekomendasi Restock otomatis dari relasional stok saat ini (untuk Monitoring Sup–Owner)
  List<
      ({
        Product product,
        ProductVariant variant,
        int totalStock,
        int openOrderQty,
        int suggestedOrderQty,
      })> get lowStockRestockSuggestions {
    final openByVariant = <String, int>{};
    for (final o in restockOrders) {
      if (o.isOpen) {
        openByVariant[o.variantId] =
            (openByVariant[o.variantId] ?? 0) + o.orderedQty;
      }
    }
    final list = <({
      Product product,
      ProductVariant variant,
      int totalStock,
      int openOrderQty,
      int suggestedOrderQty,
    })>[];
    for (final p in products) {
      for (final v in p.variants) {
        final tot = v.totalStock;
        if (tot <= 4 || v.stockFloor1 <= 1 || v.stockFloor2 <= 1) {
          final openQty = openByVariant[v.id] ?? 0;
          final targetTotal = 8;
          final suggest = (targetTotal - tot - openQty).clamp(2, 24);
          list.add((
            product: p,
            variant: v,
            totalStock: tot,
            openOrderQty: openQty,
            suggestedOrderQty: suggest,
          ));
        }
      }
    }
    list.sort((a, b) => a.totalStock.compareTo(b.totalStock));
    return list;
  }

  /// Membuat Pemesanan Restock / PO baru (Khusus Supervisor/Manager & Owner/Admin)
  Future<String?> createRestockOrder({
    required Product product,
    required ProductVariant variant,
    required String targetFloor,
    required String supplierName,
    required int orderedQty,
    double? unitCost,
    DateTime? expectedDate,
    String trackingNo = '',
    String note = '',
  }) async {
    if (!canMonitorRestockOrders) {
      return 'Hanya Supervisor/Manager atau Owner/Admin yang dapat membuat pemesanan restock.';
    }
    if (supplierName.trim().isEmpty) return 'Nama supplier wajib diisi.';
    if (orderedQty <= 0) return 'Jumlah pesanan minimal 1 pcs.';

    final now = DateTime.now();
    final dateTag = DateFormat('yyMMdd').format(now);
    final seq = (restockOrders.length + 1).toString().padLeft(2, '0');
    final order = RestockOrderRecord(
      id: _uuid.v4(),
      poNumber: 'PO-LYCO-$dateTag-$seq',
      productId: product.id,
      productSku: product.sku,
      productName: product.name,
      variantId: variant.id,
      variantLabel: variant.label,
      targetFloor: targetFloor,
      supplierName: supplierName.trim(),
      orderedQty: orderedQty,
      receivedQty: 0,
      unitCost: unitCost ?? product.costPrice,
      status: 'Dipesan',
      trackingNo: trackingNo.trim(),
      note: note.trim(),
      orderedBy: activeCashier,
      orderedAt: now,
      expectedDate: expectedDate,
    );

    restockOrders.insert(0, order);
    await localDb.saveRestockOrder(order, isSynced: false, syncAction: 'create');
    await localDb.enqueueSync(
      entityTable: 'restock_orders',
      entityId: order.id,
      action: 'create',
      payload: {
        ...order.toJson(),
        'updated_at': now.toUtc().toIso8601String(),
      },
    );
    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  /// Update status Monitoring Pemesanan Restock (Dipesan -> Diproses Supplier -> Dikirim -> Diterima)
  /// Saat berstatus 'Diterima', otomatis menambah stok varian relasional + mencatat RestockReceipt & Mutasi!
  Future<String?> updateRestockOrderStatus({
    required String orderId,
    required String newStatus,
    int? receivedQty,
    String? trackingNo,
    String? note,
  }) async {
    if (!canMonitorRestockOrders) {
      return 'Hanya Supervisor/Manager atau Owner/Admin yang dapat memperbarui status pemesanan restock.';
    }
    final idx = restockOrders.indexWhere((o) => o.id == orderId);
    if (idx < 0) return 'Data pemesanan restock tidak ditemukan.';
    final rec = restockOrders[idx];
    final wasCompleted = rec.isCompleted;
    final now = DateTime.now();

    if (trackingNo != null && trackingNo.trim().isNotEmpty) {
      rec.trackingNo = trackingNo.trim();
    }
    if (note != null && note.trim().isNotEmpty) {
      rec.note = note.trim();
    }
    rec.status = newStatus;

    if (newStatus == 'Diterima' && !wasCompleted) {
      final qtyIn = (receivedQty != null && receivedQty > 0)
          ? receivedQty
          : rec.orderedQty;
      rec.receivedQty = qtyIn;
      rec.receivedAt = now;

      final prod = products.where((p) => p.id == rec.productId).firstOrNull;
      final variant =
          prod?.variants.where((v) => v.id == rec.variantId).firstOrNull;
      if (prod != null && variant != null) {
        final before = variant.stockForFloor(rec.targetFloor);
        if (rec.targetFloor == 'Lantai 1') {
          variant.stockFloor1 += qtyIn;
        } else {
          variant.stockFloor2 += qtyIn;
        }
        final after = variant.stockForFloor(rec.targetFloor);

        await localDb.saveVariant(variant, isSynced: false, syncAction: 'update');
        await localDb.enqueueSync(
          entityTable: 'product_variants',
          entityId: variant.id,
          action: 'update',
          payload: {
            ...variant.toJson(),
            'updated_at': now.toUtc().toIso8601String(),
          },
        );

        final mut = StockMutation(
          id: _uuid.v4(),
          productName: prod.name,
          variantLabel: variant.label,
          floor: rec.targetFloor,
          mutationType: 'Stok Masuk',
          qtyChange: qtyIn,
          stockBefore: before,
          stockAfter: after,
          note:
              'Penerimaan ${rec.poNumber} • Supplier: ${rec.supplierName}${rec.trackingNo.isNotEmpty ? ' • Resi: ${rec.trackingNo}' : ''}',
          actorName: activeCashier,
          createdAt: now,
        );
        mutations.insert(0, mut);
        await localDb.saveStockMutation(
          mut,
          productId: prod.id,
          variantId: variant.id,
          isSynced: false,
          syncAction: 'create',
        );
        await localDb.enqueueSync(
          entityTable: 'stock_mutations',
          entityId: mut.id,
          action: 'create',
          payload: _mutationPayload(mut, productId: prod.id, variantId: variant.id),
        );

        final receipt = RestockReceipt(
          id: _uuid.v4(),
          receiptDate: now,
          supplierName: rec.supplierName,
          trackingNo: rec.trackingNo.isNotEmpty ? rec.trackingNo : rec.poNumber,
          productId: prod.id,
          productName: prod.name,
          floor: rec.targetFloor,
          totalQty: qtyIn,
          note: 'Diterima dari ${rec.poNumber}${rec.note.isNotEmpty ? ' • ${rec.note}' : ''}',
          actorName: activeCashier,
          createdAt: now,
        );
        restockReceipts.insert(0, receipt);
        await localDb.saveRestockReceipt(receipt,
            isSynced: false, syncAction: 'create');
        await localDb.enqueueSync(
          entityTable: 'restock_receipts',
          entityId: receipt.id,
          action: 'create',
          payload: receipt.toJson(),
        );
      }
    }

    await localDb.saveRestockOrder(rec, isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'restock_orders',
      entityId: rec.id,
      action: 'update',
      payload: {
        ...rec.toJson(),
        'updated_at': now.toUtc().toIso8601String(),
      },
    );
    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  /// Stock Opname / Cek Stok Fisik Baju, Tas & Sepatu oleh Kasir / Manager / Admin.
  /// Mencocokkan hitungan fisik rak dengan sistem, menyimpan selisih ke mutasi stok,
  /// DAN selalu membuat catatan Historical Audit Stock Opname untuk diperiksa Owner/Supervisor.
  Future<({int checkedCount, int adjustedCount})> submitStockOpnameBatch({
    required String floor,
    required Map<String, int> actualStockByVariantId,
    String categoryFilter = 'Semua',
    String note = '',
  }) async {
    int checked = 0;
    int adjusted = 0;
    int totalVariance = 0;
    final auditItems = <StockOpnameItemDetail>[];
    final now = DateTime.now();
    final cleanNote = note.trim().isEmpty
        ? 'Cek & Stock Opname Fisik ($currentRole)'
        : note.trim();

    for (final p in products) {
      for (final v in p.variants) {
        if (!actualStockByVariantId.containsKey(v.id)) continue;
        checked++;
        final actual = actualStockByVariantId[v.id]!.clamp(0, 9999);
        final before = v.stockForFloor(floor);
        final diff = actual - before;
        auditItems.add(
          StockOpnameItemDetail(
            productId: p.id,
            productName: p.name,
            variantId: v.id,
            variantLabel: v.label,
            systemQty: before,
            actualQty: actual,
          ),
        );
        if (diff == 0) continue;

        if (floor == 'Lantai 1') {
          v.stockFloor1 = actual;
        } else {
          v.stockFloor2 = actual;
        }
        adjusted++;
        totalVariance += diff;

        await localDb.saveVariant(v, isSynced: false, syncAction: 'update');
        await localDb.enqueueSync(
          entityTable: 'product_variants',
          entityId: v.id,
          action: 'update',
          payload: {
            ...v.toJson(),
            'updated_at': now.toUtc().toIso8601String(),
          },
        );

        final mut = StockMutation(
          id: _uuid.v4(),
          productName: p.name,
          variantLabel: v.label,
          floor: floor,
          mutationType: 'Stok Opname',
          qtyChange: diff,
          stockBefore: before,
          stockAfter: actual,
          note: cleanNote,
          actorName: activeCashier,
          createdAt: now,
        );
        mutations.insert(0, mut);
        await localDb.saveStockMutation(
          mut,
          productId: p.id,
          variantId: v.id,
          isSynced: false,
          syncAction: 'create',
        );
        await localDb.enqueueSync(
          entityTable: 'stock_mutations',
          entityId: mut.id,
          action: 'create',
          payload: _mutationPayload(mut, productId: p.id, variantId: v.id),
        );
      }
    }

    if (checked > 0) {
      final dateTag = DateFormat('yyMMdd').format(now);
      final seq = (stockOpnameAudits.length + 1).toString().padLeft(2, '0');
      final audit = StockOpnameAuditRecord(
        id: _uuid.v4(),
        auditNo: 'OPN-LYCO-$dateTag-$seq',
        floor: floor,
        categoryFilter: categoryFilter,
        conductedBy: activeCashier,
        conductedRole: currentRole,
        conductedAt: now,
        totalVariantsChecked: checked,
        discrepancyCount: adjusted,
        totalQtyVariance: totalVariance,
        note: cleanNote,
        items: auditItems,
        auditStatus: 'Menunggu Audit',
      );
      stockOpnameAudits.insert(0, audit);
      await localDb.saveStockOpnameAudit(audit,
          isSynced: false, syncAction: 'create');
      await localDb.enqueueSync(
        entityTable: 'stock_opname_audits',
        entityId: audit.id,
        action: 'create',
        payload: audit.toJson(),
      );
      notifyListeners();
      unawaited(syncService.notifyLocalMutation());
    }
    return (checkedCount: checked, adjustedCount: adjusted);
  }

  /// Verifikasi / Persetujuan Audit Stock Opname oleh Owner / Admin / Manager / Supervisor
  Future<String?> approveStockOpnameAudit({
    required String auditId,
    String? supervisorPin,
    String auditNote = '',
  }) async {
    final idx = stockOpnameAudits.indexWhere((a) => a.id == auditId);
    if (idx < 0) return 'Data audit stock opname tidak ditemukan.';
    final rec = stockOpnameAudits[idx];

    String? auditorName;
    if (supervisorPin != null && supervisorPin.trim().isNotEmpty) {
      auditorName = resolveSupervisorNameForPin(supervisorPin);
      if (auditorName == null) return 'PIN Otorisasi Owner/Supervisor salah.';
    } else if (canAuthorizeReturVoid) {
      auditorName = activeCashier;
    } else {
      return 'Masukkan PIN Owner / Supervisor untuk menyetujui audit.';
    }

    final now = DateTime.now();
    rec.auditStatus = 'Disetujui';
    rec.auditedBy = auditorName;
    rec.auditedAt = now;
    rec.auditNote = auditNote.trim().isEmpty
        ? 'Terverifikasi oleh $auditorName'
        : auditNote.trim();

    await localDb.saveStockOpnameAudit(rec,
        isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'stock_opname_audits',
      entityId: rec.id,
      action: 'update',
      payload: {
        ...rec.toJson(),
        'updated_at': now.toUtc().toIso8601String(),
      },
    );
    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  String suggestNextSku(String category) {
    final prefix = switch (category) {
      'Bags' => 'LY-BAG',
      'Shoes' => 'LY-SHO',
      _ => 'LY-FSH',
    };
    int seq = products.length + 1;
    while (products.any(
      (p) => p.sku.toUpperCase() == '$prefix-${seq.toString().padLeft(3, '0')}',
    )) {
      seq++;
    }
    return '$prefix-${seq.toString().padLeft(3, '0')}';
  }

  Future<Product> createProductWithMatrix({
    required String sku,
    required String name,
    required String category,
    required double price,
    double? discountPrice,
    required double costPrice,
    String? badge,
    String? fallbackImageUrl,
    Uint8List? imageBytes,
    String? imageFileName,
    required List<Map<String, String>> colors,
    required List<String> sizes,
    required int initialFloor1,
    required int initialFloor2,
  }) async {
    final pid = _uuid.v4();
    final validDisc = (discountPrice != null &&
            discountPrice > 0 &&
            discountPrice < price)
        ? discountPrice
        : null;
    final variants = <ProductVariant>[];
    for (final c in colors) {
      for (final s in sizes) {
        final cName = c['name'] ?? 'Default';
        final cCode =
            cName.substring(0, cName.length >= 2 ? 2 : 1).toUpperCase();
        variants.add(
          ProductVariant(
            id: _uuid.v4(),
            productId: pid,
            colorName: cName,
            colorHex: c['hex'] ?? '#3A2A20',
            sizeLabel: s,
            stockFloor1: initialFloor1,
            stockFloor2: initialFloor2,
            skuVariant: '$sku-$cCode-$s',
          ),
        );
      }
    }

    final product = Product(
      id: pid,
      sku: sku,
      name: name,
      category: category,
      price: price,
      discountPrice: validDisc,
      costPrice: costPrice,
      badge: badge,
      imageUrl: fallbackImageUrl,
      localImageBytes: imageBytes,
      variants: variants,
    );

    products.insert(0, product);
    await localDb.saveProduct(product, isSynced: false, syncAction: 'create');

    final productPayload = <String, dynamic>{
      'id': product.id,
      'sku': product.sku,
      'name': product.name,
      'category': product.category,
      'price': product.price,
      'discount_price': product.discountPrice,
      'cost_price': product.costPrice,
      'image_url': product.imageUrl,
      'badge': product.badge,
      'description': product.description,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
      '_variants': product.variants.map((v) => v.toJson()).toList(),
    };
    if (imageBytes != null && imageFileName != null) {
      productPayload['_pending_image_base64'] = base64Encode(imageBytes);
      productPayload['_pending_image_name'] = imageFileName;
    }

    await localDb.enqueueSync(
      entityTable: 'products',
      entityId: product.id,
      action: 'create',
      payload: productPayload,
    );

    final initF1 = initialFloor1 * variants.length;
    final initF2 = initialFloor2 * variants.length;
    final totalInit = initF1 + initF2;
    final mut = StockMutation(
      id: _uuid.v4(),
      productName: product.name,
      variantLabel: '${variants.length} Varian ($category)',
      floor: initF1 > 0 && initF2 > 0
          ? 'Lantai 1 & 2'
          : (initF2 > 0 ? 'Lantai 2' : 'Lantai 1'),
      mutationType: 'Produk Baru',
      qtyChange: totalInit,
      stockBefore: 0,
      stockAfter: totalInit,
      note:
          'Produk masuk baru ($sku) • Lt.1: $initF1 pcs, Lt.2: $initF2 pcs',
      actorName: activeCashier,
      createdAt: DateTime.now(),
    );
    mutations.insert(0, mut);
    await localDb.saveStockMutation(
      mut,
      productId: pid,
      isSynced: false,
      syncAction: 'create',
    );
    await localDb.enqueueSync(
      entityTable: 'stock_mutations',
      entityId: mut.id,
      action: 'create',
      payload: _mutationPayload(mut, productId: pid),
    );

    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return product;
  }

  /// Edit Harga Awal, Harga Diskon (untuk Hanging Tag 2 harga & P&L), dan HPP produk
  Future<String?> updateProductPricing({
    required String productId,
    required double price,
    double? discountPrice,
    required double costPrice,
  }) async {
    final idx = products.indexWhere((p) => p.id == productId);
    if (idx < 0) return 'Produk tidak ditemukan.';
    if (price <= 0) return 'Harga awal harus lebih dari Rp 0.';
    if (discountPrice != null && discountPrice > 0 && discountPrice >= price) {
      return 'Harga diskon harus lebih kecil dari harga awal.';
    }

    final old = products[idx];
    final validDisc = (discountPrice != null && discountPrice > 0)
        ? discountPrice
        : null;
    final updated = old.copyWith(
      price: price,
      discountPrice: validDisc,
      clearDiscountPrice: validDisc == null,
      costPrice: costPrice < 0 ? 0 : costPrice,
    );
    products[idx] = updated;

    await localDb.saveProduct(updated, isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'products',
      entityId: updated.id,
      action: 'update',
      payload: {
        'id': updated.id,
        'sku': updated.sku,
        'name': updated.name,
        'category': updated.category,
        'price': updated.price,
        'discount_price': updated.discountPrice,
        'cost_price': updated.costPrice,
        'image_url': updated.imageUrl,
        'badge': updated.badge,
        'description': updated.description,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
    );

    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  // =========================================================================
  // MEMBERS, VOUCHERS, EXPENSES, SETTINGS (OFFLINE-FIRST)
  // =========================================================================
  Future<String?> addMember({
    required String name,
    required String phone,
    String? email,
    required String tier,
    String? preferences,
  }) async {
    final cleanPhone = phone.trim();
    if (cleanPhone.isEmpty) return 'Nomor WhatsApp wajib diisi.';
    if (members.any((m) => m.phone.trim() == cleanPhone)) {
      return 'Nomor WhatsApp "$cleanPhone" sudah terdaftar.';
    }

    final disc = tier == 'Platinum VIP'
        ? 15.0
        : tier == 'Gold VIP'
            ? 10.0
            : 5.0;
    final m = Member(
      id: _uuid.v4(),
      name: name.trim(),
      phone: cleanPhone,
      email: (email ?? '').trim().isEmpty ? null : email!.trim(),
      tier: tier,
      discountPercent: disc,
      preferences:
          (preferences ?? '').trim().isEmpty ? null : preferences!.trim(),
    );
    members.insert(0, m);
    await localDb.saveMember(m, isSynced: false, syncAction: 'create');
    await localDb.enqueueSync(
      entityTable: 'members',
      entityId: m.id,
      action: 'create',
      payload: _memberPayload(m),
    );
    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  static double defaultDiscountForTier(String tier) => switch (tier) {
        'Platinum VIP' => 15.0,
        'Gold VIP' => 10.0,
        _ => 5.0,
      };

  Future<String?> updateMember({
    required String id,
    required String name,
    required String phone,
    String? email,
    required String tier,
    double? discountPercent,
    String? preferences,
  }) async {
    final idx = members.indexWhere((m) => m.id == id);
    if (idx < 0) return 'Member tidak ditemukan.';
    final cleanName = name.trim();
    final cleanPhone = phone.trim();
    if (cleanName.isEmpty) return 'Nama member wajib diisi.';
    if (cleanPhone.isEmpty) return 'Nomor WhatsApp wajib diisi.';
    final dup = members.any(
      (m) => m.id != id && m.phone.trim() == cleanPhone,
    );
    if (dup) return 'Nomor WhatsApp "$cleanPhone" sudah digunakan member lain.';

    final old = members[idx];
    final updated = Member(
      id: old.id,
      name: cleanName,
      phone: cleanPhone,
      email: (email ?? '').trim().isEmpty ? null : email!.trim(),
      tier: tier,
      discountPercent: discountPercent ?? defaultDiscountForTier(tier),
      points: old.points,
      totalSpent: old.totalSpent,
      preferences:
          (preferences ?? '').trim().isEmpty ? null : preferences!.trim(),
    );
    members[idx] = updated;
    if (selectedMember?.id == updated.id) {
      selectedMember = updated;
    }

    await localDb.saveMember(updated, isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'members',
      entityId: updated.id,
      action: 'update',
      payload: _memberPayload(updated),
    );
    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  Future<String?> deleteMember(String id) async {
    final idx = members.indexWhere((m) => m.id == id);
    if (idx < 0) return 'Member tidak ditemukan.';
    final removed = members.removeAt(idx);
    if (selectedMember?.id == removed.id) {
      selectedMember = null;
    }

    await localDb.deleteMember(removed.id);
    await localDb.enqueueSync(
      entityTable: 'members',
      entityId: removed.id,
      action: 'delete',
      payload: {'id': removed.id},
    );
    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  Future<String?> addVoucher({
    required String code,
    required String title,
    required String discountType,
    required double discountValue,
    required double minPurchase,
  }) async {
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) return 'Kode voucher wajib diisi.';
    if (discountValue <= 0) return 'Nilai potongan harus lebih dari 0.';
    if (vouchers.any((v) => v.code.toUpperCase() == cleanCode)) {
      return 'Kode voucher "$cleanCode" sudah ada.';
    }

    final v = Voucher(
      id: _uuid.v4(),
      code: cleanCode,
      title: title.trim().isEmpty ? 'Promo $cleanCode' : title.trim(),
      discountType: discountType,
      discountValue: discountValue,
      minPurchase: minPurchase < 0 ? 0 : minPurchase,
    );
    vouchers.insert(0, v);
    await localDb.saveVoucher(v, isSynced: false, syncAction: 'create');
    await localDb.enqueueSync(
      entityTable: 'vouchers',
      entityId: v.id,
      action: 'create',
      payload: _voucherPayload(v),
    );
    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  Future<void> toggleVoucher(String id) async {
    final idx = vouchers.indexWhere((v) => v.id == id);
    if (idx < 0) return;
    final target = vouchers[idx];
    target.isActive = !target.isActive;
    if (!target.isActive && appliedVoucher?.id == target.id) {
      appliedVoucher = null;
    }

    await localDb.saveVoucher(target, isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'vouchers',
      entityId: target.id,
      action: 'update',
      payload: _voucherPayload(target),
    );
    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
  }

  Future<String?> updateVoucher({
    required String id,
    required String code,
    required String title,
    required String discountType,
    required double discountValue,
    required double minPurchase,
  }) async {
    final idx = vouchers.indexWhere((v) => v.id == id);
    if (idx < 0) return 'Voucher tidak ditemukan.';
    final cleanCode = code.trim().toUpperCase();
    if (cleanCode.isEmpty) return 'Kode diskon wajib diisi.';
    if (discountValue <= 0) return 'Nilai potongan harus lebih dari 0.';
    if (discountType == 'percent' && discountValue > 100) {
      return 'Persentase diskon maksimal 100%.';
    }
    final dup = vouchers.any(
      (v) => v.id != id && v.code.toUpperCase() == cleanCode,
    );
    if (dup) return 'Kode voucher "$cleanCode" sudah dipakai promo lain.';

    final old = vouchers[idx];
    final updated = Voucher(
      id: old.id,
      code: cleanCode,
      title: title.trim().isEmpty ? 'Promo $cleanCode' : title.trim(),
      discountType: discountType,
      discountValue: discountValue,
      minPurchase: minPurchase < 0 ? 0 : minPurchase,
      isActive: old.isActive,
    );
    vouchers[idx] = updated;
    if (appliedVoucher?.id == updated.id) {
      appliedVoucher = updated;
    }

    await localDb.saveVoucher(updated, isSynced: false, syncAction: 'update');
    await localDb.enqueueSync(
      entityTable: 'vouchers',
      entityId: updated.id,
      action: 'update',
      payload: _voucherPayload(updated),
    );
    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  Future<String?> deleteVoucher(String id) async {
    final idx = vouchers.indexWhere((v) => v.id == id);
    if (idx < 0) return 'Voucher tidak ditemukan.';
    final removed = vouchers.removeAt(idx);
    if (appliedVoucher?.id == removed.id) {
      appliedVoucher = null;
    }
    await localDb.deleteVoucher(removed.id);
    await localDb.enqueueSync(
      entityTable: 'vouchers',
      entityId: removed.id,
      action: 'delete',
      payload: {'id': removed.id},
    );
    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  Future<String?> addExpense({
    String? receiptNo,
    required String title,
    required String category,
    required double amount,
    required String source,
    required String note,
    DateTime? createdAt,
  }) async {
    if (title.trim().isEmpty) return 'Nama pengeluaran wajib diisi.';
    if (amount <= 0) return 'Nominal pengeluaran harus lebih dari 0.';

    final when = createdAt ?? DateTime.now();
    final finalReceipt = (receiptNo ?? '').trim().isEmpty
        ? suggestExpenseReceiptNo(when)
        : receiptNo!.trim().toUpperCase();

    final e = CashExpense(
      id: _uuid.v4(),
      receiptNo: finalReceipt,
      title: title.trim(),
      category: category,
      amount: amount,
      source: source,
      note: note.trim(),
      createdAt: when,
    );
    expenses.insert(0, e);
    await localDb.saveExpense(e, isSynced: false, syncAction: 'create');
    await localDb.enqueueSync(
      entityTable: 'cash_expenses',
      entityId: e.id,
      action: 'create',
      payload: {
        'id': e.id,
        'receipt_no': e.receiptNo,
        'title': e.title,
        'category': e.category,
        'amount': e.amount,
        'source': e.source,
        'note': e.note,
        'created_at': e.createdAt.toUtc().toIso8601String(),
      },
    );
    notifyListeners();
    unawaited(syncService.notifyLocalMutation());
    return null;
  }

  Future<void> updateSettings(
    StoreSettings newSettings, {
    Uint8List? newLogoBytes,
    String? newLogoFileName,
    bool removeLogo = false,
  }) async {
    if (removeLogo) {
      newSettings.logoUrl = null;
      newSettings.logoBytes = null;
    } else if (newLogoBytes != null) {
      newSettings.logoBytes = newLogoBytes;
    } else {
      newSettings.logoUrl ??= settings.logoUrl;
      newSettings.logoBytes ??= settings.logoBytes;
    }

    settings = newSettings;
    activeSupervisor = newSettings.defaultSupervisor;
    openingCashFloat = newSettings.defaultOpeningFloat;

    await localDb.saveSettings(newSettings,
        isSynced: false, syncAction: 'upsert');

    final payload = <String, dynamic>{
      'id': 1,
      'store_name': newSettings.storeName,
      'tagline': newSettings.tagline,
      'address': newSettings.address,
      'instagram': newSettings.instagram,
      'phone': newSettings.phone,
      'cs_contact': newSettings.csContact,
      'tax_rate': newSettings.taxRate,
      'supervisor_pin': newSettings.supervisorPin,
      'default_supervisor': newSettings.defaultSupervisor,
      'owner_name': newSettings.ownerName,
      'default_opening_float': newSettings.defaultOpeningFloat,
      'receipt_footer': newSettings.receiptFooter,
      'logo_url': newSettings.logoUrl,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
    if (!removeLogo && newLogoBytes != null && newLogoFileName != null) {
      payload['_pending_logo_base64'] = base64Encode(newLogoBytes);
      payload['_pending_logo_name'] = newLogoFileName;
    }

    await localDb.enqueueSync(
      entityTable: 'store_settings',
      entityId: '1',
      action: 'upsert',
      payload: payload,
    );
    _safeNotify();
    unawaited(syncService.notifyLocalMutation());
  }

  // =========================================================================
  // PAYLOAD SERIALIZERS FOR OUTBOX SYNC QUEUE
  // =========================================================================
  Map<String, dynamic> _memberPayload(Member m) => {
        'id': m.id,
        'name': m.name,
        'phone': m.phone,
        'email': m.email,
        'tier': m.tier,
        'discount_percent': m.discountPercent,
        'points': m.points,
        'total_spent': m.totalSpent,
        'preferences': m.preferences,
      };

  Map<String, dynamic> _voucherPayload(Voucher v) => {
        'id': v.id,
        'code': v.code,
        'title': v.title,
        'discount_type': v.discountType,
        'discount_value': v.discountValue,
        'min_purchase': v.minPurchase,
        'is_active': v.isActive,
      };

  Map<String, dynamic> _mutationPayload(
    StockMutation m, {
    String? productId,
    String? variantId,
  }) =>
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
        'created_at': m.createdAt.toUtc().toIso8601String(),
      };

  Map<String, dynamic> _transactionPayload(TransactionRecord tx) => {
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
        'payment_splits': tx.paymentSplits.map((e) => e.toJson()).toList(),
        'cash_received': tx.cashReceived,
        'change_amount': tx.changeAmount,
        'status': tx.status,
        'return_supervisor_name': tx.returnSupervisorName,
        'return_reason': tx.returnReason,
        'returned_at': tx.returnedAt?.toUtc().toIso8601String(),
        'created_at': tx.createdAt.toUtc().toIso8601String(),
        '_items': tx.items
            .map((i) => {
                  'transaction_id': tx.id,
                  'product_id': i.productId.isEmpty ? null : i.productId,
                  'variant_id': i.variantId.isEmpty ? null : i.variantId,
                  'sku': i.sku,
                  'product_name': i.productName,
                  'category': i.category,
                  'color_name': i.colorName,
                  'size_label': i.sizeLabel,
                  'qty': i.qty,
                  'unit_price': i.unitPrice,
                  'cost_price': i.costPrice,
                  'discount_amount': i.discountAmount,
                  'note': i.note,
                })
            .toList(),
      };
}
