import 'dart:convert';
import 'dart:math';

import 'package:excel/excel.dart' as xl;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ly_and_co_pos/main.dart';
import 'package:ly_and_co_pos/models/models.dart';
import 'package:ly_and_co_pos/providers/pos_provider.dart';
import 'package:ly_and_co_pos/services/connectivity_service.dart';
import 'package:ly_and_co_pos/services/local_database_service.dart';
import 'package:ly_and_co_pos/services/printer_service.dart';
import 'package:ly_and_co_pos/services/report_export_service.dart';
import 'package:ly_and_co_pos/services/supabase_service.dart';
import 'package:ly_and_co_pos/theme/app_theme.dart';

/// Fake cloud server untuk menguji Auto-Sync FIFO & integritas relasi selama 30 hari operasional
class _MonthlyCloudFake extends SupabaseService {
  final List<SyncQueueItem> pushed = [];
  final Set<String> syncedProductIds = {};
  int transientFailureCount = 0;

  _MonthlyCloudFake() : super(supabaseInitialized: true);

  @override
  bool get isLive => true;

  @override
  Future<String?> pushQueueItem(SyncQueueItem item) async {
    if (transientFailureCount > 0) {
      transientFailureCount--;
      throw Exception('Simulated 503 transient network blip');
    }
    if (item.entityTable == 'products') {
      syncedProductIds.add(item.entityId);
    }
    pushed.add(item);
    return null;
  }

  @override
  Future<List<Product>> fetchProducts({DateTime? since}) async =>
      since == null ? seedProducts() : [];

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
      StorageStats(fileCount: 24, totalBytes: 3 * 1024 * 1024);
}

/// Pecah nominal uang tunai menjadi kombinasi pecahan standar agar Opname Kas realistis
Map<int, int> _buildCashDenominations(double targetAmount) {
  final result = <int, int>{
    for (final d in DailyClosingReport.standardDenominations) d: 0,
  };
  int remaining = targetAmount.round();
  for (final d in DailyClosingReport.standardDenominations) {
    if (remaining >= d) {
      final count = remaining ~/ d;
      result[d] = count;
      remaining -= count * d;
    }
  }
  return result;
}

