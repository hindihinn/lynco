import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../services/report_export_service.dart';
import '../theme/app_theme.dart';

/// Dialog Pengaturan Shift, Supervisor & Modal Awal Kas (Opening Float)
void showShiftFloatDialog(BuildContext context, PosProvider pos) {
  String selShift = pos.shiftOptions.contains(pos.activeShift)
      ? pos.activeShift
      : pos.shiftOptions.first;
  String selCashier = pos.staffList.contains(pos.activeCashier)
      ? pos.activeCashier
      : pos.staffList.first;
  final supCtrl = TextEditingController(text: pos.activeSupervisor);
  final floatCtrl =
      TextEditingController(text: pos.openingCashFloat.round().toString());

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => AlertDialog(
        backgroundColor: LyColors.alabaster,
        title: const Text('Atur Shift & Modal Awal Kas (Float)'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  key: ValueKey('shift-opt-$selShift'),
                  initialValue: selShift,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Shift Operasional'),
                  items: pos.shiftOptions
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) =>
                      setModalState(() => selShift = v ?? selShift),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey('shift-cashier-$selCashier'),
                  initialValue: selCashier,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Nama Kasir'),
                  items: pos.staffList
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (v) =>
                      setModalState(() => selCashier = v ?? selCashier),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: supCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Nama Supervisor / Kepala Toko'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: floatCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Modal Awal Kas di Laci (Rp)',
                    prefixText: 'Rp ',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [500000, 1000000, 1500000, 2000000].map((val) {
                    return ActionChip(
                      label: Text(LyFormat.rupiah(val)),
                      onPressed: () =>
                          setModalState(() => floatCtrl.text = val.toString()),
                    );
                  }).toList(),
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
            onPressed: () {
              final floatVal = double.tryParse(
                    floatCtrl.text.replaceAll(RegExp(r'[^0-9.]'), ''),
                  ) ??
                  pos.openingCashFloat;
              pos.setShiftConfig(
                shift: selShift,
                cashier: selCashier,
                supervisor: supCtrl.text.trim(),
                openingFloat: floatVal,
              );
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('Info shift & modal awal kas diperbarui.')),
              );
            },
            child: const Text('Simpan Shift'),
          ),
        ],
      ),
    ),
  );
}

/// Dialog Catat Pengeluaran Kasir (Petty Cash) langsung dari Laporan Harian / Buku Kas
void showPettyCashDialog(
  BuildContext context,
  PosProvider pos, {
  DateTime? targetDate,
  String defaultSource = 'Kas Tunai',
}) {
  final effectiveDate = targetDate ?? DateTime.now();
  final receiptCtrl = TextEditingController(
    text: pos.suggestExpenseReceiptNo(effectiveDate),
  );
  final titleCtrl = TextEditingController();
  final amountCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  String category = 'Perlengkapan Toko';
  String source = defaultSource;

  const categories = [
    'Perlengkapan Toko',
    'Konsumsi & Pantry',
    'ATK & Kasir',
    'Packaging Butik',
    'Dekorasi & Display',
    'Operasional',
    'Utilitas',
    'Gaji & Bonus',
    'Marketing',
    'Lainnya',
  ];

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => AlertDialog(
        backgroundColor: LyColors.alabaster,
        title: const Text('Catat Pengeluaran Kasir (Petty Cash)'),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: receiptCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'No. Bukti (Contoh: PC-261208-01)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Keterangan Pengeluaran',
                    hintText: 'Contoh: Beli kertas thermal struk / air galon',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey('pc-cat-$category'),
                  initialValue: category,
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Kategori Biaya'),
                  items: categories
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) =>
                      setModalState(() => category = v ?? 'Perlengkapan Toko'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  key: ValueKey('pc-src-$source'),
                  initialValue: source,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Sumber Dana'),
                  items: const [
                    DropdownMenuItem(
                        value: 'Kas Tunai', child: Text('Kas Tunai (Laci Kasir)')),
                    DropdownMenuItem(
                        value: 'Rekening BCA', child: Text('Rekening BCA')),
                  ],
                  onChanged: (v) =>
                      setModalState(() => source = v ?? 'Kas Tunai'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Nominal (Rp)',
                    prefixText: 'Rp ',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: noteCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Catatan (Opsional)'),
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
              final now = DateTime.now();
              final when = DateTime(
                effectiveDate.year,
                effectiveDate.month,
                effectiveDate.day,
                now.hour,
                now.minute,
              );
              final err = await pos.addExpense(
                receiptNo: receiptCtrl.text.trim(),
                title: titleCtrl.text.trim(),
                category: category,
                amount: double.tryParse(
                        amountCtrl.text.replaceAll(RegExp(r'[^0-9.]'), '')) ??
                    0,
                source: source,
                note: noteCtrl.text.trim(),
                createdAt: when,
              );
              if (err != null) {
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
                      content: Text('Pengeluaran petty cash berhasil dicatat.')),
                );
              }
            },
            child: const Text('Simpan Pengeluaran'),
          ),
        ],
      ),
    ),
  );
}

