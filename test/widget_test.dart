import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ly_and_co_pos/config/supabase_config.dart';
import 'package:ly_and_co_pos/main.dart';
import 'package:ly_and_co_pos/models/models.dart';
import 'package:ly_and_co_pos/providers/pos_provider.dart';
import 'package:ly_and_co_pos/screens/transactions_screen.dart';
import 'package:ly_and_co_pos/services/connectivity_service.dart';
import 'package:ly_and_co_pos/services/local_database_service.dart';
import 'package:ly_and_co_pos/services/printer_service.dart';
import 'package:ly_and_co_pos/services/report_export_service.dart';
import 'package:ly_and_co_pos/services/supabase_service.dart';
import 'package:ly_and_co_pos/widgets/date_period_filter_bar.dart';

/// Fake SupabaseService untuk menguji Auto-Sync FIFO, Retry, Idempotency & Smart Pull
class _FakeRemoteSupabaseService extends SupabaseService {
  final List<SyncQueueItem> pushedItems = [];
  final Set<String> remoteProductIds = {};
  int pullCalls = 0;
  int failNextPushes = 0;
  bool enforceProductFk = false;

  _FakeRemoteSupabaseService() : super(supabaseInitialized: true);

  @override
  bool get isLive => true;

  @override
  Future<String?> pushQueueItem(SyncQueueItem item) async {
    if (failNextPushes > 0) {
      failNextPushes--;
      throw Exception('Simulated transient network timeout');
    }
    if (enforceProductFk && item.entityTable == 'products') {
      remoteProductIds.add(item.entityId);
    }
    if (enforceProductFk && item.entityTable == 'product_variants') {
      final pid = item.payload['product_id']?.toString() ?? '';
      if (!remoteProductIds.contains(pid)) {
        throw Exception(
          'PostgrestException(message: insert or update on table "product_variants" violates foreign key constraint "product_variants_product_id_fkey", code: 23503, details: Key is not present in table "products".)',
        );
      }
    }
    pushedItems.add(item);
    return null;
  }

  @override
  Future<List<Product>> fetchProducts({DateTime? since}) async {
    pullCalls++;
    return since == null ? seedProducts() : [];
  }

  @override
  Future<List<ProductVariant>> fetchUpdatedVariantsSince(DateTime since) async =>
      [];

  @override
  Future<List<Member>> fetchMembers({DateTime? since}) async =>
      since == null ? seedMembers() : [];

  @override
  Future<List<Voucher>> fetchVouchers({DateTime? since}) async =>
      since == null ? seedVouchers() : [];

  @override
  Future<List<TransactionRecord>> fetchTransactions({DateTime? since}) async =>
      [];

  @override
  Future<List<StockMutation>> fetchStockMutations({DateTime? since}) async => [];

  @override
  Future<List<CashExpense>> fetchExpenses({DateTime? since}) async => [];

  @override
  Future<List<DailyClosingReport>> fetchDailyClosings({DateTime? since}) async =>
      [];

  @override
  Future<StoreSettings?> fetchSettings({DateTime? since}) async => null;

  @override
  Future<List<RestockReceipt>> fetchRestockReceipts({DateTime? since}) async =>
      [];

  @override
  Future<List<DefectReturnRecord>> fetchDefectReturns({DateTime? since}) async =>
      [];

  @override
  Future<List<StockOpnameAuditRecord>> fetchStockOpnameAudits(
          {DateTime? since}) async =>
      [];

  @override
  Future<List<FloorTransferRecord>> fetchFloorTransfers(
          {DateTime? since}) async =>
      [];

  @override
  Future<List<RestockOrderRecord>> fetchRestockOrders({DateTime? since}) async =>
      [];

  @override
  Future<StorageStats> fetchStorageStats() async =>
      StorageStats(fileCount: 8, totalBytes: 1024 * 1024);
}

PosProvider _createTestProvider({
  LocalDatabaseService? localDb,
  ConnectivityService? connectivity,
  SupabaseService? remote,
  bool autoLoad = false,
  bool autoLoginAsAdmin = true,
}) {
  return PosProvider(
    supabaseInitialized: false,
    autoLoad: autoLoad,
    autoLoginAsAdmin: autoLoginAsAdmin,
    localDatabase: localDb ?? LocalDatabaseService(inMemory: true),
    connectivityService:
        connectivity ?? ConnectivityService(mockMode: true, initialOnline: false),
    supabaseService: remote,
  );
}