void main() {
  group('Simulasi Operasional Toko 1 Bulan Penuh (30 Hari x 25 Pelanggan = 750 Transaksi)', () {
    late LocalDatabaseService db;
    late ConnectivityService connectivity;
    late _MonthlyCloudFake cloud;
    late PosProvider pos;

    test('Full 30-Day Boutique Operations, Audit Keuangan, Offline-Sync & Exports',
        () async {
      final sw = Stopwatch()..start();
      final rng = Random(20261214); // Deterministik agar hasil audit konsisten

      db = LocalDatabaseService(inMemory: true);
      connectivity = ConnectivityService(mockMode: true, initialOnline: true);
      cloud = _MonthlyCloudFake();
      pos = PosProvider(
        supabaseInitialized: false,
        autoLoad: false,
        autoLoginAsAdmin: false,
        localDatabase: db,
        connectivityService: connectivity,
        supabaseService: cloud,
      );
      addTearDown(() async {
        pos.dispose();
        await db.close();
      });

      // Bersihkan seed transaksi/pengeluaran bawaan agar hitungan 30 hari murni hasil simulasi
      pos.transactions.clear();
      pos.expenses.clear();
      pos.dailyClosings.clear();
      pos.mutations.clear();
      pos.restockReceipts.clear();
      pos.defectReturns.clear();
      pos.floorTransfers.clear();
      pos.restockOrders.clear();
      pos.stockOpnameAudits.clear();

      // =======================================================================
      // FASE 0: PERSIAPAN TOKO (LOGIN, STAFF, PENGATURAN, SKU BARU, MEMBER, VOUCHER)
      // =======================================================================
      // 1. Uji Login salah password ditolak, lalu login Admin berhasil & cache tersimpan
      final badLogin = await pos.loginWithCredentials(
        usernameOrName: 'admin@lyandco.id',
        password: 'wrongpassword',
      );
      expect(badLogin, isNotNull);
      expect(pos.isLoggedIn, isFalse);

      final okLogin = await pos.loginWithCredentials(
        usernameOrName: 'admin@lyandco.id',
        password: 'admin123',
        shift: 'Full Day (10.00 - 21.00)',
      );
      expect(okLogin, isNull);
      expect(pos.isLoggedIn, isTrue);
      expect(pos.currentRole, StaffRoles.admin);

      // 2. Uji Tambah User Kasir baru + update pengaturan toko & printer BT/Wi-Fi
      final addStaffErr = await pos.addStaffUser(
        name: 'Salsa Kirana',
        username: 'salsa@lyandco.id',
        password: 'salsa123',
        pinCode: '3333',
        role: StaffRoles.kasir,
        floorAssignment: 'Lantai 1',
        phone: '0812-3344-5566',
      );
      expect(addStaffErr, isNull);
      expect(pos.staffUsers.any((u) => u.username == 'salsa@lyandco.id'), isTrue);

      await pos.updateSettings(
        StoreSettings(
          storeName: 'Ly & Co.',
          tagline: 'FASHION • BAGS • SHOES',
          address: 'Jl. Kemang Raya No. 48, Jakarta Selatan',
          phone: '0812-8800-2026',
          instagram: '@lyandco.official',
          csContact: 'WA CS: 0812-8800-2026 (09.00 - 21.00)',
          taxRate: 11.0,
        ),
      );
      await pos.updatePrinterConfig(
        PrinterConfig(
          connectionType: 'wifi',
          wifiIp: '192.168.1.108',
          wifiPort: 9100,
          paperWidthMm: 80,
        ),
      );

      // 3. Tambah 2 Produk SKU Baru (Stock Barang SKU Baru) + atur Diskon 2-Harga Hangtag
      final newDress = await pos.createProductWithMatrix(
        sku: 'LY-DRS-009',
        name: 'Celestine Satin Evening Gown',
        category: 'Fashion',
        price: 1150000,
        discountPrice: 950000,
        costPrice: 540000,
        badge: 'New Arrival',
        colors: [
          {'name': 'Champagne', 'hex': '#D8C3A5'},
          {'name': 'Espresso', 'hex': '#3A2A20'},
        ],
        sizes: ['S', 'M', 'L'],
        initialFloor1: 8,
        initialFloor2: 6,
      );
      expect(newDress.hasDiscount, isTrue);

      final newBag = await pos.createProductWithMatrix(
        sku: 'LY-BAG-010',
        name: 'Valerie Mini Crossbody Tote',
        category: 'Bags',
        price: 980000,
        costPrice: 480000,
        badge: 'Best Seller',
        colors: [
          {'name': 'Warm Oat', 'hex': '#DFD3C3'},
          {'name': 'Dusty Rose', 'hex': '#C9A9A6'},
        ],
        sizes: ['All Size'],
        initialFloor1: 10,
        initialFloor2: 8,
      );
      expect(pos.products.length, greaterThanOrEqualTo(10));

      // Terapkan diskon 2-harga pada 2 produk katalog awal juga
      await pos.updateProductPricing(
        productId: pos.products[0].id,
        price: pos.products[0].price,
        discountPrice: 650000,
        costPrice: pos.products[0].costPrice,
      );
      await pos.updateProductPricing(
        productId: pos.products[1].id,
        price: pos.products[1].price,
        discountPrice: 780000,
        costPrice: pos.products[1].costPrice,
      );

      // Uji 5 Mode Pencarian Katalog (Semua, Depan, Tengah, Akhir, Kode SKU)
      expect(CatalogSearchMode.all.matches(newDress, 'Satin'), isTrue);
      expect(CatalogSearchMode.prefix.matches(newDress, 'Celestine'), isTrue);
      expect(CatalogSearchMode.prefix.matches(newDress, 'Gown'), isFalse);
      expect(CatalogSearchMode.middle.matches(newDress, 'Evening'), isTrue);
      expect(CatalogSearchMode.suffix.matches(newDress, 'Gown'), isTrue);
      expect(CatalogSearchMode.sku.matches(newDress, 'LY-DRS-009'), isTrue);

      // 4. Kelola Member VIP: tambah member baru, naikkan & turunkan tier, edit & hapus member uji
      expect(
        await pos.addMember(
          name: 'Bella Kartika',
          phone: '0813-5500-9911',
          email: 'bella@mail.id',
          tier: 'Classic',
          preferences: 'Dress pastel ukuran M',
        ),
        isNull,
      );
      expect(
        await pos.addMember(
          name: 'Temp Member Test',
          phone: '0819-0000-1111',
          tier: 'Classic',
        ),
        isNull,
      );
      final bella = pos.members.firstWhere((m) => m.name == 'Bella Kartika');
      final tempMember =
          pos.members.firstWhere((m) => m.name == 'Temp Member Test');
      // Upgrade Classic -> Gold VIP (10%)
      expect(
        await pos.updateMember(
          id: bella.id,
          name: bella.name,
          phone: bella.phone,
          email: bella.email,
          tier: 'Gold VIP',
          discountPercent: 10,
          preferences: bella.preferences,
        ),
        isNull,
      );
      expect(
        pos.members.firstWhere((m) => m.id == bella.id).tier,
        'Gold VIP',
      );
      expect(await pos.deleteMember(tempMember.id), isNull);
      expect(pos.members.any((m) => m.id == tempMember.id), isFalse);

      // 5. Kelola Promo & Voucher: buat voucher bulanan, edit nilai, & hapus voucher uji
      expect(
        await pos.addVoucher(
          code: 'PAYDAY75K',
          title: 'Promo Payday Potongan 75rb',
          discountType: 'fixed',
          discountValue: 50000,
          minPurchase: 600000,
        ),
        isNull,
      );
      final paydayVoucher =
          pos.vouchers.firstWhere((v) => v.code == 'PAYDAY75K');
      expect(
        await pos.updateVoucher(
          id: paydayVoucher.id,
          code: 'PAYDAY75K',
          title: 'Promo Payday Spesial 75rb',
          discountType: 'fixed',
          discountValue: 75000,
          minPurchase: 600000,
        ),
        isNull,
      );
      expect(
        await pos.addVoucher(
          code: 'TEMPDELETE',
          title: 'Voucher Sementara',
          discountType: 'percent',
          discountValue: 5,
          minPurchase: 100000,
        ),
        isNull,
      );
      final tempVoucher =
          pos.vouchers.firstWhere((v) => v.code == 'TEMPDELETE');
      expect(await pos.deleteVoucher(tempVoucher.id), isNull);

      // =======================================================================
      // FASE 1: SIMULASI 30 HARI OPERASIONAL (25 PELANGGAN / HARI = 750 TRANSAKSI)
      // =======================================================================
      final startDate = DateTime(2026, 11, 15); // 15 Nov 2026 s/d 14 Des 2026
      const totalDays = 30;
      const customersPerDay = 25;

      int totalHoldResumed = 0;
      int totalSplitTx = 0;
      int totalSplitCashOverpayTx = 0;
      int totalReturnedTx = 0;
      int totalVoidedTx = 0;
      int totalRestockShipments = 0;
      int totalFloorTransfers = 0;
      int totalDefectReturnsCompleted = 0;
      int totalPoCreatedAndReceived = 0;
      int totalOpnamesApproved = 0;
      int offlineQueuedTxCount = 0;

      final cashiers = ['Alya Putri', 'Rina Kusuma', 'Salsa Kirana'];
      final suppliers = [
        'Atelier Nusantara Bandung',
        'Maison Silk Jakarta',
        'Luxe Leather Craft Surabaya',
        'Vogue Footwear Studio',
      ];
      final transferReasons = [
        'Display VIP Lantai 2 habis',
        'Permintaan fitting pelanggan di Lantai 1',
        'Penataan koleksi window display depan',
        'Restock rak best seller akhir pekan',
      ];

      // Pastikan seluruh produk awal punya stok sehat sebelum hari ke-1
      for (final p in pos.products) {
        final addMap = <String, int>{};
        for (final v in p.variants) {
          if (v.stockFloor1 < 12) addMap[v.id] = 12 - v.stockFloor1;
        }
        if (addMap.isNotEmpty) {
          await pos.applyVariantStockMatrix(
            product: p,
            floor: 'Lantai 1',
            additionsByVariantId: addMap,
            note: 'Stok persiapan buka bulan',
            receiptDate: startDate.subtract(const Duration(days: 1)),
            supplierName: suppliers[0],
            trackingNo: 'AWAL-BLN-${p.sku}',
          );
        }
        final addMap2 = <String, int>{};
        for (final v in p.variants) {
          if (v.stockFloor2 < 10) addMap2[v.id] = 10 - v.stockFloor2;
        }
        if (addMap2.isNotEmpty) {
          await pos.applyVariantStockMatrix(
            product: p,
            floor: 'Lantai 2',
            additionsByVariantId: addMap2,
            note: 'Stok persiapan buka bulan Lt. 2',
            receiptDate: startDate.subtract(const Duration(days: 1)),
            supplierName: suppliers[1],
            trackingNo: 'AWAL-LT2-${p.sku}',
          );
        }
      }

      for (int day = 0; day < totalDays; day++) {
        final currentDay = startDate.add(Duration(days: day));
        final dayNum = day + 1;

        // Simulasikan gangguan jaringan offline pada Hari ke-8, 15, dan 23
        final isOfflineDay = (dayNum == 8 || dayNum == 15 || dayNum == 23);
        if (isOfflineDay) {
          connectivity.setMockOnline(false);
          expect(pos.isOnline, isFalse);
        } else if (!pos.isOnline) {
          connectivity.setMockOnline(true);
          await pos.manualSync(forcePull: false);
          expect(pos.isOnline, isTrue);
        }

        // --- A. Monitoring PO Restock (tiap 3 hari oleh Supervisor/Owner) ---
        if (dayNum % 3 == 0) {
          final suggestions = pos.lowStockRestockSuggestions;
          if (suggestions.isNotEmpty) {
            final top = suggestions.first;
            final poErr = await pos.createRestockOrder(
              product: top.product,
              variant: top.variant,
              targetFloor: top.variant.stockFloor1 <= top.variant.stockFloor2
                  ? 'Lantai 1'
                  : 'Lantai 2',
              supplierName: suppliers[day % suppliers.length],
              orderedQty: top.suggestedOrderQty + 6,
              expectedDate: currentDay.add(const Duration(days: 2)),
              trackingNo: 'PO-DAY-$dayNum',
              note: 'Auto-monitoring stok kritis hari ke-$dayNum',
            );
            expect(poErr, isNull);
            final latestPo = pos.restockOrders.first;
            // Progres PO: Dipesan -> Diproses Supplier -> Dikirim -> Diterima
            expect(
              await pos.updateRestockOrderStatus(
                orderId: latestPo.id,
                newStatus: 'Diproses Supplier',
              ),
              isNull,
            );
            expect(
              await pos.updateRestockOrderStatus(
                orderId: latestPo.id,
                newStatus: 'Dikirim',
                trackingNo: 'JNE-PO-$dayNum-88',
              ),
              isNull,
            );
            expect(
              await pos.updateRestockOrderStatus(
                orderId: latestPo.id,
                newStatus: 'Diterima',
                receivedQty: latestPo.orderedQty,
              ),
              isNull,
            );
            totalPoCreatedAndReceived++;
          }
        }

        // --- B. Restock Rutin SKU Existing agar 750 pelanggan tidak kehabisan stok ---
        for (final p in pos.products) {
          final needF1 = <String, int>{};
          final needF2 = <String, int>{};
          for (final v in p.variants) {
            if (v.stockFloor1 <= 3) needF1[v.id] = 10;
            if (v.stockFloor2 <= 3) needF2[v.id] = 8;
          }
          if (needF1.isNotEmpty) {
            final added = await pos.applyVariantStockMatrix(
              product: p,
              floor: 'Lantai 1',
              additionsByVariantId: needF1,
              note: 'Restock rutin hari ke-$dayNum',
              receiptDate: currentDay.add(const Duration(hours: 9, minutes: 15)),
              supplierName: suppliers[(day + p.sku.hashCode.abs()) % suppliers.length],
              trackingNo: 'RESI-D$dayNum-${p.sku}',
            );
            expect(added, greaterThan(0));
            totalRestockShipments++;
          }
          if (needF2.isNotEmpty) {
            final added = await pos.applyVariantStockMatrix(
              product: p,
              floor: 'Lantai 2',
              additionsByVariantId: needF2,
              note: 'Restock rutin Lt. 2 hari ke-$dayNum',
              receiptDate: currentDay.add(const Duration(hours: 9, minutes: 30)),
              supplierName: suppliers[(day + 1) % suppliers.length],
              trackingNo: 'RESI2-D$dayNum-${p.sku}',
            );
            expect(added, greaterThan(0));
            totalRestockShipments++;
          }
        }

        // --- C. Transfer Lantai harian (Lantai 1 <-> Lantai 2 dengan Alasan/Reason) ---
        final trProd = pos.products[day % pos.products.length];
        final fromFloor = day.isEven ? 'Lantai 1' : 'Lantai 2';
        final toFloor = day.isEven ? 'Lantai 2' : 'Lantai 1';
        final trVar = trProd.variants
            .where((v) => v.stockForFloor(fromFloor) >= 2)
            .firstOrNull;
        if (trVar != null) {
          final trErr = await pos.transferVariantStock(
            product: trProd,
            variant: trVar,
            fromFloor: fromFloor,
            toFloor: toFloor,
            qty: 2,
            note: transferReasons[day % transferReasons.length],
          );
          expect(trErr, isNull);
          totalFloorTransfers++;
        }

        // --- D. Retur Produk Cacat 4-Tahap (tiap 5 hari) ---
        if (dayNum % 5 == 0) {
          final defProd = pos.products[(day + 2) % pos.products.length];
          final defVar = defProd.variants
              .where((v) => v.stockFloor1 >= 2)
              .firstOrNull;
          if (defVar != null) {
            final stockBeforeDefect = defVar.stockFloor1;
            final repErr = await pos.reportDefectReturn(
              product: defProd,
              variant: defVar,
              floor: 'Lantai 1',
              qty: 1,
              supplierName: suppliers[day % suppliers.length],
              trackingNoOut: 'RET-OUT-D$dayNum',
              defectReason: 'Jahitan samping kurang rapi saat QC pagi',
            );
            expect(repErr, isNull);
            expect(defVar.stockFloor1, stockBeforeDefect - 1);

            final rec = pos.defectReturns.first;
            expect(
              await pos.updateDefectReturnStatus(
                id: rec.id,
                newStatus: 'Dikirim ke Supplier',
                trackingNoOut: 'RET-OUT-D$dayNum',
              ),
              isNull,
            );
            expect(
              await pos.updateDefectReturnStatus(
                id: rec.id,
                newStatus: 'Pengganti Dikirim',
                trackingNoIn: 'RET-IN-D$dayNum',
              ),
              isNull,
            );
            expect(
              await pos.updateDefectReturnStatus(
                id: rec.id,
                newStatus: 'Diterima Kembali',
                trackingNoIn: 'RET-IN-D$dayNum',
                resolutionNote: 'Barang pengganti lolos QC sempurna',
              ),
              isNull,
            );
            expect(defVar.stockFloor1, stockBeforeDefect);
            totalDefectReturnsCompleted++;
          }
        }

        // --- E. 25 TRANSAKSI PELANGGAN HARIAN (JAM 10.00 - 20.50) ---
        final dayTransactions = <TransactionRecord>[];
        for (int cust = 0; cust < customersPerDay; cust++) {
          final txTime = currentDay.add(
            Duration(hours: 10 + (cust * 25) ~/ 60, minutes: (cust * 25) % 60),
          );
          final floor = (cust % 5 < 3) ? 'Lantai 1' : 'Lantai 2';
          pos.setFloor(floor);
          pos.setShiftConfig(
            cashier: cashiers[(day + cust) % cashiers.length],
            shift: cust < 12 ? 'Shift Pagi (10.00 - 15.30)' : 'Shift Sore (15.30 - 21.00)',
            supervisor: 'Dewi Lestari',
            openingFloat: 1000000,
          );

          // Pilih 1–3 item acak yang tersedia di lantai aktif
          final itemCount = 1 + rng.nextInt(3);
          int addedItems = 0;
          for (int k = 0; k < itemCount; k++) {
            final prod = pos.products[rng.nextInt(pos.products.length)];
            final availVariants = prod.variants
                .where((v) => v.stockForFloor(floor) >= 1)
                .toList();
            if (availVariants.isEmpty) continue;
            final variant = availVariants[rng.nextInt(availVariants.length)];
            final qty = (variant.stockForFloor(floor) >= 2 && rng.nextInt(5) == 0)
                ? 2
                : 1;
            final err = pos.addToCart(
              prod,
              variant,
              qty: qty,
              note: cust % 7 == 0 ? 'Bungkus kado pita gold' : null,
            );
            if (err == null) addedItems++;
          }
          expect(addedItems, greaterThan(0),
              reason: 'Pelanggan #${cust + 1} Hari $dayNum harus punya item di keranjang');

          // ~45% pelanggan adalah Member VIP
          if (rng.nextInt(100) < 45 && pos.members.isNotEmpty) {
            pos.selectMember(pos.members[rng.nextInt(pos.members.length)]);
          } else {
            pos.selectMember(null);
          }

          // ~30% pelanggan memakai Voucher aktif bila memenuhi minimal belanja
          if (rng.nextInt(100) < 30) {
            final activeVouchers =
                pos.vouchers.where((v) => v.isActive && pos.cartSubtotal >= v.minPurchase).toList();
            if (activeVouchers.isNotEmpty) {
              final v = activeVouchers[rng.nextInt(activeVouchers.length)];
              expect(pos.applyVoucherCode(v.code), isNull);
            }
          }

          // Setiap pelanggan ke-10 simulasikan Hold (Fitting Room) -> Resume
          if (cust == 9) {
            pos.holdCurrentCart('Fitting Room VIP D$dayNum');
            expect(pos.cart, isEmpty);
            expect(pos.heldOrders, isNotEmpty);
            pos.resumeHeldOrder(pos.heldOrders.first.id);
            expect(pos.cart, isNotEmpty);
            totalHoldResumed++;
          }

          // Pilih metode pembayaran beragam (Tunai, QRIS, Kartu EDC, Transfer Bank, Split Payment)
          final totalTagihan = pos.grandTotal;
          late TransactionRecord tx;

          final payRoll = cust % 10;
          if (payRoll == 0 || payRoll == 5) {
            // Tunai (dengan uang pas atau lebih untuk uji kembalian)
            final cashGiven = payRoll == 0
                ? ((totalTagihan / 50000).ceil() * 50000).toDouble()
                : totalTagihan;
            tx = await pos.checkout(
              paymentMethod: 'Tunai',
              cashReceived: cashGiven,
              createdAt: txTime,
            );
            expect(tx.changeAmount, closeTo(cashGiven - totalTagihan, 0.5));
          } else if (payRoll == 1 || payRoll == 6 || payRoll == 8) {
            // QRIS
            tx = await pos.checkout(
              paymentMethod: 'QRIS',
              cashReceived: totalTagihan,
              createdAt: txTime,
            );
            expect(tx.changeAmount, 0.0);
          } else if (payRoll == 2 || payRoll == 7) {
            // Kartu EDC
            tx = await pos.checkout(
              paymentMethod: 'Kartu EDC',
              cashReceived: totalTagihan,
              createdAt: txTime,
            );
          } else if (payRoll == 3) {
            // Transfer Bank
            tx = await pos.checkout(
              paymentMethod: 'Transfer Bank',
              cashReceived: totalTagihan,
              createdAt: txTime,
            );
          } else if (payRoll == 4) {
            // Split Payment PAS (50% Tunai + 50% QRIS)
            final half = (totalTagihan / 2).roundToDouble();
            tx = await pos.checkout(
              paymentMethod: 'Split (Tunai + QRIS)',
              cashReceived: totalTagihan,
              paymentSplits: [
                PaymentSplit(method: 'Tunai', amount: half),
                PaymentSplit(method: 'QRIS', amount: totalTagihan - half),
              ],
              createdAt: txTime,
            );
            expect(tx.isSplitPayment, isTrue);
            expect(tx.changeAmount, 0.0,
                reason: 'Split Payment pas tidak boleh menghasilkan kembalian semu');
            totalSplitTx++;
          } else {
            // payRoll == 9: Split Payment dengan UANG TUNAI LEBIH (mis. QRIS pas + Tunai pecahan 50rb)
            final qrisPart = ((totalTagihan * 0.5) / 10000).floor() * 10000.0;
            final cashNeeded = totalTagihan - qrisPart;
            final cashGiven = ((cashNeeded / 50000).ceil() * 50000).toDouble();
            tx = await pos.checkout(
              paymentMethod: 'Split (Tunai + QRIS)',
              cashReceived: qrisPart + cashGiven,
              paymentSplits: [
                PaymentSplit(method: 'Tunai', amount: cashGiven),
                PaymentSplit(method: 'QRIS', amount: qrisPart),
              ],
              createdAt: txTime,
            );
            expect(tx.isSplitPayment, isTrue);
            // AUDIT KRITIS: Total breakdown metode bayar HARUS sama persis dengan totalAmount!
            final breakdownSum =
                tx.paymentBreakdown.values.fold<double>(0, (s, v) => s + v);
            expect(
              breakdownSum,
              closeTo(tx.totalAmount, 1.0),
              reason:
                  'Bug Akuntansi Split Payment Overpay: total paymentBreakdown ($breakdownSum) != totalAmount (${tx.totalAmount}), kembalian=${tx.changeAmount}',
            );
            totalSplitTx++;
            totalSplitCashOverpayTx++;
          }

          if (isOfflineDay) offlineQueuedTxCount++;
          dayTransactions.add(tx);
        }

        // --- F. Simulasi Retur (setiap 2 hari) & Void (setiap 6 hari) ber-PIN Supervisor ---
        if (dayNum % 2 == 0) {
          final targetTx = dayTransactions[3];
          // Uji PIN salah ditolak
          expect(
            await pos.returnOrVoidTransaction(
              targetTx.id,
              'Retur',
              '9999',
              reason: 'Uji PIN salah',
            ),
            isFalse,
          );
          // Uji PIN Manager Dewi Lestari ('2345') berhasil & stok kembali
          final okRet = await pos.returnOrVoidTransaction(
            targetTx.id,
            'Retur',
            '2345',
            reason: 'Tukar ukuran hari ke-$dayNum (hangtag utuh)',
          );
          expect(okRet, isTrue);
          expect(targetTx.status, 'Retur');
          expect(targetTx.returnSupervisorName, 'Dewi Lestari');
          totalReturnedTx++;
        }
        if (dayNum % 6 == 0) {
          final targetVoid = dayTransactions[11];
          final okVoid = await pos.returnOrVoidTransaction(
            targetVoid.id,
            'Void',
            '1234', // Admin PIN
            reason: 'Salah input item oleh kasir',
          );
          expect(okVoid, isTrue);
          expect(targetVoid.status, 'Void');
          expect(targetVoid.returnSupervisorName, 'Admin Ly & Co.');
          totalVoidedTx++;
        }

        // --- G. Pengeluaran Harian (Petty Cash Tunai + Beban Bank berkala) ---
        final pettyAmount = 25000.0 + (day % 4) * 15000.0;
        expect(
          await pos.addExpense(
            title: 'Paper bag, pita & operasional harian #$dayNum',
            category: 'Perlengkapan Toko',
            amount: pettyAmount,
            source: 'Kas Tunai',
            note: 'Nota petty cash hari ke-$dayNum',
            createdAt: currentDay.add(const Duration(hours: 14)),
          ),
          isNull,
        );
        if (dayNum == 1 || dayNum == 15 || dayNum == 28) {
          expect(
            await pos.addExpense(
              title: dayNum == 1
                  ? 'Sewa Butik & Kebersihan Bulanan'
                  : dayNum == 15
                      ? 'Listrik, AC & Internet Fiber Butik'
                      : 'Insentif Target Tim Sales Bulanan',
              category: dayNum == 15 ? 'Utilitas' : 'Operasional',
              amount: dayNum == 1 ? 8500000 : (dayNum == 15 ? 2450000 : 3500000),
              source: 'Rekening BCA',
              note: 'Transfer rekening operasional toko',
              createdAt: currentDay.add(const Duration(hours: 16)),
            ),
            isNull,
          );
        }

        // --- H. Stock Opname Mingguan + Verifikasi Audit Owner/Supervisor (Hari 7, 14, 21, 28) ---
        if (dayNum % 7 == 0) {
          final opFloor = (dayNum ~/ 7).isOdd ? 'Lantai 1' : 'Lantai 2';
          final actualMap = <String, int>{};
          int idxVar = 0;
          for (final p in pos.products.take(4)) {
            for (final v in p.variants.take(2)) {
              final sys = v.stockForFloor(opFloor);
              // Beri 1 selisih kecil (-1) pada varian pertama untuk menguji jejak audit selisih
              actualMap[v.id] = (idxVar == 0 && sys > 1) ? sys - 1 : sys;
              idxVar++;
            }
          }
          final opRes = await pos.submitStockOpnameBatch(
            floor: opFloor,
            actualStockByVariantId: actualMap,
            categoryFilter: 'Semua',
            note: 'Stock Opname rutin pekan ke-${dayNum ~/ 7}',
          );
          expect(opRes.checkedCount, actualMap.length);
          final latestAudit = pos.stockOpnameAudits.first;
          expect(latestAudit.auditStatus, 'Menunggu Audit');

          final approveErr = await pos.approveStockOpnameAudit(
            auditId: latestAudit.id,
            supervisorPin: '2345',
            auditNote: 'Selisih diverifikasi fisik oleh Supervisor Dewi',
          );
          expect(approveErr, isNull);
          expect(latestAudit.auditStatus, 'Disetujui');
          totalOpnamesApproved++;
        }

        // --- I. Tutup Kasir Harian (Rekonsiliasi Opname Kas Fisik) ---
        final completedToday =
            dayTransactions.where((t) => t.status == 'Selesai').toList();
        final grossDay = completedToday.fold<double>(0, (s, t) => s + t.subtotal);
        final discDay =
            completedToday.fold<double>(0, (s, t) => s + t.totalDiscount);
        final netDay =
            completedToday.fold<double>(0, (s, t) => s + t.netBeforeTax);
        final cashSalesDay = completedToday.fold<double>(
          0,
          (s, t) => s + (t.paymentBreakdown['Tunai'] ?? 0),
        );
        final expectedCashDay = pos.openingCashFloat + cashSalesDay - pettyAmount;

        // Masukkan hitungan pecahan uang fisik sesuai Saldo Kas Seharusnya
        final denoms = _buildCashDenominations(expectedCashDay);
        pos.resetCashOpname();
        denoms.forEach((denom, qty) {
          if (qty > 0) pos.setCashDenominationCount(denom, qty);
        });

        final closing = await pos.saveDailyClosingReport(
          reportDate: currentDay,
          floorFilter: 'Semua',
          grossSales: grossDay,
          totalDiscount: discDay,
          netSales: netDay,
          cashSales: cashSalesDay,
          cashExpenses: pettyAmount,
          notes: 'Tutup kasir lancar hari ke-$dayNum (${completedToday.length} trx selesai)',
        );
        // Karena pecahan terkecil Rp 1.000, selisih pembulatan < Rp 1.000
        expect(closing.cashDifference.abs(), lessThan(1000.0));
      }

      // =======================================================================
      // FASE 2: REKONEKSI ONLINE & VERIFIKASI AUTO-SYNC FIFO + AUDIT AKHIR BULAN
      // =======================================================================
      connectivity.setMockOnline(true);
      await pos.manualSync(forcePull: false);
      expect(pos.pendingSyncCount, 0,
          reason: 'Seluruh antrean offline selama 30 hari wajib tersinkronisasi 100%');
      expect(cloud.pushed.length, greaterThan(1500));

      // Pastikan TIDAK ADA stok negatif pada satu pun varian Lantai 1 atau Lantai 2
      for (final p in pos.products) {
        for (final v in p.variants) {
          expect(v.stockFloor1, greaterThanOrEqualTo(0),
              reason: '${p.sku} ${v.label} Lt.1 negatif!');
          expect(v.stockFloor2, greaterThanOrEqualTo(0),
              reason: '${p.sku} ${v.label} Lt.2 negatif!');
        }
      }

      // Audit Matematis 1 Bulan Penuh (750 Transaksi)
      expect(pos.transactions.length, totalDays * customersPerDay);
      expect(pos.dailyClosings.length, totalDays);

      final completedMonth =
          pos.transactions.where((t) => t.status == 'Selesai').toList();
      final totalGross =
          completedMonth.fold<double>(0, (s, t) => s + t.subtotal);
      final totalProdDisc =
          completedMonth.fold<double>(0, (s, t) => s + t.productDiscount);
      final totalMemberDisc =
          completedMonth.fold<double>(0, (s, t) => s + t.memberDiscount);
      final totalVoucherDisc =
          completedMonth.fold<double>(0, (s, t) => s + t.voucherDiscount);
      final totalAllDisc =
          completedMonth.fold<double>(0, (s, t) => s + t.totalDiscount);
      final totalNet =
          completedMonth.fold<double>(0, (s, t) => s + t.netBeforeTax);
      final totalTax =
          completedMonth.fold<double>(0, (s, t) => s + t.taxAmount);
      final totalOmzetIncTax =
          completedMonth.fold<double>(0, (s, t) => s + t.totalAmount);
      final totalHpp =
          completedMonth.fold<double>(0, (s, t) => s + t.totalCost);
      final grossProfit = totalNet - totalHpp;
      final totalExpenses =
          pos.expenses.fold<double>(0, (s, e) => s + e.amount);
      final netProfit = grossProfit - totalExpenses;

      // Invarian Akuntansi Kritis
      expect(
        totalProdDisc + totalMemberDisc + totalVoucherDisc,
        closeTo(totalAllDisc, 0.5),
      );
      expect(totalGross - totalAllDisc, closeTo(totalNet, 0.5));
      expect(totalNet + totalTax, closeTo(totalOmzetIncTax, 15.0));

      // Rekonsiliasi Breakdown Metode Pembayaran vs Total Omzet Selesai
      final methodTotals = <String, double>{};
      for (final tx in completedMonth) {
        tx.paymentBreakdown.forEach((m, val) {
          methodTotals[m] = (methodTotals[m] ?? 0) + val;
        });
      }
      final sumMethods =
          methodTotals.values.fold<double>(0, (s, v) => s + v);
      expect(
        sumMethods,
        closeTo(totalOmzetIncTax, 5.0),
        reason: 'Total pemecahan metode bayar harus cocok dengan Total Omzet (incl. Split Payment)',
      );

      // =======================================================================
      // FASE 3: UJI EKSPOR REAL (EXCEL P&L, PDF P&L, EXCEL INVENTORY 5-SHEET, PRINTER)
      // =======================================================================
      final lastDay = startDate.add(const Duration(days: totalDays - 1));
      final lastDayTx = completedMonth
          .where((t) =>
              t.createdAt.year == lastDay.year &&
              t.createdAt.month == lastDay.month &&
              t.createdAt.day == lastDay.day)
          .toList();
      final lastDayCashExp = pos.expenses
          .where((e) =>
              e.source == 'Kas Tunai' &&
              e.createdAt.year == lastDay.year &&
              e.createdAt.month == lastDay.month &&
              e.createdAt.day == lastDay.day)
          .toList();

      final exportPayload = DailyReportExportPayload(
        settings: pos.settings,
        documentNo: pos.dailyClosings.first.documentNo,
        reportDate: lastDay,
        floorFilter: 'Semua',
        shiftName: 'Full Day (10.00 - 21.00)',
        cashierName: 'Admin Ly & Co.',
        supervisorName: 'Dewi Lestari',
        openingFloat: 1000000,
        dayTransactions: lastDayTx,
        allCompletedTransactions: completedMonth,
        dayCashExpenses: lastDayCashExp,
        allExpenses: pos.expenses,
        products: pos.products,
        cashOpnameCounts: pos.dailyClosings.first.denominations,
        cashierNotes: 'Rekap penutupan akhir bulan (30 hari penuh)',
        periodLabel: '15 Nov 2026 - 14 Des 2026 (30 Hari)',
      );

      final finExcelBytes = ReportExportService.buildExcelBytes(exportPayload);
      expect(finExcelBytes.length, greaterThan(5000));
      final decodedFinXl = xl.Excel.decodeBytes(finExcelBytes);
      expect(decodedFinXl.tables.length, greaterThanOrEqualTo(2));

      final finPdfBytes = await ReportExportService.buildPdfBytes(exportPayload);
      expect(finPdfBytes.length, greaterThan(5000));

      final invExcelBytes = ReportExportService.buildInventoryExcelBytes(
        settings: pos.settings,
        exportedBy: 'Admin Ly & Co.',
        exportedRole: StaffRoles.admin,
        products: pos.products,
        restockReceipts: pos.restockReceipts,
        restockOrders: pos.restockOrders,
        floorTransfers: pos.floorTransfers,
        stockOpnameAudits: pos.stockOpnameAudits,
      );
      expect(invExcelBytes.length, greaterThan(5000));
      final decodedInvXl = xl.Excel.decodeBytes(invExcelBytes);
      expect(decodedInvXl.tables.keys.toList(), containsAll([
        'Katalog_Produk',
        'Stok_Varian_Relasional',
        'Restock_Pemesanan',
        'Transfer_Lantai',
        'Audit_Stock_Opname',
      ]));

      // Uji cetak struk Split Payment & Hangtag 2-Harga ESC/POS + PDF
      final sampleSplitTx = completedMonth.firstWhere((t) => t.isSplitPayment);
      final escBytes =
          PrinterService.buildReceiptEscPosBytes(sampleSplitTx, pos.settings);
      final escStr = utf8.decode(escBytes, allowMalformed: true);
      expect(escStr, contains('WA CS: 0812-8800-2026'));
      expect(escStr, contains('Split'));

      final hangtagPdf =
          await PrinterService.buildHangtagPdfBytes(newDress, pos.settings);
      expect(hangtagPdf.length, greaterThan(1000));

      // Uji Kontrol Akses RBAC Kasir (tidak boleh akses P&L, PO, atau Excel Stok)
      await pos.logout();
      expect(
        await pos.loginWithCredentials(
          usernameOrName: 'salsa@lyandco.id',
          password: 'salsa123',
        ),
        isNull,
      );
      expect(pos.currentRole, StaffRoles.kasir);
      expect(pos.canViewProfitLoss, isFalse);
      expect(pos.canMonitorRestockOrders, isFalse);
      expect(pos.canExportInventoryExcel, isFalse);

      sw.stop();

      // Cetak Ringkasan Lengkap Hasil Simulasi 1 Bulan ke Console
      // ignore: avoid_print
      print('''
========================================================================
LAPORAN HASIL SIMULASI OPERASIONAL TOKO 1 BULAN (30 HARI x 25 PELANGGAN)
========================================================================
Durasi Simulasi      : ${sw.elapsedMilliseconds} ms
Total Pelanggan      : ${pos.transactions.length} transaksi (${completedMonth.length} Selesai, $totalReturnedTx Retur, $totalVoidedTx Void)
Transaksi Split Pay  : $totalSplitTx trx ($totalSplitCashOverpayTx trx split dgn kembalian tunai)
Hold Fitting Room    : $totalHoldResumed sesi berhasil ditahan & dilanjutkan
------------------------------------------------------------------------
RINGKASAN KEUANGAN 1 BULAN (P&L)
Penjualan Kotor      : ${LyFormat.rupiah(totalGross)}
Diskon Produk/Tag    : -${LyFormat.rupiah(totalProdDisc)}
Diskon Member VIP    : -${LyFormat.rupiah(totalMemberDisc)}
Diskon Voucher       : -${LyFormat.rupiah(totalVoucherDisc)}
Penjualan Bersih     : ${LyFormat.rupiah(totalNet)}
PPN (11%)            : ${LyFormat.rupiah(totalTax)}
Total Omzet (+PPN)   : ${LyFormat.rupiah(totalOmzetIncTax)}
HPP Barang Terjual   : -${LyFormat.rupiah(totalHpp)}
Laba Kotor           : ${LyFormat.rupiah(grossProfit)}
Beban Operasional    : -${LyFormat.rupiah(totalExpenses)} (${pos.expenses.length} nota)
LABA BERSIH 1 BULAN  : ${LyFormat.rupiah(netProfit)}
------------------------------------------------------------------------
PEMECAHAN METODE PEMBAYARAN (TERMASUK SPLIT PAYMENT)
- Tunai              : ${LyFormat.rupiah(methodTotals['Tunai'] ?? 0)}
- QRIS               : ${LyFormat.rupiah(methodTotals['QRIS'] ?? 0)}
- Kartu EDC          : ${LyFormat.rupiah(methodTotals['Kartu EDC'] ?? 0)}
- Transfer Bank      : ${LyFormat.rupiah(methodTotals['Transfer Bank'] ?? 0)}
------------------------------------------------------------------------
AKTIVITAS INVENTARIS & CLOUD SYNC
Restock SKU Masuk    : $totalRestockShipments penerimaan (${pos.restockReceipts.length} dokumen resi)
Transfer Lantai      : $totalFloorTransfers pemindahan (Lantai 1 <-> Lantai 2 + Reason)
Retur Produk Cacat   : $totalDefectReturnsCompleted siklus penuh (4 tahap -> stok kembali)
Monitoring PO Sup-Own: $totalPoCreatedAndReceived PO dibuat & diterima (auto-restock)
Stock Opname Audit   : $totalOpnamesApproved sesi dihitung & disetujui Supervisor
Tutup Kasir Harian   : ${pos.dailyClosings.length} laporan harian (semua rekonsiliasi)
Offline-First Sync   : $offlineQueuedTxCount trx offline terkirim FIFO (${cloud.pushed.length} total push, 0 pending)
Ekspor Laporan       : Excel P&L (${finExcelBytes.length} B), PDF P&L (${finPdfBytes.length} B), Excel Inventory 5-Sheet (${invExcelBytes.length} B)
========================================================================
''');
    });

    testWidgets(
        'UI Stress Test dengan Data 1 Bulan Penuh (750 Transaksi) di Tablet & Mobile',
        (tester) async {
      final dbUi = LocalDatabaseService(disabled: true);
      final posUi = PosProvider(
        supabaseInitialized: false,
        autoLoad: false,
        autoLoginAsAdmin: true,
        localDatabase: dbUi,
        connectivityService:
            ConnectivityService(mockMode: true, initialOnline: true),
      );
      addTearDown(() {
        posUi.dispose();
        tester.view.reset();
      });

      // Isi 750 transaksi, 30 tutup kasir, 30 pengeluaran, 30 transfer lantai
      final baseDate = DateTime(2026, 11, 15);
      final p0 = posUi.products.first;
      final v0 = p0.variants.first;
      for (int i = 0; i < 750; i++) {
        final d = baseDate.add(Duration(days: i ~/ 25, hours: 10 + (i % 10)));
        posUi.transactions.add(
          TransactionRecord(
            id: 'sim-tx-$i',
            invoiceNo: 'INV-SIM-${i.toString().padLeft(4, '0')}',
            floor: i.isEven ? 'Lantai 1' : 'Lantai 2',
            cashierName: i % 2 == 0 ? 'Alya Putri' : 'Rina Kusuma',
            memberName: i % 3 == 0 ? 'Clarissa Wijaya' : 'Pelanggan Umum (Walk-In)',
            subtotal: 785000,
            productDiscount: 135000,
            memberDiscount: i % 3 == 0 ? 65000 : 0,
            voucherDiscount: 0,
            taxAmount: i % 3 == 0 ? 64350 : 71500,
            totalAmount: i % 3 == 0 ? 649350 : 721500,
            paymentMethod: i % 5 == 0 ? 'Split (Tunai + QRIS)' : 'QRIS',
            paymentSplits: i % 5 == 0
                ? [
                    PaymentSplit(method: 'Tunai', amount: 325000),
                    PaymentSplit(method: 'QRIS', amount: i % 3 == 0 ? 324350 : 396500),
                  ]
                : const [],
            cashReceived: i % 3 == 0 ? 649350 : 721500,
            changeAmount: 0,
            status: i % 50 == 0 ? 'Retur' : 'Selesai',
            returnSupervisorName: i % 50 == 0 ? 'Dewi Lestari' : null,
            returnReason: i % 50 == 0 ? 'Tukar ukuran' : null,
            createdAt: d,
            items: [
              TransactionItemRecord(
                productId: p0.id,
                variantId: v0.id,
                sku: p0.sku,
                productName: p0.name,
                category: p0.category,
                colorName: v0.colorName,
                sizeLabel: v0.sizeLabel,
                qty: 1,
                unitPrice: 785000,
                costPrice: 410000,
                discountAmount: 135000,
              ),
            ],
          ),
        );
      }

      // 1. Uji seluruh 10 menu pada Tablet Landscape (1280 x 800)
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;

      await tester.pumpWidget(LyAndCoApp(provider: posUi));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'Kasir POS Tablet 750 tx');

      for (final menu in AppMenu.values) {
        posUi.setMenu(menu);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull,
            reason: 'Menu $menu gagal render pada Tablet dengan 750 transaksi');
      }

      // 2. Uji seluruh 10 menu pada Mobile Portrait (390 x 844)
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();

      for (final menu in AppMenu.values) {
        posUi.setMenu(menu);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull,
            reason: 'Menu $menu gagal render pada Mobile dengan 750 transaksi');
      }
    });
  });
}