/// Dialog Export Laporan (Excel .xlsx, PDF .pdf, CSV & Ringkasan Teks WhatsApp)
void showExportClosingDialog({
  required BuildContext context,
  required DailyReportExportPayload payload,
  required String csvContent,
  required String summaryText,
  required String docNo,
}) {
  bool exportingExcel = false;
  bool exportingPdf = false;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => DefaultTabController(
        length: 2,
        child: Dialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
          backgroundColor: LyColors.alabaster,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640, maxHeight: 680),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 8, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Tarik & Export Laporan Keuangan',
                              style: GoogleFonts.cormorantGaramond(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '$docNo • Excel (.xlsx) & PDF (.pdf)',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: LyColors.champagneBrass,
                                fontWeight: FontWeight.w700,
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
                ),

                // Direct File Download / Share Action Bar (Excel .xlsx & PDF .pdf)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: LyColors.statusGreen,
                          foregroundColor: LyColors.pureWhite,
                        ),
                        onPressed: exportingExcel
                            ? null
                            : () async {
                                setModalState(() => exportingExcel = true);
                                try {
                                  final path =
                                      await ReportExportService.exportExcelFile(
                                          payload);
                                  if (ctx.mounted) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                            'File Excel tersimpan: $path'),
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (ctx.mounted) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(
                                          content:
                                              Text('Gagal export Excel: $e')),
                                    );
                                  }
                                } finally {
                                  if (ctx.mounted) {
                                    setModalState(
                                        () => exportingExcel = false);
                                  }
                                }
                              },
                        icon: const Icon(Icons.table_chart_outlined, size: 17),
                        label: Text(exportingExcel
                            ? 'Membuat Excel...'
                            : 'Tarik Excel (.xlsx)'),
                      ),
                      ElevatedButton.icon(
                        onPressed: exportingPdf
                            ? null
                            : () async {
                                setModalState(() => exportingPdf = true);
                                try {
                                  await ReportExportService.exportPdfFile(
                                    payload,
                                    openPrintPreview: true,
                                  );
                                } catch (e) {
                                  if (ctx.mounted) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(
                                          content:
                                              Text('Gagal membuat PDF: $e')),
                                    );
                                  }
                                } finally {
                                  if (ctx.mounted) {
                                    setModalState(() => exportingPdf = false);
                                  }
                                }
                              },
                        icon: const Icon(Icons.picture_as_pdf_outlined,
                            size: 17),
                        label: Text(exportingPdf
                            ? 'Membuat PDF...'
                            : 'Cetak / Simpan PDF'),
                      ),
                      OutlinedButton.icon(
                        onPressed: exportingPdf
                            ? null
                            : () async {
                                setModalState(() => exportingPdf = true);
                                try {
                                  await ReportExportService.exportPdfFile(
                                    payload,
                                    openPrintPreview: false,
                                  );
                                } catch (e) {
                                  if (ctx.mounted) {
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(
                                          content:
                                              Text('Gagal bagikan PDF: $e')),
                                    );
                                  }
                                } finally {
                                  if (ctx.mounted) {
                                    setModalState(() => exportingPdf = false);
                                  }
                                }
                              },
                        icon: const Icon(Icons.share_outlined, size: 16),
                        label: const Text('Bagikan PDF'),
                      ),
                    ],
                  ),
                ),

                const TabBar(
                  labelColor: LyColors.espresso,
                  indicatorColor: LyColors.champagneBrass,
                  tabs: [
                    Tab(text: 'Ringkasan WhatsApp'),
                    Tab(text: 'Teks CSV'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _exportPreviewPane(
                        ctx: ctx,
                        content: summaryText,
                        buttonLabel: 'Salin Ringkasan WhatsApp',
                        successMsg:
                            'Ringkasan laporan berhasil disalin ke clipboard.',
                      ),
                      _exportPreviewPane(
                        ctx: ctx,
                        content: csvContent,
                        buttonLabel: 'Salin Data CSV',
                        successMsg: 'Data CSV berhasil disalin ke clipboard.',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget _exportPreviewPane({
  required BuildContext ctx,
  required String content,
  required String buttonLabel,
  required String successMsg,
}) {
  return Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      children: [
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: LyColors.pureWhite,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: LyColors.oakBorder),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                content,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  height: 1.4,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: content));
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx)
                    .showSnackBar(SnackBar(content: Text(successMsg)));
              }
            },
            icon: const Icon(Icons.copy_rounded, size: 17),
            label: Text(buttonLabel),
          ),
        ),
      ],
    ),
  );
}

