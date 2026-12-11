import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../services/report_export_service.dart';
import '../theme/app_theme.dart';
import '../widgets/date_period_filter_bar.dart';

/// Menu Khusus Stock Opname & Historical Audit (Sesi 2 Item 5)
/// Dilengkapi form Stock Opname Fisik, History Audit, Search, Filter Tanggal/Lantai/Status,
/// Verifikasi Owner/Supervisor, serta Ekspor Excel Inventory (Sup–Owner).
class StockOpnameScreen extends StatefulWidget {
  const StockOpnameScreen({super.key});

  @override
  State<StockOpnameScreen> createState() => _StockOpnameScreenState();
}

class _StockOpnameScreenState extends State<StockOpnameScreen> {
  DatePeriodSelection auditPeriod = const DatePeriodSelection();
  String floorFilter = 'Semua';
  String statusFilter = 'Semua'; // Semua, Menunggu Audit, Disetujui
  final TextEditingController searchCtrl = TextEditingController();
  bool isExportingExcel = false;

  @override
  void dispose() {
    searchCtrl.dispose();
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
    final modalSearchCtrl = TextEditingController();
    final noteCtrl = TextEditingController(
      text:
          'Stock Opname Fisik oleh ${pos.activeCashier} (${pos.currentRole})',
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
          final q = modalSearchCtrl.text.trim().toLowerCase();
          final filteredRows = <({Product p, ProductVariant v})>[];
          for (final p in pos.products) {
            if (selectedCat != 'Semua' && p.category != selectedCat) continue;
            for (final v in p.variants) {
              if (q.isNotEmpty) {
                final hit = p.name.toLowerCase().contains(q) ||
                    p.sku.toLowerCase().contains(q) ||
                    v.label.toLowerCase().contains(q) ||
                    (v.skuVariant ?? '').toLowerCase().contains(q);
                if (!hit) continue;
              }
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
              constraints: const BoxConstraints(maxWidth: 680, maxHeight: 700),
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
                      spacing: 6,
                      runSpacing: 6,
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
                        const SizedBox(width: 4),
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
                    const SizedBox(height: 8),
                    TextField(
                      controller: modalSearchCtrl,
                      onChanged: (_) => setModalState(() {}),
                      decoration: const InputDecoration(
                        isDense: true,
                        hintText: 'Cari nama produk, SKU, warna, atau ukuran...',
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                      ),
                    ),
                    const SizedBox(height: 8),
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
                                        '${row.p.sku} • ${row.p.name}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                      Text(
                                        '${row.v.label} • Sistem: $sys pcs${diff != 0 ? ' (${diff > 0 ? '+' : ''}$diff)' : ''}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: diff == 0
                                              ? LyColors.espressoMuted
                                              : LyColors.statusAmber,
                                          fontWeight: diff == 0
                                              ? FontWeight.w400
                                              : FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: act > 0
                                          ? () => setModalState(() {
                                                actualCounts[row.v.id] =
                                                    act - 1;
                                              })
                                          : null,
                                      icon: const Icon(
                                          Icons.remove_circle_outline_rounded,
                                          size: 20),
                                    ),
                                    SizedBox(
                                      width: 30,
                                      child: Text(
                                        '$act',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800),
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
                        labelText: 'Catatan Stock Opname',
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            diffItems == 0
                                ? '${filteredRows.length} varian dicek • Semua sesuai'
                                : '$diffItems varian ada selisih',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: diffItems == 0
                                  ? LyColors.statusGreen
                                  : LyColors.statusAmber,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: saving ? null : () => Navigator.pop(ctx),
                          child: const Text('Batal'),
                        ),
                        const SizedBox(width: 6),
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
                                        content: Text(
                                          res.adjustedCount == 0
                                              ? 'Opname $selectedFloor selesai (${res.checkedCount} varian sesuai).'
                                              : 'Opname selesai: ${res.adjustedCount} varian disesuaikan & masuk antrean Audit.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                          icon: const Icon(Icons.check_rounded, size: 17),
                          label: Text(
                              saving ? 'Menyimpan...' : 'Simpan Opname'),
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

  void _openAuditDetailDialog(
    BuildContext context,
    StockOpnameAuditRecord audit,
  ) {
    final df = DateFormat('dd MMM yyyy, HH:mm');
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: LyColors.alabaster,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 620),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Detail Audit ${audit.auditNo}',
                            style: GoogleFonts.cormorantGaramond(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${audit.floor} • ${audit.categoryFilter} • ${df.format(audit.conductedAt)}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: LyColors.espressoMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const Divider(height: 16),
                Expanded(
                  child: ListView.separated(
                    itemCount: audit.items.length,
                    separatorBuilder: (_, __) => const Divider(height: 10),
                    itemBuilder: (_, idx) {
                      final it = audit.items[idx];
                      final v = it.variance;
                      return Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  it.productName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5),
                                ),
                                Text(
                                  it.variantLabel,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: LyColors.espressoMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            'Sistem: ${it.systemQty} → Fisik: ${it.actualQty}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: v == 0
                                  ? LyColors.statusGreenBg
                                  : LyColors.statusAmberBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              v == 0 ? 'Cocok' : '${v > 0 ? '+' : ''}$v',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: v == 0
                                    ? LyColors.statusGreen
                                    : LyColors.statusAmber,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Tutup'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openApproveAuditDialog(
    BuildContext context,
    PosProvider pos,
    StockOpnameAuditRecord audit,
  ) {
    final pinCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LyColors.alabaster,
        title: Text('Verifikasi Audit ${audit.auditNo}'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Petugas: ${audit.conductedBy} (${audit.conductedRole}) • ${audit.discrepancyCount} selisih dari ${audit.totalVariantsChecked} varian.',
                style: const TextStyle(
                    fontSize: 12, color: LyColors.espressoMuted),
              ),
              if (!pos.canAuthorizeReturVoid) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: pinCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'PIN Owner / Supervisor / Manager',
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Catatan Verifikasi Auditor',
                  hintText: 'Contoh: Sudah dicek fisik rak, selisih disetujui',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final err = await pos.approveStockOpnameAudit(
                auditId: audit.id,
                supervisorPin:
                    pos.canAuthorizeReturVoid ? null : pinCtrl.text.trim(),
                auditNote: noteCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      err ?? 'Audit ${audit.auditNo} berhasil diverifikasi.',
                    ),
                  ),
                );
              }
            },
            child: const Text('Setujui & Verifikasi'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final df = DateFormat('dd MMM yyyy, HH:mm');
    final isMobile = MediaQuery.of(context).size.width < 600;

    final q = searchCtrl.text.trim().toLowerCase();
    final filtered = pos.stockOpnameAudits.where((a) {
      if (!auditPeriod.matches(a.conductedAt)) return false;
      if (floorFilter != 'Semua' && a.floor != floorFilter) return false;
      if (statusFilter != 'Semua' && a.auditStatus != statusFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      final inMeta = a.auditNo.toLowerCase().contains(q) ||
          a.conductedBy.toLowerCase().contains(q) ||
          a.floor.toLowerCase().contains(q) ||
          a.note.toLowerCase().contains(q) ||
          (a.auditedBy ?? '').toLowerCase().contains(q);
      final inItems = a.items.any((it) =>
          it.productName.toLowerCase().contains(q) ||
          it.variantLabel.toLowerCase().contains(q));
      return inMeta || inItems;
    }).toList();

    final pendingCount =
        pos.stockOpnameAudits.where((a) => !a.isApproved).length;
    final approvedCount =
        pos.stockOpnameAudits.where((a) => a.isApproved).length;

    return ListView(
      padding: EdgeInsets.all(isMobile ? 14 : 20),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Stock Opname & Historical Audit',
                  style: GoogleFonts.cormorantGaramond(
                    fontSize: isMobile ? 25 : 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text(
                  'Cek fisik stok baju, tas & sepatu per lantai serta pantau riwayat audit untuk verifikasi Owner/Supervisor.',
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
                        isExportingExcel ? 'Mengekspor...' : 'Excel Opname'),
                  ),
                ElevatedButton.icon(
                  onPressed: () => _openStockOpnameDialog(context, pos),
                  icon: const Icon(Icons.fact_check_outlined, size: 18),
                  label: const Text('Mulai Stock Opname'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),

        // KPI Summary Banner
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
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'RINGKASAN AUDIT STOCK OPNAME',
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w800,
                      color: LyColors.brassGlow,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${pos.stockOpnameAudits.length} Sesi Opname • $pendingCount Menunggu Verifikasi • $approvedCount Disetujui',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: LyColors.alabaster,
                    ),
                  ),
                ],
              ),
              Text(
                'Menampilkan ${filtered.length} riwayat',
                style: TextStyle(
                  fontSize: 11.5,
                  color: LyColors.lightOak.withValues(alpha: 0.85),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Search & Filter Card
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 12 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Filter Periode, Lantai & Status Audit Opname',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: LyColors.espressoMuted,
                  ),
                ),
                const SizedBox(height: 6),
                DatePeriodFilterBar(
                  selection: auditPeriod,
                  compact: true,
                  onChanged: (next) => setState(() => auditPeriod = next),
                ),
                const Divider(height: 16),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ...['Semua', 'Lantai 1', 'Lantai 2'].map((fl) => ChoiceChip(
                          label: Text(fl == 'Semua' ? 'Semua Lantai' : fl,
                              style: const TextStyle(fontSize: 11.5)),
                          selected: floorFilter == fl,
                          onSelected: (_) => setState(() => floorFilter = fl),
                        )),
                    const SizedBox(width: 6),
                    ...['Semua', 'Menunggu Audit', 'Disetujui']
                        .map((st) => FilterChip(
                              label: Text(
                                st == 'Semua' ? 'Semua Status' : st,
                                style: const TextStyle(fontSize: 11),
                              ),
                              selected: statusFilter == st,
                              onSelected: (_) =>
                                  setState(() => statusFilter = st),
                            )),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: searchCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText:
                        'Cari No. Audit, petugas, auditor, produk, atau catatan...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    suffixIcon: searchCtrl.text.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              searchCtrl.clear();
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
        const SizedBox(height: 12),

        if (filtered.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Belum ada riwayat Audit Stock Opname untuk filter ini.',
                  style: TextStyle(color: LyColors.espressoMuted),
                ),
              ),
            ),
          )
        else
          ...filtered.map((a) => Card(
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
                              '${a.auditNo} • ${a.floor} (${a.categoryFilter})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: a.isApproved
                                  ? LyColors.statusGreenBg
                                  : LyColors.statusAmberBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              a.auditStatus,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: a.isApproved
                                    ? LyColors.statusGreen
                                    : LyColors.statusAmber,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Petugas: ${a.conductedBy} (${a.conductedRole}) • ${df.format(a.conductedAt)}',
                        style: const TextStyle(
                            fontSize: 11.5, color: LyColors.espressoMuted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Dicek: ${a.totalVariantsChecked} varian • Selisih: ${a.discrepancyCount} varian (Netto: ${a.totalQtyVariance >= 0 ? '+' : ''}${a.totalQtyVariance} pcs)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: a.discrepancyCount == 0
                              ? LyColors.statusGreen
                              : LyColors.statusAmber,
                        ),
                      ),
                      if (a.note.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          'Catatan: ${a.note}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: LyColors.espressoMuted,
                          ),
                        ),
                      ],
                      if (a.isApproved && a.auditedBy != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Diaudit & Disetujui oleh: ${a.auditedBy}${a.auditNote != null ? ' — ${a.auditNote}' : ''}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: LyColors.statusGreen,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.end,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () =>
                                _openAuditDetailDialog(context, a),
                            icon: const Icon(Icons.list_alt_rounded, size: 16),
                            label: const Text('Detail Varian'),
                          ),
                          if (!a.isApproved)
                            ElevatedButton.icon(
                              onPressed: () =>
                                  _openApproveAuditDialog(context, pos, a),
                              icon:
                                  const Icon(Icons.verified_rounded, size: 16),
                              label: const Text('Verifikasi Audit'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              )),
      ],
    );
  }
}