void main() {
  group('SupabaseConfig URL normalization', () {
    test('normalizedUrl does not end with /rest/v1', () {
      expect(SupabaseConfig.normalizedUrl.endsWith('/rest/v1'), isFalse);
      expect(SupabaseConfig.normalizedUrl.startsWith('https://'), isTrue);
    });
  });

  group('PosProvider core POS & inventory flows', () {
    test('cart stock checks, member + voucher discounts, checkout & return',
        () async {
      final db = LocalDatabaseService(inMemory: true);
      final pos = _createTestProvider(localDb: db);
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      final product = pos.products.first;
      final variant = product.variants.firstWhere((v) => v.stockFloor1 >= 2);
      final initialStockF1 = variant.stockFloor1;

      expect(pos.addToCart(product, variant, qty: 1, note: 'Pita'), isNull);
      expect(pos.addToCart(product, variant, qty: 1, note: 'Kado'), isNull);
      expect(pos.cartItemCount, 2);

      final overErr = pos.addToCart(product, variant, qty: initialStockF1);
      expect(overErr, isNotNull);

      pos.selectMember(pos.members.first);
      expect(pos.applyVoucherCode('LYCO10'), isNull);
      expect(pos.memberDiscountAmount, greaterThan(0));
      expect(pos.voucherDiscountAmount, greaterThan(0));

      expect(
        () => pos.checkout(paymentMethod: 'Tunai', cashReceived: 1000),
        throwsStateError,
      );

      final tx = await pos.checkout(
        paymentMethod: 'QRIS',
        cashReceived: pos.grandTotal,
      );
      expect(pos.cart, isEmpty);
      expect(variant.stockFloor1, initialStockF1 - 2);
      expect(tx.items.first.sku, product.sku);
      expect(tx.items.first.category, product.category);
      expect(tx.items.first.discountAmount, greaterThan(0));

      expect(await pos.returnOrVoidTransaction(tx.id, 'Retur', '0000'), isFalse);
      expect(await pos.returnOrVoidTransaction(tx.id, 'Retur', '1234'), isTrue);
      expect(variant.stockFloor1, initialStockF1);
    });

    test('deactivating applied voucher clears it from cart', () async {
      final db = LocalDatabaseService(inMemory: true);
      final pos = _createTestProvider(localDb: db);
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      final product = pos.products.first;
      final variant = product.variants.firstWhere((v) => v.stockFloor1 > 0);
      pos.addToCart(product, variant, qty: 1);
      expect(pos.applyVoucherCode('LYCO10'), isNull);
      expect(pos.appliedVoucher, isNotNull);

      await pos.toggleVoucher(pos.appliedVoucher!.id);
      expect(pos.appliedVoucher, isNull);
    });

    test('Daily Closing Report: opname cash reconciliation, deposit & CSV export',
        () async {
      final db = LocalDatabaseService(inMemory: true);
      final pos = _createTestProvider(localDb: db);
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      pos.setShiftConfig(
        shift: 'Full Day (10.00 - 21.00)',
        supervisor: 'Dewi Lestari',
        openingFloat: 1000000,
      );

      const cashSales = 1845000.0;
      const pettyCash = 165000.0;
      const expectedCash = 1000000.0 + cashSales - pettyCash;

      pos.setCashDenominationCount(100000, 22);
      pos.setCashDenominationCount(50000, 7);
      pos.setCashDenominationCount(20000, 6);
      pos.setCashDenominationCount(10000, 1);
      expect(pos.actualCashTotal, expectedCash);

      final report = await pos.saveDailyClosingReport(
        reportDate: DateTime.now(),
        floorFilter: 'Semua',
        grossSales: 6035000,
        totalDiscount: 318000,
        netSales: 5717000,
        cashSales: cashSales,
        cashExpenses: pettyCash,
        notes: 'Saldo kas laci balance.',
      );

      expect(report.documentNo.startsWith('LKH-LYCO-'), isTrue);
      expect(report.expectedCash, 2680000);
      expect(report.actualCash, 2680000);
      expect(report.cashDifference, 0);
      expect(report.reconciliationStatus, 'BALANCE (SESUAI)');
      expect(report.depositToOwner, 1680000);
      expect(pos.dailyClosings.length, 1);

      final csv = pos.buildDailyClosingCsv(
        reportDate: DateTime.now(),
        floorFilter: 'Semua',
        dayTx: pos.transactions,
        dayCashExpenses: pos.expenses.where((e) => e.isCashDrawer).toList(),
      );
      expect(csv, contains('RINCIAN TRANSAKSI PENJUALAN HARIAN'));
      expect(csv, contains('OPNAME KAS FISIK & REKONSILIASI LACI KASIR'));
    });
  });

  group('Offline-First SQLite, Outbox Queue & Auto-Sync Engine', () {
    test('queues offline writes in SQLite, auto-syncs FIFO on reconnect, and skips redundant pull',
        () async {
      final db = LocalDatabaseService(inMemory: true);
      final conn = ConnectivityService(mockMode: true, initialOnline: false);
      final fakeRemote = _FakeRemoteSupabaseService();

      final pos = _createTestProvider(
        localDb: db,
        connectivity: conn,
        remote: fakeRemote,
        autoLoad: false,
      );
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      // Boot offline (Cache-First)
      await pos.loadInitialData();
      expect(pos.isOnline, isFalse);
      expect(pos.products, isNotEmpty);
      expect(fakeRemote.pullCalls, 0);

      // Perform offline mutations (checkout + petty cash expense)
      final prod = pos.products.first;
      final variant = prod.variants.firstWhere((v) => v.stockFloor1 > 0);
      pos.addToCart(prod, variant, qty: 1);
      await pos.checkout(paymentMethod: 'QRIS', cashReceived: pos.grandTotal);
      await pos.addExpense(
        title: 'Beli Pita Offline',
        category: 'Perlengkapan Toko',
        amount: 45000,
        source: 'Kas Tunai',
        note: 'Dicatat saat offline',
      );

      // Wait briefly for async queue counter update
      await Future.delayed(const Duration(milliseconds: 50));

      // Verify data persisted locally in SQLite & queued in sync_queue
      final pendingBefore = await db.getPendingQueue();
      expect(pendingBefore.length, greaterThanOrEqualTo(4));
      expect(fakeRemote.pushedItems, isEmpty);

      // Simulate transient network failure on first attempt (retry should recover!)
      fakeRemote.failNextPushes = 1;

      // Transition Offline -> Online triggers Auto-Sync automatically
      conn.setMockOnline(true);
      await Future.delayed(const Duration(milliseconds: 600));

      // All queued items should now be pushed in FIFO order & queue cleared
      expect(await db.getPendingQueueCount(), 0);
      expect(pos.pendingSyncCount, 0);
      expect(fakeRemote.pushedItems.length, pendingBefore.length);
      expect(pos.lastSyncedAt, isNotNull);

      // Smart Pull: immediate second sync should skip full pull (cache up-to-date)
      final pullCallsBefore = fakeRemote.pullCalls;
      final secondSync = await pos.manualSync(forcePull: false);
      expect(secondSync.skippedPullUpToDate, isTrue);
      expect(fakeRemote.pullCalls, pullCallsBefore);
    });

    test(
        'SyncService self-heals PostgreSQL 23503 foreign key violation by pushing missing parent product first',
        () async {
      final db = LocalDatabaseService(inMemory: true);
      final conn = ConnectivityService(mockMode: true, initialOnline: false);
      final fakeRemote = _FakeRemoteSupabaseService()..enforceProductFk = true;

      final pos = _createTestProvider(
        localDb: db,
        connectivity: conn,
        remote: fakeRemote,
        autoLoad: false,
      );
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      await pos.loadInitialData();
      // Mutate a variant of a locally seeded product (not yet in remoteProductIds!)
      final prod = pos.products.first;
      final variant = prod.variants.first;
      await pos.applyVariantStockMatrix(
        product: prod,
        floor: 'Lantai 1',
        additionsByVariantId: {variant.id: 2},
        supplierName: 'Supplier FK Test',
        note: 'Uji self-healing FK 23503',
      );
      expect(await db.getPendingQueueCount(), greaterThan(0));

      // Go online & sync: fakeRemote throws 23503 for product_variants -> SyncService auto-pushes parent product & retries!
      conn.setMockOnline(true);
      final res = await pos.manualSync(forcePull: false);
      expect(res.error, isNull);
      expect(await db.getPendingQueueCount(), 0);
      expect(fakeRemote.remoteProductIds.contains(prod.id), isTrue);
    });

    test('StaffUser CRUD, supervisor PIN authorization & DB capacity monitoring',
        () async {
      final db = LocalDatabaseService(inMemory: true);
      final pos = _createTestProvider(localDb: db);
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      final initialCount = pos.staffUsers.length;
      final addErr = await pos.addStaffUser(
        name: 'Clara Santoso',
        username: 'clara@lyandco.id',
        role: 'Supervisor',
        floorAssignment: 'Lantai 2',
        pinCode: '5678',
        phone: '0819-7777-8888',
      );
      expect(addErr, isNull);
      expect(pos.staffUsers.length, initialCount + 1);
      // New supervisor PIN should be authorized for Retur/Void
      expect(pos.isAuthorizedSupervisorPin('5678'), isTrue);

      final added =
          pos.staffUsers.firstWhere((u) => u.username == 'clara@lyandco.id');
      expect(await pos.toggleStaffUserActive(added.id), isNull);
      expect(added.isActive, isFalse);
      expect(pos.isAuthorizedSupervisorPin('5678'), isFalse);

      expect(await pos.deleteStaffUser(added.id), isNull);
      expect(pos.staffUsers.length, initialCount);

      // DB capacity monitoring
      await pos.refreshCapacityStats();
      expect(pos.dbUsageStats.tables.length, greaterThanOrEqualTo(10));
      expect(pos.dbUsageStats.totalBytes, greaterThan(0));
    });

    test('Store Logo offline persistence + Real Excel (.xlsx) & PDF (.pdf) generation',
        () async {
      final db = LocalDatabaseService(inMemory: true);
      final pos = _createTestProvider(localDb: db);
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      // Valid 1x1 PNG sample logo bytes
      final samplePng = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      );
      await pos.updateSettings(
        pos.settings,
        newLogoBytes: samplePng,
        newLogoFileName: 'ly_logo.png',
      );
      expect(pos.settings.logoBytes, isNotNull);
      final savedFromDb = await db.getSettings();
      expect(savedFromDb?.logoBytes, isNotNull);

      final payload = DailyReportExportPayload(
        settings: pos.settings,
        documentNo: 'LKH-LYCO-20261208-01',
        reportDate: DateTime.now(),
        floorFilter: 'Semua',
        shiftName: pos.activeShift,
        cashierName: pos.activeCashier,
        supervisorName: pos.activeSupervisor,
        openingFloat: 1000000,
        dayTransactions: pos.transactions,
        allCompletedTransactions: pos.transactions,
        dayCashExpenses: pos.expenses.where((e) => e.isCashDrawer).toList(),
        allExpenses: pos.expenses,
        products: pos.products,
        cashOpnameCounts: const {100000: 25, 50000: 1},
        cashierNotes: 'Test export excel & pdf.',
      );

      // Verify valid ZIP/XLSX magic header ('PK')
      final xlsxBytes = ReportExportService.buildExcelBytes(payload);
      expect(xlsxBytes.length, greaterThan(1000));
      expect(xlsxBytes[0], 0x50); // 'P'
      expect(xlsxBytes[1], 0x4B); // 'K'

      // Verify valid PDF magic header ('%PDF') with embedded logo image
      final pdfBytes = await ReportExportService.buildPdfBytes(payload);
      expect(pdfBytes.length, greaterThan(1000));
      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
    });

    test(
        'Login, Role Management (Admin/Manager/Kasir) & Kasir Stock Opname flow',
        () async {
      final db = LocalDatabaseService(inMemory: true);
      final pos = _createTestProvider(
        localDb: db,
        autoLoginAsAdmin: false,
      );
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      expect(pos.isLoggedIn, isFalse);

      // Invalid password rejected (including old numeric PIN)
      expect(
        await pos.loginWithCredentials(
          usernameOrName: 'alya@lyandco.id',
          password: '1111',
        ),
        isNotNull,
      );
      expect(pos.isLoggedIn, isFalse);

      // Login as Kasir (Alya Putri) with Password
      expect(
        await pos.loginWithCredentials(
          usernameOrName: 'alya@lyandco.id',
          password: 'alya123',
        ),
        isNull,
      );
      expect(pos.isLoggedIn, isTrue);
      expect(pos.currentRole, StaffRoles.kasir);
      expect(pos.activeFloor, 'Lantai 1');

      // Kasir RBAC: CAN access POS, Stock & Catalog; CANNOT access Settings/Vouchers/P&L/Master Products
      expect(pos.canAccessMenu(AppMenu.pos), isTrue);
      expect(pos.canAccessMenu(AppMenu.stock), isTrue);
      expect(pos.canCheckAndUpdateStock, isTrue);
      expect(pos.canAccessMenu(AppMenu.catalog), isTrue);
      expect(pos.canManageProducts, isFalse);
      expect(pos.canAccessMenu(AppMenu.vouchers), isFalse);
      expect(pos.canAccessMenu(AppMenu.settings), isFalse);
      expect(pos.canViewProfitLoss, isFalse);

      // Kasir performs physical Stock Opname on baju/tas/sepatu
      final sampleVariant = pos.products.first.variants.first;
      final beforeStock = sampleVariant.stockFloor1;
      final opnameRes = await pos.submitStockOpnameBatch(
        floor: 'Lantai 1',
        actualStockByVariantId: {sampleVariant.id: beforeStock + 2},
        note: 'Cek rak baju shift pagi',
      );
      expect(opnameRes.checkedCount, 1);
      expect(opnameRes.adjustedCount, 1);
      expect(sampleVariant.stockFloor1, beforeStock + 2);
      expect(pos.mutations.first.mutationType, 'Stok Opname');
      expect(pos.mutations.first.actorName, 'Alya Putri');

      // Logout & login as Manager
      await pos.logout();
      expect(pos.isLoggedIn, isFalse);
      expect(
        await pos.loginWithCredentials(
          usernameOrName: 'manager@lyandco.id',
          password: 'manager123',
        ),
        isNull,
      );
      expect(pos.currentRole, StaffRoles.manager);
      expect(pos.canViewProfitLoss, isTrue);
      expect(pos.canAccessMenu(AppMenu.vouchers), isTrue);
      expect(pos.canManageUsers, isTrue);
      expect(pos.canManageStoreSettings, isFalse);
      // Manager cannot create Admin, but CAN create Kasir
      expect(pos.canAssignRole(StaffRoles.admin), isFalse);
      expect(pos.canAssignRole(StaffRoles.kasir), isTrue);

      // Logout & login as Admin -> customize Kasir role permission
      await pos.logout();
      expect(
        await pos.loginWithCredentials(
          usernameOrName: 'admin@lyandco.id',
          password: 'admin123',
        ),
        isNull,
      );
      expect(pos.currentRole, StaffRoles.admin);
      expect(pos.canManageStoreSettings, isTrue);
      await pos.updateRolePermission(
        StaffRoles.kasir,
        (c) => c.canManageVouchers = true,
      );
      expect(pos.permissionsForRole(StaffRoles.kasir).canManageVouchers, isTrue);
      await pos.resetRolePermissionsToDefault();
      expect(
          pos.permissionsForRole(StaffRoles.kasir).canManageVouchers, isFalse);

      // Verify Produk Baru & Penambahan Stok (Restock) history recording
      final created = await pos.createProductWithMatrix(
        sku: 'LY-FSH-999',
        name: 'Camille Silk Gown',
        category: 'Fashion',
        price: 980000,
        costPrice: 490000,
        colors: [
          {'name': 'Champagne', 'hex': '#DEC9A6'}
        ],
        sizes: ['S', 'M'],
        initialFloor1: 2,
        initialFloor2: 1,
      );
      expect(pos.newProductHistory.first.productName, 'Camille Silk Gown');
      expect(pos.newProductHistory.first.mutationType, 'Produk Baru');
      expect(pos.newProductHistory.first.qtyChange, 6);
      expect(pos.newProductHistory.first.actorName, 'Admin Ly & Co.');

      await pos.applyVariantStockMatrix(
        product: created,
        floor: 'Lantai 1',
        additionsByVariantId: {created.variants.first.id: 3},
        note: 'Restock dari supplier',
      );
      expect(pos.restockHistory.first.productName, 'Camille Silk Gown');
      expect(pos.restockHistory.first.mutationType, 'Stok Masuk');
      expect(pos.restockHistory.first.qtyChange, 3);
      expect(pos.incomingProductHistory.length, greaterThanOrEqualTo(2));

      // Verify DatePeriodSelection inclusive matching (today, 7d, custom)
      final refNow = DateTime(2026, 12, 8, 15, 0);
      const todaySel = DatePeriodSelection(preset: DatePeriodPreset.today);
      expect(todaySel.matches(DateTime(2026, 12, 8, 0, 1), refNow), isTrue);
      expect(todaySel.matches(DateTime(2026, 12, 7, 23, 59), refNow), isFalse);

      const weekSel = DatePeriodSelection(preset: DatePeriodPreset.last7Days);
      expect(weekSel.matches(DateTime(2026, 12, 2, 10, 0), refNow), isTrue);
      expect(weekSel.matches(DateTime(2026, 12, 1, 23, 59), refNow), isFalse);

      final customSel = DatePeriodSelection(
        preset: DatePeriodPreset.custom,
        customRange: DateTimeRange(
          start: DateTime(2026, 12, 1),
          end: DateTime(2026, 12, 5),
        ),
      );
      expect(customSel.matches(DateTime(2026, 12, 5, 22, 0), refNow), isTrue);
      expect(customSel.matches(DateTime(2026, 12, 6, 8, 0), refNow), isFalse);
    });
  });

  group('Responsive UI smoke tests (Mobile, Tablet Portrait, Tablet Landscape)',
      () {
    Future<void> pumpAtSize(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = LocalDatabaseService(disabled: true);
      final pos = _createTestProvider(localDb: db);
      addTearDown(pos.dispose);

      await tester.pumpWidget(LyAndCoApp(provider: pos));
      await tester.pumpAndSettle();

      for (final menu in AppMenu.values) {
        pos.setMenu(menu);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }

    testWidgets('renders all 9 screens cleanly on Mobile (390x844)',
        (tester) async {
      await pumpAtSize(tester, const Size(390, 844));
    });

    testWidgets('renders all 9 screens cleanly on Tablet Portrait (768x1024)',
        (tester) async {
      await pumpAtSize(tester, const Size(768, 1024));
    });

    testWidgets('renders all 9 screens cleanly on Tablet Landscape (1200x800)',
        (tester) async {
      await pumpAtSize(tester, const Size(1200, 800));
    });

    testWidgets(
        'opens VariantPicker, StockMatrix, CartSheet & Settings tabs on Mobile without overflow',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = LocalDatabaseService(disabled: true);
      final pos = _createTestProvider(localDb: db);
      addTearDown(pos.dispose);

      await tester.pumpWidget(LyAndCoApp(provider: pos));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Stok'));
      await tester.pumpAndSettle();
      expect(find.text('Matriks Stok Varian (Warna × Ukuran)'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      await tester.tap(find.text(pos.products.first.name).first);
      await tester.pumpAndSettle();
      expect(find.text('1. Pilih Warna'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Keranjang Kasir'));
      await tester.pumpAndSettle();
      expect(find.text('Proses Pembayaran'), findsOneWidget);
      Navigator.of(tester.element(find.text('Proses Pembayaran'))).pop();
      await tester.pumpAndSettle();

      // Switch to Settings and verify all 3 tabs render cleanly on Mobile
      pos.setMenu(AppMenu.settings);
      await tester.pumpAndSettle();
      await tester.tap(find.text('DB & Storage'));
      await tester.pumpAndSettle();
      expect(find.text('Penyimpanan Database PostgreSQL'), findsOneWidget);
      await tester.tap(find.text('Toko'));
      await tester.pumpAndSettle();
      expect(find.text('Identitas Butik, Laporan Kasir & Struk'), findsOneWidget);

      // Switch to Finance -> Review Keuangan (P&L) & test period filter chips on Mobile
      pos.setMenu(AppMenu.finance);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Laba Rugi P&L'));
      await tester.pumpAndSettle();
      expect(find.text('Filter Periode Tanggal Review Keuangan'), findsOneWidget);
      await tester.tap(find.text('7 Hari'));
      await tester.pumpAndSettle();
      expect(find.textContaining('7 Hari Terakhir'), findsWidgets);

      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'LoginScreen renders cleanly on Mobile & Tablet Landscape and logs in Kasir with Stock Opname access',
        (tester) async {
      // 1. Test Tablet Landscape LoginScreen
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = LocalDatabaseService(disabled: true);
      final pos = _createTestProvider(localDb: db, autoLoginAsAdmin: false);
      addTearDown(pos.dispose);

      await tester.pumpWidget(LyAndCoApp(provider: pos));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('login-submit-btn')), findsOneWidget);
      expect(find.text('KOLEKSI BEST SELLER'), findsOneWidget);

      // 2. Switch to Mobile viewport & login directly via Username & Password as Kasir
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const Key('login-username-field')), 'alya@lyandco.id');
      await tester.enterText(
          find.byKey(const Key('login-password-field')), 'alya123');
      await tester.ensureVisible(find.byKey(const Key('login-submit-btn')));
      await tester.tap(find.byKey(const Key('login-submit-btn')));
      await tester.pumpAndSettle();

      expect(pos.isLoggedIn, isTrue);
      expect(pos.currentRole, StaffRoles.kasir);

      // Kasir opens Stock screen & Cek & Opname Stok dialog
      pos.setMenu(AppMenu.stock);
      await tester.pumpAndSettle();
      expect(find.text('Cek & Opname Stok'), findsOneWidget);
      await tester.tap(find.text('Cek & Opname Stok'));
      await tester.pumpAndSettle();
      expect(find.text('Cek & Stock Opname Fisik (Baju, Tas, Sepatu)'),
          findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // Scroll down to History Penambahan Stok, Produk Masuk & Mutasi on Mobile
      await tester.scrollUntilVisible(
        find.text('History Penambahan Stok, Produk Masuk & Mutasi'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('History Penambahan Stok, Produk Masuk & Mutasi'),
          findsOneWidget);

      // Switch to Catalog -> History Produk Masuk tab on Mobile without overflow
      pos.setMenu(AppMenu.catalog);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('History Masuk'));
      await tester.pumpAndSettle();
      expect(find.text('RINGKASAN PENAMBAHAN & PRODUK MASUK'), findsOneWidget);

      expect(tester.takeException(), isNull);
    });
  });

  group('12-Item Boutique Revision Suite', () {
    test(
        'Item 1 & 12: Restock Receipt (supplier/resi), Defect Return 4-stage supervision + auto-restock, and Stock Opname Audit approval',
        () async {
      final db = LocalDatabaseService(inMemory: true);
      final pos = _createTestProvider(localDb: db);
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      final prod = pos.products.first;
      final variant = prod.variants.first;
      final startF1 = variant.stockFloor1;

      // Item 1a: Restock with Tanggal, Supplier & No. Resi
      await pos.applyVariantStockMatrix(
        product: prod,
        floor: 'Lantai 1',
        additionsByVariantId: {variant.id: 5},
        receiptDate: DateTime(2026, 12, 10),
        supplierName: 'Atelier Nusantara Jakarta',
        trackingNo: 'SJ-2026-8891',
        note: 'Batch Restock Desember',
      );
      expect(variant.stockFloor1, startF1 + 5);
      expect(pos.restockReceipts.length, 1);
      expect(pos.restockReceipts.first.supplierName, 'Atelier Nusantara Jakarta');
      expect(pos.restockReceipts.first.trackingNo, 'SJ-2026-8891');
      expect(pos.restockReceipts.first.totalQty, 5);

      // Item 1b: Report Defect Return -> deducts stock, tracks 4 stages, auto-restocks when Diterima Kembali
      final stockBeforeDefect = variant.stockFloor1;
      final defectErr = await pos.reportDefectReturn(
        product: prod,
        variant: variant,
        floor: 'Lantai 1',
        qty: 2,
        supplierName: 'Atelier Nusantara Jakarta',
        trackingNoOut: '',
        defectReason: 'Jahitan kerah lepas',
      );
      expect(defectErr, isNull);
      expect(pos.defectReturns.length, 1);
      expect(variant.stockFloor1, stockBeforeDefect - 2);
      expect(pos.defectReturns.first.status, 'Dilaporkan');

      await pos.updateDefectReturnStatus(
        id: pos.defectReturns.first.id,
        newStatus: 'Dikirim ke Supplier',
        trackingNoOut: 'RET-2026-01',
        resolutionNote: 'Dikirim via JNE',
      );
      expect(pos.defectReturns.first.status, 'Dikirim ke Supplier');

      await pos.updateDefectReturnStatus(
        id: pos.defectReturns.first.id,
        newStatus: 'Diterima Kembali',
        trackingNoIn: 'RESI-GANTI-991',
        resolutionNote: 'Barang pengganti lolos QC',
      );
      expect(pos.defectReturns.first.status, 'Diterima Kembali');
      expect(pos.defectReturns.first.trackingNoIn, 'RESI-GANTI-991');
      expect(variant.stockFloor1, stockBeforeDefect); // auto-restocked!

      // Item 12: Stock Opname Audit History + Owner/Supervisor Approval
      await pos.submitStockOpnameBatch(
        floor: 'Lantai 1',
        actualStockByVariantId: {variant.id: variant.stockFloor1 - 1},
        categoryFilter: 'Fashion',
        note: 'Opname berkala rak depan',
      );
      expect(pos.stockOpnameAudits.length, 1);
      final audit = pos.stockOpnameAudits.first;
      expect(audit.discrepancyCount, 1);
      expect(audit.auditStatus, 'Menunggu Audit');

      final approveErr = await pos.approveStockOpnameAudit(
        auditId: audit.id,
        auditNote: 'Diverifikasi Owner',
      );
      expect(approveErr, isNull);
      expect(pos.stockOpnameAudits.first.auditStatus, 'Disetujui');
      expect(pos.stockOpnameAudits.first.auditedBy, isNotNull);
    });

    test(
        'Item 2, 5, 6, 7, 8, 9, 10 & 11: Product Discount P&L, Split Payment, Return Audit, Member Tier/Delete, Voucher Edit/Delete, Login Cache & Printer Bytes',
        () async {
      final db = LocalDatabaseService(inMemory: true);
      final pos = _createTestProvider(localDb: db);
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      // Item 2: Set Product Hangtag Discount (Harga Awal -> Harga Diskon) & check Cart/P&L correlation
      final prod = pos.products.first;
      final originalPrice = prod.price;
      final discountedPrice = originalPrice - 150000;
      await pos.updateProductPricing(
        productId: prod.id,
        price: originalPrice,
        discountPrice: discountedPrice,
        costPrice: prod.costPrice,
      );
      final updatedProd = pos.products.firstWhere((p) => p.id == prod.id);
      expect(updatedProd.hasDiscount, isTrue);
      expect(updatedProd.effectivePrice, discountedPrice);
      expect(updatedProd.productDiscountAmount, 150000);

      final variant =
          updatedProd.variants.firstWhere((v) => v.stockFloor1 >= 2);
      expect(pos.addToCart(updatedProd, variant, qty: 2), isNull);
      expect(pos.cartGrossSubtotal, originalPrice * 2);
      expect(pos.cartProductDiscount, 300000);
      expect(pos.cartSubtotal, discountedPrice * 2);

      // Item 8: Split Payment checkout (separuh Tunai + separuh QRIS)
      final grand = pos.grandTotal;
      final halfCash = (grand / 2).roundToDouble();
      final halfQris = grand - halfCash;
      final tx = await pos.checkout(
        paymentMethod: 'Split (Tunai + QRIS)',
        cashReceived: grand,
        paymentSplits: [
          PaymentSplit(method: 'Tunai', amount: halfCash),
          PaymentSplit(method: 'QRIS', amount: halfQris),
        ],
      );
      expect(tx.isSplitPayment, isTrue);
      expect(tx.productDiscount, 300000);
      expect(tx.totalDiscount, greaterThanOrEqualTo(300000));
      expect(tx.paymentBreakdown['Tunai'], halfCash);
      expect(tx.paymentBreakdown['QRIS'], halfQris);

      // Item 5: Per-user PIN Retur + Historical Return Audit (Kasir & Supervisor)
      final dewi = pos.staffUsers.firstWhere((u) => u.name.contains('Dewi'));
      expect(
        await pos.returnOrVoidTransaction(
          tx.id,
          'Retur',
          dewi.pinCode,
          reason: 'Tukar ukuran M ke L',
        ),
        isTrue,
      );
      expect(tx.status, 'Retur');
      expect(tx.returnSupervisorName, dewi.name);
      expect(tx.returnReason, 'Tukar ukuran M ke L');
      expect(tx.returnedAt, isNotNull);

      // Item 6: Member tier upgrade/downgrade & delete
      final mem = pos.members.first;
      expect(
        await pos.updateMember(
          id: mem.id,
          name: mem.name,
          phone: mem.phone,
          tier: 'Gold VIP',
          discountPercent: 10,
        ),
        isNull,
      );
      expect(pos.members.firstWhere((m) => m.id == mem.id).tier, 'Gold VIP');
      final beforeMemCount = pos.members.length;
      expect(await pos.deleteMember(mem.id), isNull);
      expect(pos.members.length, beforeMemCount - 1);

      // Item 7: Voucher edit code/discount & delete
      final vch = pos.vouchers.first;
      expect(
        await pos.updateVoucher(
          id: vch.id,
          code: 'LYCOSALE25',
          title: 'Flash Sale 25%',
          discountType: 'percent',
          discountValue: 25,
          minPurchase: 200000,
        ),
        isNull,
      );
      expect(pos.vouchers.firstWhere((v) => v.id == vch.id).code, 'LYCOSALE25');
      final beforeVchCount = pos.vouchers.length;
      expect(await pos.deleteVoucher(vch.id), isNull);
      expect(pos.vouchers.length, beforeVchCount - 1);

      // Item 4: Device Login Cache auto-restores session across app restart & stops after logout
      await pos.logout();
      expect(pos.isLoggedIn, isFalse);
      final loginErr = await pos.loginWithCredentials(
        usernameOrName: 'alya@lyandco.id',
        password: 'alya123',
        shift: 'Shift Pagi (10.00 - 16.00)',
        saveToDeviceCache: true,
      );
      expect(loginErr, isNull);
      expect(pos.cachedLastLoginUsername, 'alya@lyandco.id');
      expect(pos.cachedLastLoginShift, 'Shift Pagi (10.00 - 16.00)');

      // Simulate app restart with the same local DB: should auto-login without re-entering password!
      final restartedPos = _createTestProvider(
        localDb: db,
        autoLoad: false,
        autoLoginAsAdmin: false,
      );
      addTearDown(restartedPos.dispose);
      await restartedPos.loadInitialData();
      expect(restartedPos.isLoggedIn, isTrue);
      expect(restartedPos.currentUser?.username, 'alya@lyandco.id');
      expect(restartedPos.activeShift, 'Shift Pagi (10.00 - 16.00)');

      // After explicit logout, app restart should land on LoginScreen (but keep last username cached)
      await restartedPos.logout();
      final afterLogoutPos = _createTestProvider(
        localDb: db,
        autoLoad: false,
        autoLoginAsAdmin: false,
      );
      addTearDown(afterLogoutPos.dispose);
      await afterLogoutPos.loadInitialData();
      expect(afterLogoutPos.isLoggedIn, isFalse);
      expect(afterLogoutPos.cachedLastLoginUsername, 'alya@lyandco.id');

      await pos.clearLoginCache();
      expect(pos.cachedLastLoginUsername, isNull);

      // Item 9, 10 & 11: Receipt CS Contact + ESC/POS & Thermal PDF + 2-Price Hangtag PDF bytes
      final escReceipt = PrinterService.buildReceiptEscPosBytes(
        tx,
        pos.settings,
      );
      final escReceiptText = utf8.decode(escReceipt, allowMalformed: true);
      expect(escReceiptText, contains(pos.settings.csContact));
      expect(escReceiptText, contains('Split'));

      final receiptPdf = await PrinterService.buildReceiptThermalPdfBytes(
        tx,
        pos.settings,
        paperWidthMm: 80,
      );
      expect(receiptPdf.length, greaterThan(1000));

      final hangtagPdf = await PrinterService.buildHangtagPdfBytes(
        updatedProd,
        pos.settings,
      );
      expect(hangtagPdf.length, greaterThan(1000));
    });

    testWidgets(
        'Item 3: Responsive layout & icons render cleanly in Phone Landscape (844x390) & Compact Tablet Landscape (1024x600)',
        (tester) async {
      final db = LocalDatabaseService(disabled: true);
      final pos = _createTestProvider(localDb: db, autoLoginAsAdmin: true);
      addTearDown(() {
        pos.dispose();
        tester.view.reset();
      });

      // 1. Phone Landscape (844 x 390)
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(LyAndCoApp(provider: pos));
      await tester.pumpAndSettle();
      expect(find.text('Keranjang Kasir'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Navigate Stock tabs & Stock Opname menu in Phone Landscape
      pos.setMenu(AppMenu.stock);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Transfer Lantai (0)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retur Cacat (0)'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Monitoring PO (0)'));
      await tester.tap(find.text('Monitoring PO (0)'));
      await tester.pumpAndSettle();
      pos.setMenu(AppMenu.stockOpname);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 2. Compact Tablet Landscape (1024 x 600) -> 3-column POS
      tester.view.physicalSize = const Size(1024, 600);
      await tester.pumpAndSettle();
      pos.setMenu(AppMenu.pos);
      await tester.pumpAndSettle();
      expect(find.text('Proses Pembayaran'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'POS at 1024x600');

      // Check Catalog, StockOpname, Members, Vouchers, Transactions, Settings in Compact Tablet Landscape
      for (final menu in [
        AppMenu.catalog,
        AppMenu.stockOpname,
        AppMenu.members,
        AppMenu.vouchers,
        AppMenu.transactions,
        AppMenu.settings,
      ]) {
        pos.setMenu(menu);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$menu at 1024x600');
      }
    });
  });

  group('Sesi 2 Inventory & Monitoring Suite', () {
    test(
        'Item 1, 2, 3, 4 & 5: Historical Floor Transfer (User/Item/Qty/Reason), Sup-Owner PO Restock Monitoring + Auto-Restock, Relational Excel Export, & Catalog Search Modes (Prefix/Middle/Suffix/SKU)',
        () async {
      final db = LocalDatabaseService(inMemory: true);
      final pos = _createTestProvider(localDb: db, autoLoginAsAdmin: true);
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      final prod = pos.products.first; // Aurelia Pleated Midi Dress (LY-DRS-001)
      final variant = prod.variants.firstWhere((v) => v.stockFloor1 >= 2);
      final beforeF1 = variant.stockFloor1;
      final beforeF2 = variant.stockFloor2;

      // Sesi 2 Item 1: Transfer Lantai mencatat Nama Pengguna, Item, Qty, Reason
      final trErr = await pos.transferVariantStock(
        product: prod,
        variant: variant,
        fromFloor: 'Lantai 1',
        toFloor: 'Lantai 2',
        qty: 2,
        note: 'Display VIP Lantai 2 habis',
      );
      expect(trErr, isNull);
      expect(variant.stockFloor1, beforeF1 - 2);
      expect(variant.stockFloor2, beforeF2 + 2);
      expect(pos.floorTransfers.length, 1);
      final tr = pos.floorTransfers.first;
      expect(tr.userName, 'Admin Ly & Co.');
      expect(tr.productName, prod.name);
      expect(tr.qty, 2);
      expect(tr.reason, 'Display VIP Lantai 2 habis');

      // Sesi 2 Item 2: Monitoring Pemesanan / Restock khusus Supervisor-Owner + auto-restock saat Diterima
      expect(pos.canMonitorRestockOrders, isTrue);
      expect(pos.canExportInventoryExcel, isTrue);
      expect(pos.lowStockRestockSuggestions, isNotEmpty);

      final poErr = await pos.createRestockOrder(
        product: prod,
        variant: variant,
        targetFloor: 'Lantai 1',
        supplierName: 'Atelier Nusantara',
        orderedQty: 5,
        trackingNo: 'PO-SUP-01',
        note: 'Prioritas restock weekend',
      );
      expect(poErr, isNull);
      expect(pos.restockOrders.length, 1);
      final po = pos.restockOrders.first;
      expect(po.status, 'Dipesan');

      final f1BeforeReceive = variant.stockFloor1;
      final updErr = await pos.updateRestockOrderStatus(
        orderId: po.id,
        newStatus: 'Diterima',
        receivedQty: 5,
        trackingNo: 'RESI-JNE-551',
      );
      expect(updErr, isNull);
      expect(po.status, 'Diterima');
      expect(po.receivedQty, 5);
      expect(variant.stockFloor1, f1BeforeReceive + 5);
      expect(pos.restockReceipts.length, 1);

      // Pastikan Kasir TIDAK bisa mengakses Monitoring Pemesanan Restock maupun Ekspor Excel Inventory
      await pos.logout();
      expect(
        await pos.loginWithCredentials(
          usernameOrName: 'alya@lyandco.id',
          password: 'alya123',
        ),
        isNull,
      );
      expect(pos.canMonitorRestockOrders, isFalse);
      expect(pos.canExportInventoryExcel, isFalse);
      expect(
        await pos.createRestockOrder(
          product: prod,
          variant: variant,
          targetFloor: 'Lantai 1',
          supplierName: 'Blocked',
          orderedQty: 3,
        ),
        isNotNull,
      );

      // Sesi 2 Item 3: Ekspor Excel Relasional Stok & Katalog Inventory (5 sheet, valid ZIP/XLSX)
      final xlsxBytes = ReportExportService.buildInventoryExcelBytes(
        settings: pos.settings,
        exportedBy: 'Admin Ly & Co.',
        exportedRole: StaffRoles.admin,
        products: pos.products,
        restockReceipts: pos.restockReceipts,
        restockOrders: pos.restockOrders,
        floorTransfers: pos.floorTransfers,
        stockOpnameAudits: pos.stockOpnameAudits,
      );
      expect(xlsxBytes.length, greaterThan(2000));
      // Valid XLSX header ('PK')
      expect(xlsxBytes[0], 0x50);
      expect(xlsxBytes[1], 0x4B);

      // Sesi 2 Item 4: Mode Pencarian Katalog (Depan / Tengah / Akhir / Kode SKU)
      expect(CatalogSearchMode.prefix.matches(prod, 'Aurelia'), isTrue);
      expect(CatalogSearchMode.prefix.matches(prod, 'Dress'), isFalse);
      expect(CatalogSearchMode.middle.matches(prod, 'Pleated'), isTrue);
      expect(CatalogSearchMode.middle.matches(prod, 'Aurelia'), isFalse);
      expect(CatalogSearchMode.suffix.matches(prod, 'Dress'), isTrue);
      expect(CatalogSearchMode.suffix.matches(prod, 'Aurelia'), isFalse);
      expect(CatalogSearchMode.sku.matches(prod, prod.sku), isTrue);
      expect(
        CatalogSearchMode.sku.matches(prod, variant.skuVariant ?? prod.sku),
        isTrue,
      );

      // Sesi 2 Item 5: 3 Menu Inventaris terpisah tersedia (catalog, stock, stockOpname)
      expect(AppMenu.values.contains(AppMenu.catalog), isTrue);
      expect(AppMenu.values.contains(AppMenu.stock), isTrue);
      expect(AppMenu.values.contains(AppMenu.stockOpname), isTrue);
    });

    testWidgets(
        'Riwayat & Retur search supports No. INV, Nama Barang, Nominal (exact/Rp/range) & Semua',
        (tester) async {
      final db = LocalDatabaseService(disabled: true);
      final pos = _createTestProvider(localDb: db, autoLoginAsAdmin: true);
      addTearDown(() {
        pos.dispose();
        tester.view.reset();
      });

      final txs = pos.transactions;
      expect(txs.length, greaterThanOrEqualTo(3));
      final txBlazer = txs.firstWhere((t) => t.invoiceNo == 'INV-261208-001');
      final txDressBag = txs.firstWhere((t) => t.invoiceNo == 'INV-261208-002');

      // Unit checks for all 4 TransactionSearchMode variants
      expect(
          TransactionSearchMode.invoice.matches(txBlazer, '#INV-261208-001'),
          isTrue);
      expect(TransactionSearchMode.invoice.matches(txDressBag, '001'), isFalse);

      expect(TransactionSearchMode.itemName.matches(txBlazer, 'Linen Blazer'),
          isTrue);
      expect(TransactionSearchMode.itemName.matches(txBlazer, 'Top-Handle Bag'),
          isFalse);

      expect(
          TransactionSearchMode.amount.matches(txBlazer, 'Rp 890.000'), isTrue);
      expect(TransactionSearchMode.amount.matches(txBlazer, '800000-1000000'),
          isTrue);
      expect(TransactionSearchMode.amount.matches(txDressBag, '>1500000'),
          isTrue);
      expect(TransactionSearchMode.amount.matches(txBlazer, '>1500000'),
          isFalse);

      // Widget interaction test on TransactionsScreen
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(LyAndCoApp(provider: pos));
      await tester.pumpAndSettle();
      pos.setMenu(AppMenu.transactions);
      await tester.pumpAndSettle();

      // Search by No. INV
      await tester.tap(find.text('No. INV'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '261208-002');
      await tester.pumpAndSettle();
      expect(find.textContaining('#INV-261208-002'), findsOneWidget);
      expect(find.textContaining('#INV-261208-001'), findsNothing);

      // Search by Nama Barang
      await tester.tap(find.text('Nama Barang'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Slingback Heels');
      await tester.pumpAndSettle();
      expect(find.textContaining('#INV-261208-003'), findsOneWidget);
      expect(find.textContaining('#INV-261208-001'), findsNothing);

      // Search by Nominal Transaksi (format titik ribuan)
      await tester.tap(find.text('Nominal'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '890.000');
      await tester.pumpAndSettle();
      expect(find.textContaining('#INV-261208-001'), findsOneWidget);
      expect(find.textContaining('#INV-261208-002'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