/// Dialog Input Manual Jumlah Lembar Pecahan Uang
void showDenominationInputDialog(
  BuildContext context,
  PosProvider pos,
  int denom,
) {
  final ctrl = TextEditingController(
    text: (pos.cashOpnameCounts[denom] ?? 0).toString(),
  );
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: LyColors.alabaster,
      title: Text('Pecahan ${LyFormat.rupiah(denom)}'),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'Jumlah Lembar di Laci Kasir',
          suffixText: 'lembar',
        ),
        onSubmitted: (v) {
          pos.setCashDenominationCount(denom, int.tryParse(v) ?? 0);
          Navigator.pop(ctx);
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: () {
            pos.setCashDenominationCount(denom, int.tryParse(ctrl.text) ?? 0);
            Navigator.pop(ctx);
          },
          child: const Text('Terapkan'),
        ),
      ],
    ),
  );
}

/// Dialog Detail Riwayat Laporan Tutup Kasir Tersimpan
void showSavedClosingDetailDialog(
  BuildContext context,
  DailyClosingReport r,
) {
  final df = DateFormat('dd MMM yyyy • HH:mm');
  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      backgroundColor: LyColors.alabaster,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 620),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.documentNo,
                          style: GoogleFonts.cormorantGaramond(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${df.format(r.createdAt)} • ${r.floor}',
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
              const Divider(height: 18),
              _detailRow('Shift', r.shiftName),
              _detailRow('Kasir / Supervisor', '${r.cashierName} / ${r.supervisorName}'),
              _detailRow('Penjualan Kotor', LyFormat.rupiah(r.grossSales)),
              _detailRow('Total Diskon', '-${LyFormat.rupiah(r.totalDiscount)}'),
              _detailRow('Penjualan Bersih', LyFormat.rupiah(r.netSales)),
              const Divider(height: 16),
              _detailRow('Modal Awal (Float)', LyFormat.rupiah(r.openingFloat)),
              _detailRow('Penjualan Tunai', LyFormat.rupiah(r.cashSales)),
              _detailRow('Petty Cash Tunai', '-${LyFormat.rupiah(r.cashExpenses)}'),
              _detailRow('Kas Seharusnya', LyFormat.rupiah(r.expectedCash)),
              _detailRow('Uang Fisik (Actual)', LyFormat.rupiah(r.actualCash)),
              _detailRow(
                'Selisih (${r.reconciliationStatus})',
                LyFormat.rupiah(r.cashDifference),
              ),
              _detailRow(
                'Disetor ke Owner / Bank',
                LyFormat.rupiah(r.depositToOwner),
                bold: true,
              ),
              if (r.cashierNotes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: LyColors.pureWhite,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: LyColors.oakBorder),
                  ),
                  child: Text(
                    'Catatan: ${r.cashierNotes}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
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

Widget _detailRow(String k, String v, {bool bold = false}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            k,
            style: TextStyle(
              fontSize: 12.5,
              color: bold ? LyColors.espresso : LyColors.espressoMuted,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          v,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}
