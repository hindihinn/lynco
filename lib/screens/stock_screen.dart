import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../services/report_export_service.dart';
import '../theme/app_theme.dart';
import '../widgets/date_period_filter_bar.dart';
import '../widgets/stock_matrix_modal.dart';

class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  // 0 = Penambahan Stok & History, 1 = Retur Cacat, 2 = Transfer Lantai, 3 = Monitoring PO (Sup-Own)
  int activeTab = 0;
  bool showAllLowStock = false;
  bool isExportingExcel = false;
  String historyFilter = 'Semua';
  String historyFloorFilter = 'Semua';
  DatePeriodSelection historyPeriod = const DatePeriodSelection();
  DatePeriodSelection transferPeriod = const DatePeriodSelection();
  String transferDirectionFilter = 'Semua'; // Semua, Lt1->Lt2, Lt2->Lt1
  DatePeriodSelection poPeriod = const DatePeriodSelection();
  String poStatusFilter = 'Semua';
  final TextEditingController historySearchCtrl = TextEditingController();
  final TextEditingController transferSearchCtrl = TextEditingController();
  final TextEditingController poSearchCtrl = TextEditingController();

  @override
  void dispose() {
    historySearchCtrl.dispose();
    transferSearchCtrl.dispose();
    poSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _exportInventoryExcel(PosProvider pos) async {
    if (isExportingExcel) return;
    setState(() => isExportingExcel = true);
    try {
      final path = await ReportExportService.exportInventoryExcelFile(
        settings: pos.settings,
        exportedBy: pos.activeCashier,
        exportedRole: pos.currentRole,
        products: pos.products,
        restockReceipts: pos.restockReceipts,
        restockOrders: pos.restockOrders,
        floorTransfers: pos.floorTransfers,
        stockOpnameAudits: pos.stockOpnameAudits,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Excel Inventory relasional tersimpan: $path')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal ekspor Excel Inventory: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => isExportingExcel = false);
    }
  }

  void _openStockOpnameDialog(BuildContext context, PosProvider pos) {
    String selectedFloor =
        pos.activeFloor == 'Lantai 2' ? 'Lantai 2' : 'Lantai 1';
    String selectedCat = 'Semua';
    final noteCtrl = TextEditingController(
      text: 'Cek stok fisik display oleh ${pos.activeCashier} (${pos.currentRole})',
    );
    final actualCounts = <String, int>{};
    bool saving = false;

    void initCountsForFloor(String floor) {
      actualCounts.clear();
      for (final p in pos.products) {
        for (final v in p.variants) {
          actualCounts[v.id] = v.stockForFloor(floor);
        }
      }
    }

    initCountsForFloor(selectedFloor);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final filteredRows = <({Product p, ProductVariant v})>[];
          for (final p in pos.products) {
            if (selectedCat != 'Semua' && p.category != selectedCat) continue;
            for (final v in p.variants) {
              filteredRows.add((p: p, v: v));
            }
          }
          int diffItems = 0;
          for (final row in filteredRows) {
            final sys = row.v.stockForFloor(selectedFloor);
            final act = actualCounts[row.v.id] ?? sys;
            if (act != sys) diffItems++;
          }

          return Dialog(
            backgroundColor: LyColors.alabaster,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680, maxHeight: 680),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.fact_check_outlined,
                            color: LyColors.champagneBrass, size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Cek & Stock Opname Fisik (Baju, Tas, Sepatu)',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              Text(
                                'Petugas: ${pos.activeCashier} (${pos.currentRole}) • Cocokkan jumlah rak dengan sistem',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: LyColors.espressoMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: saving ? null : () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ChoiceChip(
                          label: const Text('Lantai 1'),
                          selected: selectedFloor == 'Lantai 1',
                          onSelected: (_) => setModalState(() {
                            selectedFloor = 'Lantai 1';
                            initCountsForFloor(selectedFloor);
                          }),
                        ),
                        ChoiceChip(
                          label: const Text('Lantai 2'),
                          selected: selectedFloor == 'Lantai 2',
                          onSelected: (_) => setModalState(() {
                            selectedFloor = 'Lantai 2';
                            initCountsForFloor(selectedFloor);
                          }),
                        ),
                        const SizedBox(width: 6),
                        ...['Semua', 'Fashion', 'Bags', 'Shoes'].map((cat) {
                          return ChoiceChip(
                            label: Text(cat),
                            selected: selectedCat == cat,
                            onSelected: (_) =>
                                setModalState(() => selectedCat = cat),
                          );
                        }),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: LyColors.pureWhite,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: LyColors.oakBorder),
                        ),
                        child: ListView.separated(
                          padding: const EdgeInsets.all(10),
                          itemCount: filteredRows.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 12),
                          itemBuilder: (_, idx) {
                            final row = filteredRows[idx];
                            final sys = row.v.stockForFloor(selectedFloor);
                            final act = actualCounts[row.v.id] ?? sys;
                            final diff = act - sys;

                            return Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        row.p.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      Text(
                                        '${row.p.category} • ${row.v.label} • Sistem: $sys pcs',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: LyColors.espressoMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (diff != 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: diff > 0
                                          ? LyColors.statusGreenBg
                                          : LyColors.statusRedBg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      diff > 0 ? '+$diff' : '$diff',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: diff > 0
                                            ? LyColors.statusGreen
                                            : LyColors.statusRed,
                                      ),
                                    ),
                                  ),
                                const SizedBox(width: 6),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: act <= 0
                                          ? null
                                          : () => setModalState(() {
                                                actualCounts[row.v.id] =
                                                    act - 1;
                                              }),
                                      icon: const Icon(
                                          Icons.remove_circle_outline_rounded,
                                          size: 20),
                                    ),
                                    SizedBox(
                                      width: 28,
                                      child: Text(
                                        '$act',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13.5,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => setModalState(() {
                                        actualCounts[row.v.id] = act + 1;
                                      }),
                                      icon: const Icon(
                                          Icons.add_circle_outline_rounded,
                                          size: 20),
                                    ),
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Catatan Pengecekan Stok',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      diffItems == 0
                          ? '${filteredRows.length} varian dicek • Semua stok sesuai'
                          : '$diffItems varian ada penyesuaian selisih',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: diffItems == 0
                            ? LyColors.statusGreen
                            : LyColors.statusAmber,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        TextButton(
                          onPressed: saving ? null : () => Navigator.pop(ctx),
                          child: const Text('Batal'),
                        ),
                        ElevatedButton.icon(
                          onPressed: saving
                              ? null
                              : () async {
                                  setModalState(() => saving = true);
                                  final subset = <String, int>{
                                    for (final r in filteredRows)
                                      r.v.id: actualCounts[r.v.id] ??
                                          r.v.stockForFloor(selectedFloor),
                                  };
                                  final res = await pos.submitStockOpnameBatch(
                                    floor: selectedFloor,
                                    actualStockByVariantId: subset,
                                    categoryFilter: selectedCat,
                                    note: noteCtrl.text,
                                  );
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(res.adjustedCount == 0
                                            ? 'Stok $selectedFloor terverifikasi (${res.checkedCount} varian sesuai fisik).'
                                            : 'Stock Opname selesai: ${res.adjustedCount} varian disesuaikan & dicatat ke kartu mutasi.'),
                                      ),
                                    );
                                  }
                                },
                          icon: const Icon(Icons.check_rounded, size: 17),
                          label: Text(
                              saving ? 'Menyimpan...' : 'Simpan Cek Stok'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _openTransferDialog(BuildContext context, PosProvider pos) {
    final productsWithVariants =
        pos.products.where((p) => p.variants.isNotEmpty).toList();
    if (productsWithVariants.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Belum ada produk bervarian untuk ditransfer.')),
      );
      return;
    }

    Product selProduct = productsWithVariants.first;
    ProductVariant selVariant = selProduct.variants.first;
    String fromFloor = 'Lantai 1';
    String toFloor = 'Lantai 2';
    final qtyCtrl = TextEditingController(text: '1');
    final noteCtrl = TextEditingController();
    bool transferring = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: LyColors.alabaster,
          title: const Text('Transfer Display Antar Lantai'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey('tr-prod-${selProduct.id}'),
                    initialValue: selProduct.id,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Produk'),
                    items: productsWithVariants
                        .map((p) => DropdownMenuItem(
                              value: p.id,
                              child: Text(
                                p.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      setModalState(() {
                        selProduct = productsWithVariants
                            .firstWhere((p) => p.id == id);
                        selVariant = selProduct.variants.first;
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    key: ValueKey('tr-var-${selProduct.id}-${selVariant.id}'),
                    initialValue: selVariant.id,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Varian (Warna • Ukuran)'),
                    items: selProduct.variants
                        .map((v) => DropdownMenuItem(
                              value: v.id,
                              child: Text(
                                '${v.label} (Lt.1: ${v.stockFloor1} | Lt.2: ${v.stockFloor2})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      setModalState(() {
                        selVariant =
                            selProduct.variants.firstWhere((v) => v.id == id);
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('tr-from-$fromFloor'),
                          initialValue: fromFloor,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Dari'),
                          items: ['Lantai 1', 'Lantai 2']
                              .map((f) => DropdownMenuItem(
                                    value: f,
                                    child: Text(f),
                                  ))
                              .toList(),
                          onChanged: (v) => setModalState(() {
                            fromFloor = v ?? 'Lantai 1';
                            toFloor = fromFloor == 'Lantai 1'
                                ? 'Lantai 2'
                                : 'Lantai 1';
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('tr-to-$toFloor'),
                          initialValue: toFloor,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Ke'),
                          items: ['Lantai 1', 'Lantai 2']
                              .map((f) => DropdownMenuItem(
                                    value: f,
                                    child: Text(f),
                                  ))
                              .toList(),
                          onChanged: (v) =>
                              setModalState(() => toFloor = v ?? 'Lantai 2'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Jumlah Transfer (pcs)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Alasan Transfer (Reason)',
                      hintText: 'Misal: Display lantai 1 habis / permintaan VIP',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        'Display habis di lantai tujuan',
                        'Permintaan pelanggan VIP',
                        'Penataan ulang koleksi',
                      ]
                          .map((r) => ActionChip(
                                label: Text(r,
                                    style: const TextStyle(fontSize: 11)),
                                onPressed: () =>
                                    setModalState(() => noteCtrl.text = r),
                              ))
                          .toList(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: transferring ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: transferring
                  ? null
                  : () async {
                      setModalState(() => transferring = true);
                      final err = await pos.transferVariantStock(
                        product: selProduct,
                        variant: selVariant,
                        fromFloor: fromFloor,
                        toFloor: toFloor,
                        qty: int.tryParse(qtyCtrl.text) ?? 0,
                        note: noteCtrl.text.trim(),
                      );
                      if (err != null) {
                        setModalState(() => transferring = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(err)));
                        }
                        return;
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Berhasil transfer ${selVariant.label} dari $fromFloor ke $toFloor.',
                            ),
                          ),
                        );
                      }
                    },
              child: Text(transferring ? 'Memproses...' : 'Transfer Sekarang'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final df = DateFormat('dd MMM, HH:mm');
    final isMobile = MediaQuery.of(context).size.width < 600;

    // Collect low stock variants (<= 2 pcs on either floor)
    final lowItems = <({Product product, ProductVariant variant})>[];
    for (final p in pos.products) {
      for (final v in p.variants) {
        if (v.stockFloor1 <= 2 || v.stockFloor2 <= 2) {
          lowItems.add((product: p, variant: v));
        }
      }
    }

    final visibleLowItems =
        showAllLowStock ? lowItems : lowItems.take(6).toList();

    return ListView(
      padding: EdgeInsets.all(isMobile ? 14 : 20),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Penambahan Stock & Mutasi',
                  style: GoogleFonts.cormorantGaramond(
                    fontSize: isMobile ? 25 : 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text(
                  'Tambah stok SKU existing, transfer antar lantai (lengkap dengan alasan), retur cacat & monitoring PO restock.',
                  style:
                      TextStyle(fontSize: 12.5, color: LyColors.espressoMuted),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (pos.canExportInventoryExcel)
                  OutlinedButton.icon(
                    onPressed: isExportingExcel
                        ? null
                        : () => _exportInventoryExcel(pos),
                    icon: const Icon(Icons.table_view_outlined, size: 17),
                    label: Text(
                        isExportingExcel ? 'Mengekspor...' : 'Excel Stok'),
                  ),
                OutlinedButton.icon(
                  onPressed: () => _openReportDefectDialog(context, pos),
                  icon: const Icon(Icons.report_problem_outlined,
                      size: 18, color: LyColors.statusRed),
                  label: const Text('Retur Cacat'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openStockOpnameDialog(context, pos),
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('Cek & Opname Stok'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openTransferDialog(context, pos),
                  icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                  label: const Text('Transfer Lantai'),
                ),
                if (pos.canMonitorRestockOrders)
                  OutlinedButton.icon(
                    onPressed: () => _openCreateRestockOrderDialog(context, pos),
                    icon: const Icon(Icons.local_shipping_outlined, size: 18),
                    label: const Text('+ Pesan PO'),
                  ),
                ElevatedButton.icon(
                  onPressed: () => showDialog(
                    context: context,
                    builder: (_) => const StockMatrixModal(),
                  ),
                  icon: const Icon(Icons.grid_view_rounded, size: 18),
                  label: const Text('+ Restock SKU'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Multi-Tab Switcher (Role-aware: Tab Monitoring PO khusus Supervisor & Owner)
        Builder(builder: (_) {
          final canPo = pos.canMonitorRestockOrders;
          final effectiveTab = (!canPo && activeTab == 3) ? 0 : activeTab;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: LyColors.warmCanvas,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: LyColors.oakBorder),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _stockScrollTabPill(
                        index: 0,
                        activeIndex: effectiveTab,
                        icon: Icons.add_box_outlined,
                        label: isMobile
                            ? 'Restock (${pos.restockReceipts.length})'
                            : 'Penambahan Stok (${pos.restockReceipts.length})',
                      ),
                      _stockScrollTabPill(
                        index: 2,
                        activeIndex: effectiveTab,
                        icon: Icons.swap_horiz_rounded,
                        label: 'Transfer Lantai (${pos.floorTransfers.length})',
                      ),
                      _stockScrollTabPill(
                        index: 1,
                        activeIndex: effectiveTab,
                        icon: Icons.report_problem_outlined,
                        label:
                            'Retur Cacat (${pos.defectReturns.where((d) => !d.isCompleted).length})',
                      ),
                      if (canPo)
                        _stockScrollTabPill(
                          index: 3,
                          activeIndex: effectiveTab,
                          icon: Icons.local_shipping_outlined,
                          label:
                              'Monitoring PO (${pos.restockOrders.where((o) => o.isOpen).length})',
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        }),
        if (pos.isCurrentUserKasir && activeTab == 0) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: LyColors.warmCanvas,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: LyColors.champagneBrass.withValues(alpha: 0.55),
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.checkroom_rounded,
                    size: 18, color: LyColors.champagneBrass),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Tugas Kontrol Stok Kasir: Pastikan ketersediaan & kecocokan stok fisik baju, tas & sepatu di rak Lantai 1 dan Lantai 2 melalui menu Stock Opname.',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: LyColors.espresso,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),

        if (activeTab == 1)
          _buildDefectReturnsView(context, pos, df, isMobile)
        else if (activeTab == 2)
          _buildFloorTransferHistoryView(context, pos, df, isMobile)
        else if (activeTab == 3 && pos.canMonitorRestockOrders)
          _buildRestockOrderMonitoringView(context, pos, df, isMobile)
        else ...[
        // Low Stock Alert Section
        Row(
          children: [
            Expanded(
              child: Text(
                'Peringatan Varian Menipis / Habis (${lowItems.length} varian)',
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ),
            if (lowItems.length > 6)
              TextButton(
                onPressed: () =>
                    setState(() => showAllLowStock = !showAllLowStock),
                child: Text(showAllLowStock ? 'Ringkas' : 'Lihat Semua'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (lowItems.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Text(
                'Semua varian di Lantai 1 & Lantai 2 dalam kondisi stok aman (> 2 pcs).',
                style: TextStyle(color: LyColors.statusGreen),
              ),
            ),
          )
        else
          LayoutBuilder(
            builder: (_, c) {
              final cols = c.maxWidth >= 820 ? 3 : (c.maxWidth >= 520 ? 2 : 1);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  mainAxisExtent: 108,
                ),
                itemCount: visibleLowItems.length,
                itemBuilder: (_, idx) {
                  final entry = visibleLowItems[idx];
                  final v = entry.variant;
                  final isZero = v.stockFloor1 == 0 || v.stockFloor2 == 0;
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: LyColors.pureWhite,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isZero ? LyColors.dustyRose : LyColors.oakBorder,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.product.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Container(
                              width: 11,
                              height: 11,
                              decoration: BoxDecoration(
                                color: LyFormat.hexToColor(v.colorHex),
                                shape: BoxShape.circle,
                                border: Border.all(color: LyColors.oakBorder),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                v.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: LyColors.espressoMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Spacer(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Lt.1: ${v.stockFloor1} | Lt.2: ${v.stockFloor2}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: isZero
                                      ? LyColors.statusRed
                                      : LyColors.statusAmber,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: () => showDialog(
                                context: context,
                                builder: (_) => StockMatrixModal(
                                    initialProduct: entry.product),
                              ),
                              child: const Text(
                                'Restock →',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: LyColors.espresso,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),

        const SizedBox(height: 22),
        _buildMutationHistorySection(pos, df, isMobile),
        ],
      ],
    );
  }

  Widget _buildMutationHistorySection(
    PosProvider pos,
    DateFormat df,
    bool isMobile,
  ) {
    final periodMut = pos.mutations
        .where((m) => historyPeriod.matches(m.createdAt))
        .toList();
    final newProdList =
        periodMut.where((m) => m.mutationType == 'Produk Baru').toList();
    final restockList =
        periodMut.where((m) => m.mutationType == 'Stok Masuk').toList();
    final newProdQty = newProdList.fold<int>(0, (s, m) => s + m.qtyChange);
    final restockQty = restockList.fold<int>(0, (s, m) => s + m.qtyChange);
    final totalIncomingQty = newProdQty + restockQty;

    final q = historySearchCtrl.text.trim().toLowerCase();
    final filtered = periodMut.where((m) {
      final matchesType = switch (historyFilter) {
        'Produk & Stok Masuk' => m.mutationType == 'Produk Baru' ||
            m.mutationType == 'Stok Masuk' ||
            m.mutationType == 'Transfer Masuk',
        'Produk Baru' => m.mutationType == 'Produk Baru',
        'Stok Masuk' => m.mutationType == 'Stok Masuk',
        'Transfer & Opname' => m.mutationType == 'Transfer Masuk' ||
            m.mutationType == 'Transfer Keluar' ||
            m.mutationType == 'Opname' ||
            m.mutationType == 'Stok Opname',
        'Penjualan & Retur' =>
            m.mutationType == 'Penjualan' || m.mutationType == 'Retur',
        _ => true,
      };
      if (!matchesType) return false;
      if (historyFloorFilter != 'Semua' &&
          !m.floor.contains(historyFloorFilter)) {
        return false;
      }
      if (q.isEmpty) return true;
      return m.productName.toLowerCase().contains(q) ||
          m.variantLabel.toLowerCase().contains(q) ||
          m.note.toLowerCase().contains(q) ||
          m.actorName.toLowerCase().contains(q) ||
          m.mutationType.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.history_rounded,
                color: LyColors.champagneBrass, size: 20),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'History Penambahan Stok, Produk Masuk & Mutasi',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Summary KPI Strip for Produk Baru & Penambahan Stok
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth >= 680 ? 3 : 1;
            final cards = [
              _historyKpiCard(
                icon: Icons.fiber_new_rounded,
                title: 'Produk Baru Masuk',
                value: '${newProdList.length} Produk',
                sub: '+$newProdQty pcs stok awal tercatat',
                accent: LyColors.champagneBrass,
                bg: LyColors.espresso,
                dark: true,
              ),
              _historyKpiCard(
                icon: Icons.add_box_outlined,
                title: 'Penambahan Stok (Restock)',
                value: '+$restockQty pcs',
                sub: '${restockList.length} kali input stok masuk',
                accent: LyColors.statusGreen,
                bg: LyColors.statusGreenBg,
              ),
              _historyKpiCard(
                icon: Icons.inventory_2_outlined,
                title: 'Total Barang Masuk',
                value: '+$totalIncomingQty pcs',
                sub: '${periodMut.length} log (${historyPeriod.label()})',
                accent: LyColors.espresso,
                bg: LyColors.warmCanvas,
              ),
            ];
            if (cols == 1) {
              return Column(
                children: cards
                    .map((w) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: w,
                        ))
                    .toList(),
              );
            }
            return Row(
              children: cards
                  .asMap()
                  .entries
                  .map((e) => Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                              right: e.key == cards.length - 1 ? 0 : 10),
                          child: e.value,
                        ),
                      ))
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 12),

        // Filter Periode Tanggal + Tipe + Search + Lantai
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 12 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Periode Tanggal History',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: LyColors.espressoMuted,
                  ),
                ),
                const SizedBox(height: 6),
                DatePeriodFilterBar(
                  selection: historyPeriod,
                  compact: true,
                  onChanged: (next) => setState(() => historyPeriod = next),
                ),
                const Divider(height: 18),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    'Semua',
                    'Produk & Stok Masuk',
                    'Produk Baru',
                    'Stok Masuk',
                    'Transfer & Opname',
                    'Penjualan & Retur',
                  ].map((f) {
                    return ChoiceChip(
                      label: Text(f, style: const TextStyle(fontSize: 11.5)),
                      selected: historyFilter == f,
                      onSelected: (_) => setState(() => historyFilter = f),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: isMobile ? double.infinity : 280,
                      child: TextField(
                        controller: historySearchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Cari produk, SKU, petugas, catatan...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          suffixIcon: historySearchCtrl.text.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    historySearchCtrl.clear();
                                    setState(() {});
                                  },
                                  icon: const Icon(Icons.close_rounded,
                                      size: 16),
                                )
                              : null,
                        ),
                      ),
                    ),
                    ...['Semua', 'Lantai 1', 'Lantai 2'].map((fl) {
                      return ChoiceChip(
                        label: Text(fl == 'Semua' ? 'Semua Lantai' : fl,
                            style: const TextStyle(fontSize: 11.5)),
                        selected: historyFloorFilter == fl,
                        onSelected: (_) =>
                            setState(() => historyFloorFilter = fl),
                      );
                    }),
                  ],
                ),
                const SizedBox(height: 10),
                if (filtered.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        'Belum ada data history untuk filter ini.',
                        style: TextStyle(color: LyColors.espressoMuted),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, idx) =>
                        _buildHistoryTile(filtered[idx], df),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _historyKpiCard({
    required IconData icon,
    required String title,
    required String value,
    required String sub,
    required Color accent,
    required Color bg,
    bool dark = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: dark
              ? LyColors.champagneBrass.withValues(alpha: 0.6)
              : LyColors.oakBorder,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: dark
                  ? LyColors.espressoDark
                  : LyColors.pureWhite.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: dark ? LyColors.lightOak : LyColors.espressoMuted,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: dark ? LyColors.brassGlow : LyColors.espresso,
                  ),
                ),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: dark
                        ? LyColors.alabaster.withValues(alpha: 0.78)
                        : LyColors.espressoMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryTile(StockMutation m, DateFormat df) {
    final isNewProduct = m.mutationType == 'Produk Baru';
    final isStockIn =
        m.mutationType == 'Stok Masuk' || m.mutationType == 'Transfer Masuk';
    final isOpname =
        m.mutationType == 'Stok Opname' || m.mutationType == 'Opname';
    final isPlus = m.qtyChange >= 0;

    final badgeBg = isNewProduct
        ? LyColors.espresso
        : (isStockIn
            ? LyColors.statusGreenBg
            : (isOpname ? LyColors.statusAmberBg : LyColors.dustyRoseSoft));
    final badgeFg = isNewProduct
        ? LyColors.brassGlow
        : (isStockIn
            ? LyColors.statusGreen
            : (isOpname ? LyColors.statusAmber : LyColors.espresso));
    final icon = isNewProduct
        ? Icons.fiber_new_rounded
        : (isStockIn
            ? Icons.south_west_rounded
            : (isOpname
                ? Icons.fact_check_outlined
                : Icons.north_east_rounded));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: badgeBg,
            child: Icon(icon, size: 18, color: badgeFg),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${m.productName} — ${m.variantLabel}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: LyColors.espresso,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        m.mutationType,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: badgeFg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${m.floor} • ${m.note}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: LyColors.espressoMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Petugas: ${m.actorName} • ${df.format(m.createdAt)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: LyColors.champagneBrass,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${isPlus ? '+' : ''}${m.qtyChange} pcs',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                  color: isPlus ? LyColors.statusGreen : LyColors.statusRed,
                ),
              ),
              Text(
                '${m.stockBefore} → ${m.stockAfter}',
                style: const TextStyle(
                  fontSize: 11,
                  color: LyColors.espressoMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 1: FORM RETUR & PENGAWASAN PRODUK CACAT SUPPLIER (ITEM 1)
  // ===========================================================================
  void _openReportDefectDialog(BuildContext context, PosProvider pos) {
    final productsWithVars =
        pos.products.where((p) => p.variants.isNotEmpty).toList();
    if (productsWithVars.isEmpty) return;

    Product selProd = productsWithVars.first;
    ProductVariant selVar = selProd.variants.first;
    String floor = pos.activeFloor == 'Lantai 2' ? 'Lantai 2' : 'Lantai 1';
    final qtyCtrl = TextEditingController(text: '1');
    final supplierCtrl = TextEditingController();
    final trackCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: LyColors.alabaster,
          title: const Text('Form Retur Produk Cacat ke Supplier'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey('def-prod-${selProd.id}'),
                    initialValue: selProd.id,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Produk'),
                    items: productsWithVars
                        .map((p) => DropdownMenuItem(
                              value: p.id,
                              child: Text(p.name,
                                  overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      setModalState(() {
                        selProd =
                            productsWithVars.firstWhere((p) => p.id == id);
                        selVar = selProd.variants.first;
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    key: ValueKey('def-var-${selProd.id}-${selVar.id}'),
                    initialValue: selVar.id,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Varian (Warna • Ukuran)'),
                    items: selProd.variants
                        .map((v) => DropdownMenuItem(
                              value: v.id,
                              child: Text(
                                '${v.label} (Lt.1: ${v.stockFloor1} | Lt.2: ${v.stockFloor2})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      setModalState(() {
                        selVar =
                            selProd.variants.firstWhere((v) => v.id == id);
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('def-fl-$floor'),
                          initialValue: floor,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Lantai'),
                          items: const [
                            DropdownMenuItem(
                                value: 'Lantai 1', child: Text('Lantai 1')),
                            DropdownMenuItem(
                                value: 'Lantai 2', child: Text('Lantai 2')),
                          ],
                          onChanged: (v) =>
                              setModalState(() => floor = v ?? 'Lantai 1'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: qtyCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Qty Cacat (pcs)',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: supplierCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Supplier / Toko Asal',
                      hintText: 'Contoh: Konveksi Bandung / Supplier Tas',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: trackCtrl,
                    decoration: const InputDecoration(
                      labelText: 'No. Resi Pengiriman Retur (Opsional)',
                      hintText: 'Isi jika sudah dikirim ke supplier',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: reasonCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Keterangan Cacat / Kerusakan',
                      hintText: 'Contoh: Jahitan lepas / resleting rusak / noda kain',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: LyColors.statusRed,
              ),
              onPressed: saving
                  ? null
                  : () async {
                      setModalState(() => saving = true);
                      final err = await pos.reportDefectReturn(
                        product: selProd,
                        variant: selVar,
                        floor: floor,
                        qty: int.tryParse(qtyCtrl.text) ?? 0,
                        supplierName: supplierCtrl.text,
                        trackingNoOut: trackCtrl.text,
                        defectReason: reasonCtrl.text,
                      );
                      if (err != null) {
                        setModalState(() => saving = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(err)));
                        }
                        return;
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (mounted) {
                        setState(() => activeTab = 1);
                      }
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Retur produk cacat dicatat & masuk daftar pengawasan supplier.',
                            ),
                          ),
                        );
                      }
                    },
              child: Text(saving ? 'Menyimpan...' : 'Simpan Retur Cacat'),
            ),
          ],
        ),
      ),
    );
  }

  void _openUpdateDefectStatusDialog(
    BuildContext context,
    PosProvider pos,
    DefectReturnRecord rec,
  ) {
    String nextStatus = rec.status;
    final outCtrl = TextEditingController(text: rec.trackingNoOut);
    final inCtrl = TextEditingController(text: rec.trackingNoIn);
    final noteCtrl = TextEditingController(text: rec.resolutionNote);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: LyColors.alabaster,
          title: Text('Update Pengawasan ${rec.returnNo}'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${rec.productName} (${rec.variantLabel}) • ${rec.qty} pcs • ${rec.supplierName}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey('def-st-$nextStatus'),
                    initialValue: nextStatus,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Tahap Pengawasan'),
                    items: DefectReturnRecord.statusFlow
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) =>
                        setModalState(() => nextStatus = v ?? rec.status),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: outCtrl,
                    decoration: const InputDecoration(
                      labelText: 'No. Resi Kirim ke Supplier',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: inCtrl,
                    decoration: const InputDecoration(
                      labelText: 'No. Resi Pengganti dari Supplier',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Catatan Penyelesaian / Pengawasan',
                    ),
                  ),
                  if (nextStatus == 'Diterima Kembali' && !rec.isCompleted) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: LyColors.statusGreenBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Saat disimpan sebagai "Diterima Kembali", stok +${rec.qty} pcs akan otomatis ditambahkan kembali ke ${rec.floor}.',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: LyColors.statusGreen,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final err = await pos.updateDefectReturnStatus(
                  id: rec.id,
                  newStatus: nextStatus,
                  trackingNoOut: outCtrl.text,
                  trackingNoIn: inCtrl.text,
                  resolutionNote: noteCtrl.text,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        err ??
                            'Status ${rec.returnNo} diperbarui ke "$nextStatus".',
                      ),
                    ),
                  );
                }
              },
              child: const Text('Simpan Status'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDefectReturnsView(
    BuildContext context,
    PosProvider pos,
    DateFormat df,
    bool isMobile,
  ) {
    final list = pos.defectReturns;
    final activeCount = list.where((d) => !d.isCompleted).length;
    final doneCount = list.where((d) => d.isCompleted).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            Text(
              'Pengawasan Produk Cacat: $activeCount Diproses • $doneCount Diterima Kembali',
              style: const TextStyle(
                  fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                  backgroundColor: LyColors.statusRed),
              onPressed: () => _openReportDefectDialog(context, pos),
              icon: const Icon(Icons.add_alert_outlined, size: 17),
              label: const Text('Lapor Produk Cacat'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (list.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Belum ada laporan retur produk cacat ke supplier.',
                  style: TextStyle(color: LyColors.espressoMuted),
                ),
              ),
            ),
          )
        else
          ...list.map((rec) {
            final stepIdx = rec.statusStepIndex;
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: EdgeInsets.all(isMobile ? 13 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    rec.returnNo,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                      color: LyColors.champagneBrass,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2.5),
                                    decoration: BoxDecoration(
                                      color: rec.isCompleted
                                          ? LyColors.statusGreenBg
                                          : LyColors.statusAmberBg,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      rec.status,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: rec.isCompleted
                                            ? LyColors.statusGreen
                                            : LyColors.statusAmber,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${rec.productName} (${rec.variantLabel}) — ${rec.qty} pcs',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                'Supplier: ${rec.supplierName} • ${rec.floor} • Pelapor: ${rec.reportedBy} (${df.format(rec.reportedAt)})',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: LyColors.espressoMuted,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Cacat: ${rec.defectReason}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: LyColors.statusRed,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (rec.trackingNoOut.isNotEmpty ||
                                  rec.trackingNoIn.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text(
                                    'Resi Kirim: ${rec.trackingNoOut.isEmpty ? '-' : rec.trackingNoOut}  |  Resi Pengganti: ${rec.trackingNoIn.isEmpty ? '-' : rec.trackingNoIn}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: LyColors.espresso,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // 4-Stage Visual Progress Bar
                    Row(
                      children: DefectReturnRecord.statusFlow
                          .asMap()
                          .entries
                          .map((e) {
                        final reached = e.key <= stepIdx;
                        return Expanded(
                          child: Column(
                            children: [
                              Container(
                                height: 5,
                                margin: const EdgeInsets.symmetric(horizontal: 2),
                                decoration: BoxDecoration(
                                  color: reached
                                      ? (rec.isCompleted
                                          ? LyColors.statusGreen
                                          : LyColors.champagneBrass)
                                      : LyColors.oakBorder,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                e.value.split(' ').first,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: reached
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: reached
                                      ? LyColors.espresso
                                      : LyColors.espressoMuted,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            _openUpdateDefectStatusDialog(context, pos, rec),
                        icon: const Icon(Icons.track_changes_rounded, size: 16),
                        label: Text(rec.isCompleted
                            ? 'Lihat / Ubah Catatan'
                            : 'Update Status / Resi'),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _stockScrollTabPill({
    required int index,
    required int activeIndex,
    required IconData icon,
    required String label,
  }) {
    final active = activeIndex == index;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: InkWell(
        onTap: () => setState(() => activeTab = index),
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: active ? LyColors.espresso : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 15,
                color: active ? LyColors.brassGlow : LyColors.espressoMuted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: active ? LyColors.alabaster : LyColors.espressoMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // TAB 2: HISTORICAL TRANSFER LANTAI (NAMA PENGGUNA, ITEM, QTY, REASON)
  // ===========================================================================
  Widget _buildFloorTransferHistoryView(
    BuildContext context,
    PosProvider pos,
    DateFormat df,
    bool isMobile,
  ) {
    final q = transferSearchCtrl.text.trim().toLowerCase();
    final filtered = pos.floorTransfers.where((t) {
      if (!transferPeriod.matches(t.createdAt)) return false;
      if (transferDirectionFilter == 'Lt1->Lt2' &&
          !(t.fromFloor == 'Lantai 1' && t.toFloor == 'Lantai 2')) {
        return false;
      }
      if (transferDirectionFilter == 'Lt2->Lt1' &&
          !(t.fromFloor == 'Lantai 2' && t.toFloor == 'Lantai 1')) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.userName.toLowerCase().contains(q) ||
          t.productName.toLowerCase().contains(q) ||
          t.productSku.toLowerCase().contains(q) ||
          t.variantLabel.toLowerCase().contains(q) ||
          t.reason.toLowerCase().contains(q) ||
          t.transferNo.toLowerCase().contains(q);
    }).toList();

    final totalQtyMoved = filtered.fold<int>(0, (s, t) => s + t.qty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 12 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Historical Transfer Lantai',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                        Text(
                          '${filtered.length} riwayat transfer • Total $totalQtyMoved pcs dipindahkan',
                          style: const TextStyle(
                              fontSize: 11.5, color: LyColors.espressoMuted),
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: () => _openTransferDialog(context, pos),
                      icon: const Icon(Icons.swap_horiz_rounded, size: 17),
                      label: const Text('+ Transfer Lantai'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DatePeriodFilterBar(
                  selection: transferPeriod,
                  compact: true,
                  onChanged: (next) => setState(() => transferPeriod = next),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: isMobile ? double.infinity : 290,
                      child: TextField(
                        controller: transferSearchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText:
                              'Cari nama pengguna, item, SKU, atau alasan...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          suffixIcon: transferSearchCtrl.text.isNotEmpty
                              ? IconButton(
                                  onPressed: () {
                                    transferSearchCtrl.clear();
                                    setState(() {});
                                  },
                                  icon:
                                      const Icon(Icons.close_rounded, size: 16),
                                )
                              : null,
                        ),
                      ),
                    ),
                    ChoiceChip(
                      label: const Text('Semua Arah',
                          style: TextStyle(fontSize: 11.5)),
                      selected: transferDirectionFilter == 'Semua',
                      onSelected: (_) =>
                          setState(() => transferDirectionFilter = 'Semua'),
                    ),
                    ChoiceChip(
                      label: const Text('Lt. 1 → Lt. 2',
                          style: TextStyle(fontSize: 11.5)),
                      selected: transferDirectionFilter == 'Lt1->Lt2',
                      onSelected: (_) =>
                          setState(() => transferDirectionFilter = 'Lt1->Lt2'),
                    ),
                    ChoiceChip(
                      label: const Text('Lt. 2 → Lt. 1',
                          style: TextStyle(fontSize: 11.5)),
                      selected: transferDirectionFilter == 'Lt2->Lt1',
                      onSelected: (_) =>
                          setState(() => transferDirectionFilter = 'Lt2->Lt1'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (filtered.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Belum ada riwayat transfer lantai untuk filter ini.',
                  style: TextStyle(color: LyColors.espressoMuted),
                ),
              ),
            ),
          )
        else
          ...filtered.map((t) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: LyColors.espresso,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${t.fromFloor} → ${t.toFloor}',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: LyColors.brassGlow,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${t.transferNo} • ${df.format(t.createdAt)}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: LyColors.espressoMuted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: LyColors.statusGreenBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Qty: ${t.qty} pcs',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: LyColors.statusGreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Item: ${t.productName} (${t.variantLabel})${t.productSku.isNotEmpty ? ' • ${t.productSku}' : ''}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Nama Pengguna: ${t.userName} (${t.userRole})',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: LyColors.champagneBrass,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: LyColors.warmCanvas,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: LyColors.oakBorder),
                        ),
                        child: Text(
                          'Reason / Alasan: ${t.reason}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: LyColors.espresso,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )),
      ],
    );
  }

  // ===========================================================================
  // TAB 3: MONITORING PEMESANAN / RESTOCK PO (KHUSUS SUPERVISOR - OWNER)
  // ===========================================================================
  void _openCreateRestockOrderDialog(
    BuildContext context,
    PosProvider pos, {
    Product? prefillProduct,
    ProductVariant? prefillVariant,
    int? prefillQty,
  }) {
    final prods = pos.products.where((p) => p.variants.isNotEmpty).toList();
    if (prods.isEmpty) return;

    Product selProd = prefillProduct ?? prods.first;
    ProductVariant selVar = prefillVariant ?? selProd.variants.first;
    String targetFloor = 'Lantai 1';
    final supplierCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '${prefillQty ?? 6}');
    final costCtrl =
        TextEditingController(text: selProd.costPrice.toStringAsFixed(0));
    final trackingCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    DateTime? expectedDate = DateTime.now().add(const Duration(days: 3));
    bool saving = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: LyColors.alabaster,
          title: const Text('Buat Pemesanan Restock (PO)'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey('po-prod-${selProd.id}'),
                    initialValue: selProd.id,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Produk (SKU)'),
                    items: prods
                        .map((p) => DropdownMenuItem(
                              value: p.id,
                              child: Text('${p.sku} — ${p.name}',
                                  overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      setS(() {
                        selProd = prods.firstWhere((p) => p.id == id);
                        selVar = selProd.variants.first;
                        costCtrl.text = selProd.costPrice.toStringAsFixed(0);
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    key: ValueKey('po-var-${selVar.id}'),
                    initialValue: selVar.id,
                    isExpanded: true,
                    decoration: const InputDecoration(
                        labelText: 'Varian (Stok Saat Ini)'),
                    items: selProd.variants
                        .map((v) => DropdownMenuItem(
                              value: v.id,
                              child: Text(
                                '${v.label} (Lt.1: ${v.stockFloor1} | Lt.2: ${v.stockFloor2})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                        .toList(),
                    onChanged: (id) {
                      if (id == null) return;
                      setS(() => selVar =
                          selProd.variants.firstWhere((v) => v.id == id));
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: supplierCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Supplier / Vendor',
                      hintText: 'Contoh: Atelier Nusantara Jakarta',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('po-fl-$targetFloor'),
                          initialValue: targetFloor,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Lantai Tujuan'),
                          items: const [
                            DropdownMenuItem(
                                value: 'Lantai 1', child: Text('Lantai 1')),
                            DropdownMenuItem(
                                value: 'Lantai 2', child: Text('Lantai 2')),
                          ],
                          onChanged: (v) =>
                              setS(() => targetFloor = v ?? 'Lantai 1'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: qtyCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Qty Pesan (pcs)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: costCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Harga Beli / HPP (Rp)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: expectedDate ?? DateTime.now(),
                              firstDate: DateTime.now()
                                  .subtract(const Duration(days: 1)),
                              lastDate:
                                  DateTime.now().add(const Duration(days: 365)),
                            );
                            if (picked != null) {
                              setS(() => expectedDate = picked);
                            }
                          },
                          icon: const Icon(Icons.event_outlined, size: 16),
                          label: Text(
                            expectedDate != null
                                ? 'ETA: ${DateFormat('dd MMM').format(expectedDate!)}'
                                : 'Est. Tiba',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: trackingCtrl,
                    decoration: const InputDecoration(
                      labelText: 'No. PO / Resi Supplier (Opsional)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Catatan Pemesanan',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setS(() => saving = true);
                      final err = await pos.createRestockOrder(
                        product: selProd,
                        variant: selVar,
                        targetFloor: targetFloor,
                        supplierName: supplierCtrl.text,
                        orderedQty: int.tryParse(qtyCtrl.text) ?? 0,
                        unitCost: double.tryParse(costCtrl.text),
                        expectedDate: expectedDate,
                        trackingNo: trackingCtrl.text,
                        note: noteCtrl.text,
                      );
                      if (err != null) {
                        setS(() => saving = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(err)));
                        }
                        return;
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'Pemesanan Restock (PO) berhasil ditambahkan ke Monitoring.'),
                          ),
                        );
                      }
                    },
              child: Text(saving ? 'Menyimpan...' : 'Simpan PO Restock'),
            ),
          ],
        ),
      ),
    );
  }

  void _openUpdateRestockOrderDialog(
    BuildContext context,
    PosProvider pos,
    RestockOrderRecord order,
  ) {
    String status = order.status;
    final recvCtrl = TextEditingController(
      text: '${order.receivedQty > 0 ? order.receivedQty : order.orderedQty}',
    );
    final trackCtrl = TextEditingController(text: order.trackingNo);
    final noteCtrl = TextEditingController(text: order.note);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: LyColors.alabaster,
          title: Text('Update Status ${order.poNumber}'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${order.productName} (${order.variantLabel}) • ${order.orderedQty} pcs → ${order.targetFloor}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey('po-upd-$status'),
                    initialValue: status,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Status PO'),
                    items: RestockOrderRecord.statusFlow
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) => setS(() => status = v ?? order.status),
                  ),
                  if (status == 'Diterima') ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: recvCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Qty Fisik Diterima (otomatis tambah stok)',
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: trackCtrl,
                    decoration:
                        const InputDecoration(labelText: 'No. Resi Pengiriman'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(labelText: 'Catatan'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                final err = await pos.updateRestockOrderStatus(
                  orderId: order.id,
                  newStatus: status,
                  receivedQty: int.tryParse(recvCtrl.text),
                  trackingNo: trackCtrl.text,
                  note: noteCtrl.text,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        err ??
                            (status == 'Diterima'
                                ? '${order.poNumber} diterima! Stok ${order.targetFloor} otomatis bertambah.'
                                : 'Status ${order.poNumber} diperbarui ke "$status".'),
                      ),
                    ),
                  );
                }
              },
              child: const Text('Simpan Status'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRestockOrderMonitoringView(
    BuildContext context,
    PosProvider pos,
    DateFormat df,
    bool isMobile,
  ) {
    final suggestions = pos.lowStockRestockSuggestions;
    final q = poSearchCtrl.text.trim().toLowerCase();
    final filteredOrders = pos.restockOrders.where((o) {
      if (!poPeriod.matches(o.orderedAt)) return false;
      if (poStatusFilter != 'Semua' && o.status != poStatusFilter) return false;
      if (q.isEmpty) return true;
      return o.poNumber.toLowerCase().contains(q) ||
          o.productName.toLowerCase().contains(q) ||
          o.productSku.toLowerCase().contains(q) ||
          o.supplierName.toLowerCase().contains(q) ||
          o.trackingNo.toLowerCase().contains(q) ||
          o.orderedBy.toLowerCase().contains(q);
    }).toList();

    final openCount = pos.restockOrders.where((o) => o.isOpen).length;
    final openBudget = pos.restockOrders
        .where((o) => o.isOpen)
        .fold<double>(0, (s, o) => s + o.estimatedTotalCost);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Banner Monitoring Khusus Supervisor & Owner
        Container(
          padding: EdgeInsets.all(isMobile ? 13 : 16),
          decoration: BoxDecoration(
            color: LyColors.espresso,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: LyColors.champagneBrass.withValues(alpha: 0.65),
            ),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MONITORING PEMESANAN RESTOCK • KHUSUS SUPERVISOR & OWNER',
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w800,
                      color: LyColors.brassGlow,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$openCount PO Aktif • Est. Modal Berjalan: ${LyFormat.rupiah(openBudget)}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: LyColors.alabaster,
                    ),
                  ),
                ],
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: LyColors.champagneBrass,
                  foregroundColor: LyColors.espressoDark,
                ),
                onPressed: () => _openCreateRestockOrderDialog(context, pos),
                icon: const Icon(Icons.add_shopping_cart_rounded, size: 17),
                label: const Text('Buat PO Restock'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Rekomendasi Pemesanan Relasional dari Stok Menipis
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 12 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Rekomendasi Pemesanan Otomatis (Relasional Stok Menipis: ${suggestions.length} varian)',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13.5),
                ),
                const SizedBox(height: 8),
                if (suggestions.isEmpty)
                  const Text(
                    'Seluruh stok varian dalam batas aman.',
                    style: TextStyle(color: LyColors.statusGreen, fontSize: 12),
                  )
                else
                  ...suggestions.take(5).map((s) => Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: LyColors.warmCanvas,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: LyColors.oakBorder),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${s.product.sku} • ${s.product.name} (${s.variant.label})',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  Text(
                                    'Stok: ${s.totalStock} pcs (Lt.1: ${s.variant.stockFloor1} | Lt.2: ${s.variant.stockFloor2}) • Sedang Dipesan: ${s.openOrderQty} pcs • Saran PO: +${s.suggestedOrderQty} pcs',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: LyColors.espressoMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () => _openCreateRestockOrderDialog(
                                context,
                                pos,
                                prefillProduct: s.product,
                                prefillVariant: s.variant,
                                prefillQty: s.suggestedOrderQty,
                              ),
                              child: const Text('Pesan PO',
                                  style: TextStyle(fontSize: 11.5)),
                            ),
                          ],
                        ),
                      )),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Filter & Search PO Restock
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 12 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DatePeriodFilterBar(
                  selection: poPeriod,
                  compact: true,
                  onChanged: (next) => setState(() => poPeriod = next),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ['Semua', ...RestockOrderRecord.statusFlow].map((st) {
                    return ChoiceChip(
                      label: Text(st, style: const TextStyle(fontSize: 11.5)),
                      selected: poStatusFilter == st,
                      onSelected: (_) => setState(() => poStatusFilter = st),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: poSearchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Cari No. PO, produk, SKU, supplier, atau resi...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    suffixIcon: poSearchCtrl.text.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              poSearchCtrl.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.close_rounded, size: 16),
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        if (filteredOrders.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Belum ada data pemesanan restock (PO) untuk filter ini.',
                  style: TextStyle(color: LyColors.espressoMuted),
                ),
              ),
            ),
          )
        else
          ...filteredOrders.map((o) {
            final isDone = o.isCompleted;
            final isCancel = o.isCancelled;
            final badgeBg = isDone
                ? LyColors.statusGreenBg
                : (isCancel ? LyColors.statusRedBg : LyColors.statusAmberBg);
            final badgeFg = isDone
                ? LyColors.statusGreen
                : (isCancel ? LyColors.statusRed : LyColors.statusAmber);
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${o.poNumber} • ${o.productSku} — ${o.productName}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            o.status,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: badgeFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Varian: ${o.variantLabel} • Qty Pesan: ${o.orderedQty} pcs${o.receivedQty > 0 ? ' (Diterima: ${o.receivedQty} pcs)' : ''} • Tujuan: ${o.targetFloor}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: LyColors.espressoMuted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Supplier: ${o.supplierName} • Est. Biaya: ${LyFormat.rupiah(o.estimatedTotalCost)} • Oleh: ${o.orderedBy}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: LyColors.champagneBrass,
                      ),
                    ),
                    if (o.trackingNo.isNotEmpty || o.expectedDate != null)
                      Text(
                        [
                          if (o.trackingNo.isNotEmpty) 'Resi: ${o.trackingNo}',
                          if (o.expectedDate != null)
                            'ETA: ${DateFormat('dd MMM yyyy').format(o.expectedDate!)}',
                          'Dipesan: ${df.format(o.orderedAt)}',
                        ].join(' • '),
                        style: const TextStyle(
                            fontSize: 11, color: LyColors.espressoMuted),
                      ),
                    const SizedBox(height: 8),
                    if (!isCancel)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: ((o.stageIndex + 1) / 4).clamp(0.25, 1.0),
                          minHeight: 7,
                          backgroundColor: LyColors.warmCanvas,
                          color: isDone
                              ? LyColors.statusGreen
                              : LyColors.champagneBrass,
                        ),
                      ),
                    if (o.isOpen) ...[
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: ElevatedButton.icon(
                          onPressed: () =>
                              _openUpdateRestockOrderDialog(context, pos, o),
                          icon: const Icon(Icons.update_rounded, size: 16),
                          label: const Text('Update Status / Terima'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
