import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../services/printer_service.dart';
import '../services/report_export_service.dart';
import '../theme/app_theme.dart';
import '../widgets/add_product_modal.dart';
import '../widgets/date_period_filter_bar.dart';
import '../widgets/fluted_wood_painter.dart';
import '../widgets/stock_matrix_modal.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  int activeTab = 0; // 0 = Daftar Stock Barang (SKU Baru), 1 = History Barang Masuk
  String incomingFilter = 'Produk Baru';
  DatePeriodSelection incomingPeriod = const DatePeriodSelection();
  final TextEditingController catalogSearchCtrl = TextEditingController();
  CatalogSearchMode catalogSearchMode = CatalogSearchMode.all;
  String catalogCategoryFilter = 'Semua';
  String catalogDiscountFilter = 'Semua'; // Semua, Diskon, Normal
  bool isExportingExcel = false;
  final TextEditingController historySearchCtrl = TextEditingController();

  @override
  void dispose() {
    catalogSearchCtrl.dispose();
    historySearchCtrl.dispose();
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
          SnackBar(
            content: Text('Excel Inventory relasional tersimpan: $path'),
          ),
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

  void _showHangtagDialog(
    BuildContext context,
    Product p,
    PosProvider pos,
  ) {
    final settings = pos.settings;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        backgroundColor: LyColors.alabaster,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                  decoration: BoxDecoration(
                    color: LyColors.pureWhite,
                    borderRadius: BorderRadius.circular(16),
                    border:
                        Border.all(color: LyColors.champagneBrass, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: LyColors.espresso.withValues(alpha: 0.08),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    children: [
                      // Brass hangtag eyelet
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: LyColors.alabaster,
                          border: Border.all(
                            color: LyColors.champagneBrass,
                            width: 2.2,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      LyBrandLogo(
                        name: settings.storeName,
                        tagline: settings.tagline,
                        fontSize: 30,
                        centered: true,
                        logoBytes: settings.logoBytes,
                        logoUrl: settings.logoUrl,
                      ),
                      const Divider(height: 24, color: LyColors.oakBorder),
                      Text(
                        p.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: LyColors.warmCanvas,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${p.sku} • ${p.category.toUpperCase()}',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: LyColors.espressoMuted,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (p.hasDiscount) ...[
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              LyFormat.rupiah(p.price),
                              style: const TextStyle(
                                fontSize: 14,
                                color: LyColors.espressoMuted,
                                decoration: TextDecoration.lineThrough,
                                decorationThickness: 2,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: LyColors.statusRedBg,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'SALE -${p.discountPercent.toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: LyColors.statusRed,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          LyFormat.rupiah(p.effectivePrice),
                          style: GoogleFonts.cormorantGaramond(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                            color: LyColors.espressoDark,
                          ),
                        ),
                      ] else
                        Text(
                          LyFormat.rupiah(p.price),
                          style: GoogleFonts.cormorantGaramond(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      const SizedBox(height: 8),
                      const Icon(Icons.qr_code_2_rounded,
                          size: 58, color: LyColors.espresso),
                      const SizedBox(height: 4),
                      Text(
                        '${p.uniqueColors.length} Warna • ${p.uniqueSizes.join(", ")}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: LyColors.espressoMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      showPrinterActionDialog(
                        context: context,
                        pos: pos,
                        title: 'Print Hangtag (BT / Wi-Fi)',
                        hangtagProduct: p,
                      );
                    },
                    icon: const Icon(Icons.print_outlined, size: 17),
                    label: const Text('Print Hangtag (BT / Wi-Fi)'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Tutup Pratinjau'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openEditPriceDialog(BuildContext context, PosProvider pos, Product p) {
    final priceCtrl = TextEditingController(text: p.price.toStringAsFixed(0));
    final discCtrl = TextEditingController(
      text: p.hasDiscount ? p.discountPrice!.toStringAsFixed(0) : '',
    );
    final costCtrl =
        TextEditingController(text: p.costPrice.toStringAsFixed(0));

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final pr = double.tryParse(priceCtrl.text) ?? 0;
          final dp = double.tryParse(discCtrl.text.trim());
          final cp = double.tryParse(costCtrl.text) ?? 0;
          final hasDisc = dp != null && dp > 0 && pr > 0 && dp < pr;
          final eff = hasDisc ? dp : pr;
          final margin = eff > 0 ? ((eff - cp) / eff) * 100 : 0.0;
          final discPct = hasDisc ? ((pr - dp) / pr) * 100 : 0.0;

          return AlertDialog(
            backgroundColor: LyColors.alabaster,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(
              'Atur Harga & Diskon Hangtag',
              style: GoogleFonts.cormorantGaramond(
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: SizedBox(
              width: 400,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${p.sku} — ${p.name}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: priceCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setS(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Harga Awal (Rp)',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: discCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setS(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Harga Diskon / Hangtag (Rp)',
                        hintText: 'Kosongkan untuk menghapus diskon',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: costCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setS(() {}),
                      decoration: const InputDecoration(
                        labelText: 'HPP / Modal (Rp)',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: LyColors.warmCanvas,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: LyColors.oakBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasDisc
                                ? 'Pratinjau Hangtag: ${LyFormat.rupiah(pr)} (dicoret) → ${LyFormat.rupiah(dp)} (-${discPct.toStringAsFixed(0)}%)'
                                : 'Pratinjau Hangtag: Harga Normal ${LyFormat.rupiah(pr)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Estimasi Margin P&L: ${margin.toStringAsFixed(1)}% (Laba ${LyFormat.rupiah(eff - cp)}/pcs)',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: margin >= 0
                                  ? LyColors.statusGreen
                                  : LyColors.statusRed,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              if (p.hasDiscount)
                TextButton(
                  onPressed: () {
                    discCtrl.clear();
                    setS(() {});
                  },
                  child: const Text('Hapus Diskon'),
                ),
              OutlinedButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Batal'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final newPrice = double.tryParse(priceCtrl.text) ?? 0;
                  final rawDisc = discCtrl.text.trim();
                  final newDisc =
                      rawDisc.isEmpty ? null : double.tryParse(rawDisc);
                  final newCost = double.tryParse(costCtrl.text) ?? p.costPrice;

                  if (newPrice <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Harga awal harus > Rp 0.')),
                    );
                    return;
                  }
                  if (newDisc != null &&
                      (newDisc <= 0 || newDisc >= newPrice)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                            'Harga diskon harus > Rp 0 dan di bawah Harga Awal.'),
                      ),
                    );
                    return;
                  }
                  await pos.updateProductPricing(
                    productId: p.id,
                    price: newPrice,
                    discountPrice: newDisc,
                    costPrice: newCost < 0 ? 0 : newCost,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          newDisc != null
                              ? 'Harga diskon "${p.name}" diperbarui (${LyFormat.rupiah(newDisc)}).'
                              : 'Harga "${p.name}" diperbarui ke harga normal.',
                        ),
                      ),
                    );
                  }
                },
                child: const Text('Simpan Harga'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _thumb(Product p) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 52,
        height: 64,
        color: LyColors.lightOak,
        child: p.localImageBytes != null
            ? Image.memory(p.localImageBytes!, fit: BoxFit.cover)
            : (p.imageUrl != null && p.imageUrl!.isNotEmpty
                ? Image.network(
                    p.imageUrl!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.checkroom_rounded,
                      color: LyColors.champagneBrass,
                    ),
                  )
                : const Icon(
                    Icons.checkroom_rounded,
                    color: LyColors.champagneBrass,
                  )),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final width = MediaQuery.of(context).size.width;
    final isMobile = width < 760;

    final filteredProducts = pos.products.where((p) {
      if (catalogCategoryFilter != 'Semua' &&
          p.category != catalogCategoryFilter) {
        return false;
      }
      if (catalogDiscountFilter == 'Diskon' && !p.hasDiscount) return false;
      if (catalogDiscountFilter == 'Normal' && p.hasDiscount) return false;
      return catalogSearchMode.matches(p, catalogSearchCtrl.text);
    }).toList();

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
                  'Stock Barang (SKU Baru & Katalog)',
                  style: GoogleFonts.cormorantGaramond(
                    fontSize: isMobile ? 24 : 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text(
                  'Tambah produk dengan SKU baru, kelola harga/diskon hangtag & cari berdasarkan nama atau kode SKU.',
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
                      isExportingExcel ? 'Mengekspor...' : 'Excel Inventory',
                    ),
                  ),
                if (pos.canManageProducts)
                  ElevatedButton.icon(
                    onPressed: () => showDialog(
                      context: context,
                      builder: (_) => const AddProductModal(),
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('+ Barang SKU Baru'),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 2-Tab Switcher: Stock Barang (SKU Baru) vs History Barang Masuk
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: LyColors.warmCanvas,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: LyColors.oakBorder),
          ),
          child: Row(
            children: [
              _catalogTabPill(
                index: 0,
                icon: Icons.style_outlined,
                label: isMobile
                    ? 'Stock Barang (${pos.products.length})'
                    : 'Daftar Stock Barang & Katalog (${pos.products.length})',
              ),
              _catalogTabPill(
                index: 1,
                icon: Icons.history_rounded,
                label: isMobile
                    ? 'History Masuk (${pos.incomingProductHistory.length})'
                    : 'History Barang Baru & Masuk (${pos.incomingProductHistory.length})',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (activeTab == 0) ...[
          // Opsi Pencarian Katalog (Nama: Depan / Tengah / Akhir & Kode SKU) + Filter
          Card(
            child: Padding(
              padding: EdgeInsets.all(isMobile ? 12 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    key: const Key('catalog-search-field'),
                    controller: catalogSearchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: switch (catalogSearchMode) {
                        CatalogSearchMode.prefix =>
                          'Cari nama produk diawali... (misal: Aurelia)',
                        CatalogSearchMode.middle =>
                          'Cari kata di tengah nama... (misal: Pleated)',
                        CatalogSearchMode.suffix =>
                          'Cari nama produk diakhiri... (misal: Dress)',
                        CatalogSearchMode.sku =>
                          'Cari Kode SKU / Stock Code... (misal: LY-DRS-001)',
                        CatalogSearchMode.all =>
                          'Cari nama produk (depan/tengah/akhir) atau kode SKU...',
                      },
                      prefixIcon: const Icon(Icons.search_rounded, size: 19),
                      suffixIcon: catalogSearchCtrl.text.isNotEmpty
                          ? IconButton(
                              onPressed: () {
                                catalogSearchCtrl.clear();
                                setState(() {});
                              },
                              icon: const Icon(Icons.close_rounded, size: 17),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(height: 9),
                  const Text(
                    'Mode Pencarian:',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: LyColors.espressoMuted,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: CatalogSearchMode.values.map((m) {
                      return ChoiceChip(
                        label: Text(m.label,
                            style: const TextStyle(fontSize: 11.5)),
                        selected: catalogSearchMode == m,
                        onSelected: (_) =>
                            setState(() => catalogSearchMode = m),
                      );
                    }).toList(),
                  ),
                  const Divider(height: 16),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ...['Semua', 'Fashion', 'Bags', 'Shoes'].map((cat) {
                        return ChoiceChip(
                          label: Text(cat,
                              style: const TextStyle(fontSize: 11.5)),
                          selected: catalogCategoryFilter == cat,
                          onSelected: (_) =>
                              setState(() => catalogCategoryFilter = cat),
                        );
                      }),
                      const SizedBox(width: 6),
                      ...['Semua', 'Diskon', 'Normal'].map((df) {
                        return FilterChip(
                          label: Text(
                            df == 'Semua'
                                ? 'Semua Harga'
                                : (df == 'Diskon'
                                    ? 'Sedang Diskon'
                                    : 'Harga Normal'),
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: catalogDiscountFilter == df,
                          onSelected: (_) =>
                              setState(() => catalogDiscountFilter = df),
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Menampilkan ${filteredProducts.length} dari ${pos.products.length} SKU (${catalogSearchMode.label})',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: LyColors.champagneBrass,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        if (activeTab == 1)
          _buildIncomingHistoryView(pos, isMobile)
        else if (filteredProducts.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                children: [
                  const Icon(Icons.search_off_rounded,
                      size: 36, color: LyColors.champagneBrass),
                  const SizedBox(height: 8),
                  const Text(
                    'Tidak ada produk yang cocok dengan pencarian / filter katalog.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: LyColors.espressoMuted),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () {
                      catalogSearchCtrl.clear();
                      setState(() {
                        catalogSearchMode = CatalogSearchMode.all;
                        catalogCategoryFilter = 'Semua';
                        catalogDiscountFilter = 'Semua';
                      });
                    },
                    child: const Text('Reset Pencarian & Filter'),
                  ),
                ],
              ),
            ),
          )
        // Mobile & Tablet Portrait: Luxury Card View
        else if (isMobile)
          ...filteredProducts.map((p) {
            final f1 = p.totalStockForFloor('Lantai 1');
            final f2 = p.totalStockForFloor('Lantai 2');
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _thumb(p),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    p.sku,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: LyColors.champagneBrass,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: LyColors.warmCanvas,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      p.category,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                p.name,
                                style: GoogleFonts.cormorantGaramond(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  height: 1.1,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  if (p.hasDiscount) ...[
                                    Text(
                                      LyFormat.rupiah(p.price),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: LyColors.espressoMuted,
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                    Text(
                                      LyFormat.rupiah(p.effectivePrice),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                        color: LyColors.statusRed,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 5, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: LyColors.statusRedBg,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        '-${p.discountPercent.toStringAsFixed(0)}%',
                                        style: const TextStyle(
                                          fontSize: 9.5,
                                          fontWeight: FontWeight.w800,
                                          color: LyColors.statusRed,
                                        ),
                                      ),
                                    ),
                                  ] else
                                    Text(
                                      LyFormat.rupiah(p.price),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  if (pos.canManageProducts) ...[
                                    Text(
                                      'HPP ${LyFormat.rupiah(p.costPrice)}',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: LyColors.espressoMuted,
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: LyColors.statusGreenBg,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        'Margin ${p.marginPercent.toStringAsFixed(1)}%',
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: LyColors.statusGreen,
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 16),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Stok: ${p.totalStock} pcs (Lt.1: $f1 | Lt.2: $f2)',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: LyColors.espressoMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (pos.canManageProducts)
                              TextButton(
                                onPressed: () =>
                                    _openEditPriceDialog(context, pos, p),
                                child: const Text('Diskon'),
                              ),
                            TextButton(
                              onPressed: () => showDialog(
                                context: context,
                                builder: (_) =>
                                    StockMatrixModal(initialProduct: p),
                              ),
                              child: const Text('+ Stok'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  _showHangtagDialog(context, p, pos),
                              child: const Text('Hangtag'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          })
        // Wide Tablet: Clean DataTable
        else
          Card(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                dataRowMinHeight: 62,
                dataRowMaxHeight: 72,
                headingRowColor:
                    const WidgetStatePropertyAll(LyColors.warmCanvas),
                columns: [
                  const DataColumn(label: Text('SKU')),
                  const DataColumn(label: Text('Produk')),
                  const DataColumn(label: Text('Kategori')),
                  if (pos.canManageProducts)
                    const DataColumn(label: Text('HPP')),
                  const DataColumn(label: Text('Harga Jual')),
                  if (pos.canManageProducts)
                    const DataColumn(label: Text('Margin')),
                  const DataColumn(label: Text('Total Stok')),
                  const DataColumn(label: Text('Aksi')),
                ],
                rows: filteredProducts.map((p) {
                  return DataRow(
                    cells: [
                      DataCell(Text(p.sku,
                          style: const TextStyle(fontWeight: FontWeight.w600))),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(width: 36, height: 44, child: _thumb(p)),
                            const SizedBox(width: 10),
                            Text(p.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                      DataCell(Text(p.category)),
                      if (pos.canManageProducts)
                        DataCell(Text(LyFormat.rupiah(p.costPrice))),
                      DataCell(
                        p.hasDiscount
                            ? Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    LyFormat.rupiah(p.price),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: LyColors.espressoMuted,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        LyFormat.rupiah(p.effectivePrice),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: LyColors.statusRed,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        '-${p.discountPercent.toStringAsFixed(0)}%',
                                        style: const TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: LyColors.statusRed,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              )
                            : Text(
                                LyFormat.rupiah(p.price),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                      ),
                      if (pos.canManageProducts)
                        DataCell(
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: LyColors.statusGreenBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${p.marginPercent.toStringAsFixed(1)}%',
                              style: const TextStyle(
                                color: LyColors.statusGreen,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      DataCell(Text(
                          '${p.totalStock} pcs (${p.variants.length} var)')),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (pos.canManageProducts)
                              TextButton(
                                onPressed: () =>
                                    _openEditPriceDialog(context, pos, p),
                                child: const Text('Diskon'),
                              ),
                            TextButton(
                              onPressed: () => showDialog(
                                context: context,
                                builder: (_) =>
                                    StockMatrixModal(initialProduct: p),
                              ),
                              child: const Text('+ Stok'),
                            ),
                            TextButton(
                              onPressed: () =>
                                  _showHangtagDialog(context, p, pos),
                              child: const Text('Hangtag'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ),
      ],
    );
  }

  Widget _catalogTabPill({
    required int index,
    required IconData icon,
    required String label,
  }) {
    final active = activeTab == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => activeTab = index),
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            color: active ? LyColors.espresso : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active ? LyColors.brassGlow : LyColors.espressoMuted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: active ? LyColors.alabaster : LyColors.espressoMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIncomingHistoryView(PosProvider pos, bool isMobile) {
    final df = DateFormat('dd MMM yyyy, HH:mm');
    final allIncoming = pos.incomingProductHistory
        .where((m) => incomingPeriod.matches(m.createdAt))
        .toList();
    final newProducts =
        allIncoming.where((m) => m.mutationType == 'Produk Baru').toList();
    final restocks =
        allIncoming.where((m) => m.mutationType == 'Stok Masuk').toList();
    final totalPcsIn = allIncoming.fold<int>(
        0, (s, m) => s + (m.qtyChange > 0 ? m.qtyChange : 0));

    final q = historySearchCtrl.text.trim().toLowerCase();
    final filtered = allIncoming.where((m) {
      final matchType = switch (incomingFilter) {
        'Produk Baru' => m.mutationType == 'Produk Baru',
        'Stok Masuk' => m.mutationType == 'Stok Masuk',
        'Transfer Masuk' => m.mutationType == 'Transfer Masuk',
        _ => true,
      };
      if (!matchType) return false;
      if (q.isEmpty) return true;
      return m.productName.toLowerCase().contains(q) ||
          m.variantLabel.toLowerCase().contains(q) ||
          m.note.toLowerCase().contains(q) ||
          m.actorName.toLowerCase().contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Boutique Summary Banner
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
            spacing: 16,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'RINGKASAN PENAMBAHAN & PRODUK MASUK',
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                      color: LyColors.brassGlow,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${newProducts.length} Produk Baru  •  ${restocks.length} Kali Restock  •  +$totalPcsIn pcs Masuk',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: LyColors.alabaster,
                    ),
                  ),
                ],
              ),
              Text(
                '${incomingPeriod.label()} • ${filtered.length} catatan',
                style: TextStyle(
                  fontSize: 11.5,
                  color: LyColors.lightOak.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Filter Tanggal + Tipe & Search
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 12 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Periode Tanggal Produk Masuk',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: LyColors.espressoMuted,
                  ),
                ),
                const SizedBox(height: 6),
                DatePeriodFilterBar(
                  selection: incomingPeriod,
                  compact: true,
                  onChanged: (next) => setState(() => incomingPeriod = next),
                ),
                const Divider(height: 18),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    'Semua Masuk',
                    'Produk Baru',
                    'Stok Masuk',
                    'Transfer Masuk',
                  ].map((f) {
                    return ChoiceChip(
                      label: Text(f, style: const TextStyle(fontSize: 11.5)),
                      selected: incomingFilter == f,
                      onSelected: (_) => setState(() => incomingFilter = f),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: historySearchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Cari nama produk, SKU, petugas, atau catatan...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    suffixIcon: historySearchCtrl.text.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              historySearchCtrl.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.close_rounded, size: 16),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                if (filtered.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 22),
                    child: Center(
                      child: Text(
                        'Belum ada riwayat penambahan produk atau stok masuk.',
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
                    itemBuilder: (_, idx) {
                      final m = filtered[idx];
                      final isNew = m.mutationType == 'Produk Baru';
                      final bg =
                          isNew ? LyColors.espresso : LyColors.statusGreenBg;
                      final fg =
                          isNew ? LyColors.brassGlow : LyColors.statusGreen;
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 10, horizontal: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 19,
                              backgroundColor: bg,
                              child: Icon(
                                isNew
                                    ? Icons.fiber_new_rounded
                                    : Icons.add_box_outlined,
                                size: 18,
                                color: fg,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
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
                                          color: bg,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          m.mutationType,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: fg,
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
                                  '+${m.qtyChange} pcs',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                    color: LyColors.statusGreen,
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
                    },
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
