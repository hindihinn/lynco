import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../services/report_export_service.dart';
import '../theme/app_theme.dart';
import '../widgets/daily_closing_widgets.dart';
import '../widgets/date_period_filter_bar.dart';
import '../widgets/fluted_wood_painter.dart';

class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends State<FinanceScreen> {
  int activeTab = 0; // 0 = Laporan Kasir Harian, 1 = Review Keuangan & P&L Periode
  String floorFilter = 'Semua';
  DateTime selectedDate = DateTime.now();
  DateTimeRange? dailyPeriodRange;
  DatePeriodSelection pnlPeriod =
      const DatePeriodSelection(preset: DatePeriodPreset.thisMonth);
  late final TextEditingController notesCtrl;
  bool isSavingClosing = false;

  @override
  void initState() {
    super.initState();
    notesCtrl = TextEditingController(
      text: context.read<PosProvider>().closingNotes,
    );
  }

  @override
  void dispose() {
    notesCtrl.dispose();
    super.dispose();
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _normalizePaymentLabel(String raw) {
    if (raw == 'Debit/EDC' || raw == 'Kartu EDC') return 'Kartu EDC';
    return raw;
  }

  Future<void> _pickReportDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
    );
    if (picked != null) {
      setState(() {
        selectedDate = picked;
        dailyPeriodRange = null;
      });
    }
  }

  Future<void> _pickDailyDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
      initialDateRange: dailyPeriodRange ??
          DateTimeRange(
            start: selectedDate.subtract(const Duration(days: 6)),
            end: selectedDate.isAfter(now) ? now : selectedDate,
          ),
      helpText: 'Pilih Periode Review Laporan Kasir',
      saveText: 'Terapkan',
    );
    if (picked != null) {
      setState(() {
        dailyPeriodRange = picked;
        selectedDate = picked.end;
      });
    }
  }

  bool _matchesDailySelection(DateTime dt) {
    if (dailyPeriodRange == null) return _isSameDay(dt, selectedDate);
    final start = DateTime(
      dailyPeriodRange!.start.year,
      dailyPeriodRange!.start.month,
      dailyPeriodRange!.start.day,
    );
    final end = DateTime(
      dailyPeriodRange!.end.year,
      dailyPeriodRange!.end.month,
      dailyPeriodRange!.end.day,
      23,
      59,
      59,
      999,
    );
    return !dt.isBefore(start) && !dt.isAfter(end);
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final width = MediaQuery.of(context).size.width;
    final isMobile = width < 600;

    final showPnl = pos.canViewProfitLoss;
    final effectiveTab = (!showPnl && activeTab == 1) ? 0 : activeTab;

    return ListView(
      padding: EdgeInsets.all(isMobile ? 12 : 20),
      children: [
        // Top Mode Switcher: Laporan Kasir Harian vs Laba Rugi (P&L) Bulanan
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            if (showPnl)
              SegmentedButton<int>(
                segments: [
                  ButtonSegment(
                    value: 0,
                    icon: const Icon(Icons.assignment_turned_in_outlined,
                        size: 16),
                    label: Text(
                        isMobile ? 'Kasir Harian' : 'Laporan Kasir Harian'),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: const Icon(Icons.analytics_outlined, size: 16),
                    label: Text(isMobile
                        ? 'Laba Rugi P&L'
                        : 'Laba Rugi (P&L) Bulanan'),
                  ),
                ],
                selected: {effectiveTab},
                onSelectionChanged: (s) => setState(() => activeTab = s.first),
              )
            else
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: LyColors.warmCanvas,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: LyColors.oakBorder),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.assignment_turned_in_outlined,
                        size: 16, color: LyColors.champagneBrass),
                    SizedBox(width: 7),
                    Text(
                      'Laporan Tutup Kasir Harian',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: LyColors.espresso,
                      ),
                    ),
                  ],
                ),
              ),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(
                  value: 'Semua',
                  label: Text(isMobile ? 'Semua' : 'Semua Lantai'),
                ),
                ButtonSegment(
                  value: 'Lantai 1',
                  label: Text(isMobile ? 'Lt. 1' : 'Lantai 1'),
                ),
                ButtonSegment(
                  value: 'Lantai 2',
                  label: Text(isMobile ? 'Lt. 2' : 'Lantai 2'),
                ),
              ],
              selected: {floorFilter},
              onSelectionChanged: (s) => setState(() => floorFilter = s.first),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (effectiveTab == 0)
          _buildDailyClosingView(context, pos, width, isMobile)
        else
          _buildMonthlyPnlView(context, pos, isMobile),
      ],
    );
  }

  // ===========================================================================
  // TAB 1: LAPORAN KEUANGAN & PENUTUPAN KASIR HARIAN (SESUAI EXCEL LY & CO.)
  // ===========================================================================
  Widget _buildDailyClosingView(
    BuildContext context,
    PosProvider pos,
    double width,
    bool isMobile,
  ) {
    final dfDate = DateFormat('dd MMM yyyy');
    final dfTime = DateFormat('HH:mm');
    final docNo = pos.generateClosingDocumentNo(selectedDate);

    // Filter transactions for selected date or period range + floor + status Selesai
    final dayTx = pos.transactions.where((t) {
      if (t.status != 'Selesai') return false;
      if (!_matchesDailySelection(t.createdAt)) return false;
      if (floorFilter != 'Semua' && t.floor != floorFilter) return false;
      return true;
    }).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final allValidTx = pos.transactions.where((t) {
      if (t.status != 'Selesai') return false;
      if (floorFilter != 'Semua' && t.floor != floorFilter) return false;
      return true;
    }).toList();

    // Filter petty cash expenses for selected date or period range
    final dayAllExpenses = pos.expenses
        .where((e) => _matchesDailySelection(e.createdAt))
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final dayCashExpenses =
        dayAllExpenses.where((e) => e.isCashDrawer).toList();

    final dailyPeriodLabel = dailyPeriodRange == null
        ? dfDate.format(selectedDate)
        : '${dfDate.format(dailyPeriodRange!.start)} - ${dfDate.format(dailyPeriodRange!.end)}';

    DailyReportExportPayload buildExportPayload() => DailyReportExportPayload(
          settings: pos.settings,
          documentNo: docNo,
          reportDate: selectedDate,
          floorFilter: floorFilter,
          shiftName: pos.activeShift,
          cashierName: pos.activeCashier,
          supervisorName: pos.activeSupervisor,
          openingFloat: pos.openingCashFloat,
          dayTransactions: dayTx,
          allCompletedTransactions: allValidTx,
          dayCashExpenses: dayCashExpenses,
          allExpenses: pos.expenses,
          products: pos.products,
          cashOpnameCounts: Map<int, int>.from(pos.cashOpnameCounts),
          cashierNotes: notesCtrl.text.trim(),
          periodLabel: dailyPeriodLabel,
        );

    // Flatten transaction line items for Table 1 (Rincian Transaksi Harian)
    final flatItems = <({
      int no,
      TransactionRecord tx,
      TransactionItemRecord item,
    })>[];
    int seq = 1;
    for (final tx in dayTx) {
      for (final item in tx.items) {
        flatItems.add((no: seq++, tx: tx, item: item));
      }
    }

    // Core KPI calculations matching Excel formulas
    final grossSales = dayTx.fold<double>(0, (s, t) => s + t.subtotal);
    final totalDiscount = dayTx.fold<double>(0, (s, t) => s + t.totalDiscount);
    final netSales = dayTx.fold<double>(0, (s, t) => s + t.netBeforeTax);
    final totalTaxDay = dayTx.fold<double>(0, (s, t) => s + t.taxAmount);
    final totalQtySold =
        flatItems.fold<int>(0, (s, e) => s + e.item.qty);
    final cashExpensesTotal =
        dayCashExpenses.fold<double>(0, (s, e) => s + e.amount);

    // Payment method summary (Bagian 3 — mendukung Split Payment secara akurat)
    const paymentMethods = ['Tunai', 'QRIS', 'Kartu EDC', 'Transfer Bank'];
    final paymentCounts = <String, int>{for (final m in paymentMethods) m: 0};
    final paymentTotals = <String, double>{for (final m in paymentMethods) m: 0};
    for (final tx in dayTx) {
      for (final entry in tx.paymentBreakdown.entries) {
        final key = _normalizePaymentLabel(entry.key);
        paymentCounts[key] = (paymentCounts[key] ?? 0) + 1;
        paymentTotals[key] = (paymentTotals[key] ?? 0) + entry.value;
      }
    }
    final totalReceivedAll =
        paymentTotals.values.fold<double>(0, (s, v) => s + v);
    final cashSalesToday = paymentTotals['Tunai'] ?? 0;

    // Opname & Cash Drawer Reconciliation (Bagian 4)
    final openingFloat = pos.openingCashFloat;
    final expectedCash = openingFloat + cashSalesToday - cashExpensesTotal;
    final actualCash = pos.actualCashTotal;
    final cashDiff = actualCash - expectedCash;
    final reconStatus = DailyClosingReport.computeStatus(cashDiff);
    final depositToOwner =
        (actualCash - openingFloat).clamp(0, double.infinity).toDouble();

    // Category Summary (Bagian 5)
    final catQty = <String, int>{};
    final catNet = <String, double>{};
    for (final row in flatItems) {
      final cat = row.item.category.isNotEmpty
          ? row.item.category
          : (pos.products
                  .where((p) => p.id == row.item.productId)
                  .firstOrNull
                  ?.category ??
              'Fashion');
      catQty[cat] = (catQty[cat] ?? 0) + row.item.qty;
      catNet[cat] = (catNet[cat] ?? 0) + row.item.netTotal;
    }
    final totalCatSales = catNet.values.fold<double>(0, (s, v) => s + v);

    // Hourly sales distribution (Bagian 6)
    final hourlyTotals = <int, double>{};
    for (final tx in dayTx) {
      final h = tx.createdAt.hour;
      hourlyTotals[h] = (hourlyTotals[h] ?? 0) + tx.totalAmount;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // =====================================================================
        // KOP LAPORAN RESMI LY & CO. BOUTIQUE + DATE PICKER + METADATA SHIFT
        // =====================================================================
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: LyColors.champagneBrass.withValues(alpha: 0.65),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              FlutedWoodBox(
                showBrassTrim: true,
                padding: EdgeInsets.all(isMobile ? 14 : 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                            LyBrandLogo(
                              name: pos.settings.storeName,
                              tagline:
                                  'LAPORAN KEUANGAN & PENUTUPAN KASIR HARIAN',
                              fontSize: isMobile ? 25 : 30,
                              logoBytes: pos.settings.logoBytes,
                              logoUrl: pos.settings.logoUrl,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${pos.settings.address}  •  IG: ${pos.settings.instagram}  •  Telp: ${pos.settings.phone}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: LyColors.espressoMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        // Date Selector & Export
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                color: LyColors.pureWhite,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: LyColors.oakBorder),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => setState(() {
                                      dailyPeriodRange = null;
                                      selectedDate = selectedDate
                                          .subtract(const Duration(days: 1));
                                    }),
                                    icon: const Icon(Icons.chevron_left_rounded,
                                        size: 20),
                                  ),
                                  InkWell(
                                    onTap: _pickReportDate,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 8),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.calendar_today_rounded,
                                            size: 14,
                                            color: LyColors.champagneBrass,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            dailyPeriodLabel,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    onPressed: () => setState(() {
                                      dailyPeriodRange = null;
                                      selectedDate = selectedDate
                                          .add(const Duration(days: 1));
                                    }),
                                    icon: const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 20),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(40, 40),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                backgroundColor: dailyPeriodRange != null
                                    ? LyColors.espresso
                                    : LyColors.pureWhite,
                                foregroundColor: dailyPeriodRange != null
                                    ? LyColors.brassGlow
                                    : LyColors.espresso,
                              ),
                              onPressed: _pickDailyDateRange,
                              icon:
                                  const Icon(Icons.date_range_rounded, size: 15),
                              label: Text(
                                dailyPeriodRange != null ? 'Ubah Periode' : 'Periode',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            if (dailyPeriodRange != null)
                              TextButton(
                                onPressed: () =>
                                    setState(() => dailyPeriodRange = null),
                                child: const Text('Mode Harian',
                                    style: TextStyle(fontSize: 11.5)),
                              ),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(44, 40),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              onPressed: () {
                                pos.setClosingNotes(notesCtrl.text);
                                final csv = pos.buildDailyClosingCsv(
                                  reportDate: selectedDate,
                                  floorFilter: floorFilter,
                                  dayTx: dayTx,
                                  dayCashExpenses: dayCashExpenses,
                                );
                                final wa = pos.buildDailyClosingSummaryText(
                                  reportDate: selectedDate,
                                  floorFilter: floorFilter,
                                  dayTx: dayTx,
                                  dayCashExpenses: dayCashExpenses,
                                );
                                showExportClosingDialog(
                                  context: context,
                                  payload: buildExportPayload(),
                                  csvContent: csv,
                                  summaryText: wa,
                                  docNo: docNo,
                                );
                              },
                              icon: const Icon(Icons.download_rounded,
                                  size: 16),
                              label: const Text('Excel / PDF'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Shift Metadata Strip (No. Dokumen, Shift, Kasir, Supervisor, Float)
              Container(
                width: double.infinity,
                color: LyColors.pureWhite,
                padding: EdgeInsets.all(isMobile ? 12 : 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 14,
                      runSpacing: 8,
                      children: [
                        _metaPill('No. Dokumen', docNo),
                        _metaPill('Shift', pos.activeShift),
                        _metaPill('Kasir', pos.activeCashier),
                        _metaPill('Supervisor', pos.activeSupervisor),
                        _metaPill(
                          'Modal Awal (Float)',
                          LyFormat.rupiah(openingFloat),
                          highlight: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: () => showShiftFloatDialog(context, pos),
                        icon: const Icon(Icons.tune_rounded, size: 15),
                        label: const Text('Ubah Shift, Supervisor & Modal Awal'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // =====================================================================
        // 5 KPI SUMMARY STRIP (PERSIS ROW 9-10 EXCEL)
        // =====================================================================
        LayoutBuilder(
          builder: (_, c) {
            final cols =
                c.maxWidth >= 960 ? 5 : (c.maxWidth >= 600 ? 3 : (c.maxWidth >= 360 ? 2 : 1));
            return GridView.count(
              crossAxisCount: cols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: cols == 1 ? 3.2 : (cols == 2 ? 1.75 : 1.6),
              children: [
                _kpiCard(
                  'Penjualan Kotor',
                  LyFormat.rupiah(grossSales),
                  '$totalQtySold pcs • ${dayTx.length} Trx',
                  LyColors.espresso,
                ),
                _kpiCard(
                  'Total Diskon / Promo',
                  LyFormat.rupiah(totalDiscount),
                  'Member & Voucher',
                  LyColors.dustyRose,
                ),
                _kpiCard(
                  'Penjualan Bersih',
                  LyFormat.rupiah(netSales),
                  totalTaxDay > 0
                      ? '+ PPN ${LyFormat.rupiah(totalTaxDay)}'
                      : 'Net Sales Hari Ini',
                  LyColors.champagneBrass,
                ),
                _kpiCard(
                  'Pengeluaran Kasir',
                  LyFormat.rupiah(cashExpensesTotal),
                  '${dayCashExpenses.length} Item Petty Cash',
                  LyColors.statusRed,
                ),
                _kpiCard(
                  'Saldo Kas Seharusnya',
                  LyFormat.rupiah(expectedCash),
                  'Float + Tunai − Keluar',
                  LyColors.statusGreen,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // =====================================================================
        // BAGIAN 1: RINCIAN TRANSAKSI PENJUALAN HARIAN
        // =====================================================================
        _sectionCard(
          number: '1',
          title: 'RINCIAN TRANSAKSI PENJUALAN HARIAN',
          trailing: Text(
            '${dayTx.length} Transaksi • $totalQtySold pcs',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: LyColors.champagneBrass,
            ),
          ),
          child: flatItems.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'Belum ada transaksi penjualan selesai pada tanggal ini.',
                    style: TextStyle(color: LyColors.espressoMuted),
                  ),
                )
              : width >= 760
                  ? _buildSalesTableWide(flatItems, dfTime, totalQtySold,
                      totalDiscount, netSales, dayTx.length)
                  : _buildSalesCardsMobile(flatItems, dfTime, totalQtySold,
                      totalDiscount, netSales, dayTx.length),
        ),
        const SizedBox(height: 16),

        // =====================================================================
        // BAGIAN 2: RINCIAN PENGELUARAN KASIR (PETTY CASH / KAS KELUAR)
        // =====================================================================
        _sectionCard(
          number: '2',
          title: 'RINCIAN PENGELUARAN KASIR (PETTY CASH)',
          trailing: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(40, 34),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            onPressed: () => showPettyCashDialog(
              context,
              pos,
              targetDate: selectedDate,
            ),
            icon: const Icon(Icons.add_rounded, size: 16),
            label: const Text('Catat Petty Cash', style: TextStyle(fontSize: 12)),
          ),
          child: dayAllExpenses.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Belum ada pengeluaran kasir tercatat pada tanggal ini.',
                    style: TextStyle(color: LyColors.espressoMuted),
                  ),
                )
              : Column(
                  children: [
                    ...dayAllExpenses.asMap().entries.map((entry) {
                      final idx = entry.key + 1;
                      final e = entry.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: LyColors.alabaster,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: LyColors.oakBorder),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 13,
                              backgroundColor: LyColors.dustyRoseSoft,
                              child: Text(
                                '$idx',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: LyColors.espresso,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    e.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${dfTime.format(e.createdAt)} • ${e.receiptNo.isEmpty ? '-' : e.receiptNo} • ${e.category} • ${e.source}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: LyColors.espressoMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '-${LyFormat.rupiah(e.amount)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: LyColors.statusRed,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                    const Divider(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'TOTAL PENGELUARAN KAS TUNAI (${dayCashExpenses.length} Item)',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                        Text(
                          LyFormat.rupiah(cashExpensesTotal),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: LyColors.statusRed,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 16),

        // =====================================================================
        // BAGIAN 3 & 4: METODE PEMBAYARAN + OPNAME KAS FISIK & REKONSILIASI
        // =====================================================================
        LayoutBuilder(
          builder: (_, c) {
            final sideBySide = c.maxWidth >= 880;
            final leftColumn = Column(
              children: [
                _buildPaymentSummaryCard(
                  paymentMethods,
                  paymentCounts,
                  paymentTotals,
                  totalReceivedAll,
                  dayTx.length,
                ),
                const SizedBox(height: 16),
                _buildCategorySummaryCard(catQty, catNet, totalCatSales, totalQtySold),
              ],
            );
            final rightColumn = _buildOpnameReconciliationCard(
              context: context,
              pos: pos,
              openingFloat: openingFloat,
              cashSalesToday: cashSalesToday,
              cashExpensesTotal: cashExpensesTotal,
              expectedCash: expectedCash,
              actualCash: actualCash,
              cashDiff: cashDiff,
              reconStatus: reconStatus,
              depositToOwner: depositToOwner,
            );

            if (sideBySide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: leftColumn),
                  const SizedBox(width: 14),
                  Expanded(flex: 6, child: rightColumn),
                ],
              );
            }
            return Column(
              children: [
                leftColumn,
                const SizedBox(height: 16),
                rightColumn,
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // =====================================================================
        // BAGIAN 6: ANALISIS VISUAL PENJUALAN HARIAN
        // =====================================================================
        _sectionCard(
          number: '6',
          title: 'ANALISIS VISUAL PENJUALAN HARIAN',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Proporsi Penerimaan per Metode Bayar',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  height: 18,
                  child: totalReceivedAll <= 0
                      ? Container(color: LyColors.warmCanvas)
                      : Row(
                          children: paymentMethods.map((m) {
                            final val = paymentTotals[m] ?? 0;
                            if (val <= 0) return const SizedBox.shrink();
                            return Expanded(
                              flex: (val * 100 ~/ totalReceivedAll).clamp(1, 100),
                              child: Container(color: _paymentColor(m)),
                            );
                          }).toList(),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: paymentMethods.map((m) {
                  final val = paymentTotals[m] ?? 0;
                  final pct = totalReceivedAll > 0
                      ? (val / totalReceivedAll) * 100
                      : 0.0;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: _paymentColor(m),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '$m (${pct.toStringAsFixed(1)}%)',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              const Text(
                'Distribusi Transaksi per Jam Operasional',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 10),
              if (hourlyTotals.isEmpty)
                const Text(
                  'Grafik jam operasional akan muncul setelah ada transaksi di tanggal ini.',
                  style: TextStyle(fontSize: 12, color: LyColors.espressoMuted),
                )
              else
                _buildHourlyBars(hourlyTotals),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // =====================================================================
        // BAGIAN 7: CATATAN KASIR, PENGESAHAN & SIMPAN TUTUP SHIFT
        // =====================================================================
        _sectionCard(
          number: '7',
          title: 'CATATAN KASIR & PENGESAHAN PENUTUPAN SHIFT',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: notesCtrl,
                maxLines: 3,
                onChanged: pos.setClosingNotes,
                decoration: const InputDecoration(
                  labelText: 'Catatan Kasir (Settlement EDC, QRIS, Mutasi Bank)',
                ),
              ),
              const SizedBox(height: 14),
              // 3 Signature Blocks (Kasir, Supervisor, Owner)
              LayoutBuilder(
                builder: (_, c) {
                  final cols = c.maxWidth >= 600 ? 3 : 1;
                  final boxes = [
                    _signatureBox(
                      'Dibuat Oleh (Kasir)',
                      pos.activeCashier,
                      pos.activeShift,
                    ),
                    _signatureBox(
                      'Diperiksa Oleh (Supervisor)',
                      pos.activeSupervisor,
                      'Kepala Toko / Store Leader',
                    ),
                    _signatureBox(
                      'Disetujui Oleh (Owner / Finance)',
                      pos.settings.ownerName,
                      pos.settings.storeName,
                    ),
                  ];
                  return GridView.builder(
                    itemCount: boxes.length,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: 106,
                    ),
                    itemBuilder: (_, idx) => boxes[idx],
                  );
                },
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  ElevatedButton.icon(
                    onPressed: isSavingClosing
                        ? null
                        : () async {
                            setState(() => isSavingClosing = true);
                            try {
                              final saved = await pos.saveDailyClosingReport(
                                reportDate: selectedDate,
                                floorFilter: floorFilter,
                                grossSales: grossSales,
                                totalDiscount: totalDiscount,
                                netSales: netSales,
                                cashSales: cashSalesToday,
                                cashExpenses: cashExpensesTotal,
                                notes: notesCtrl.text,
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Laporan ${saved.documentNo} tersimpan (${saved.reconciliationStatus}).',
                                    ),
                                  ),
                                );
                              }
                            } finally {
                              if (mounted) {
                                setState(() => isSavingClosing = false);
                              }
                            }
                          },
                    icon: const Icon(Icons.task_alt_rounded, size: 18),
                    label: Text(
                      isSavingClosing
                          ? 'Menyimpan...'
                          : 'Simpan Laporan Tutup Kasir',
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      pos.setClosingNotes(notesCtrl.text);
                      final csv = pos.buildDailyClosingCsv(
                        reportDate: selectedDate,
                        floorFilter: floorFilter,
                        dayTx: dayTx,
                        dayCashExpenses: dayCashExpenses,
                      );
                      final wa = pos.buildDailyClosingSummaryText(
                        reportDate: selectedDate,
                        floorFilter: floorFilter,
                        dayTx: dayTx,
                        dayCashExpenses: dayCashExpenses,
                      );
                      showExportClosingDialog(
                        context: context,
                        payload: buildExportPayload(),
                        csvContent: csv,
                        summaryText: wa,
                        docNo: docNo,
                      );
                    },
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                    label: const Text('Tarik Excel (.xlsx) & PDF'),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Riwayat Laporan Tutup Kasir Tersimpan
        if (pos.dailyClosings.isNotEmpty) ...[
          const SizedBox(height: 16),
          _sectionCard(
            number: '★',
            title: 'RIWAYAT LAPORAN TUTUP KASIR TERSIMPAN (${pos.dailyClosings.length})',
            child: Column(
              children: pos.dailyClosings.map((r) {
                final isBalanced = r.cashDifference.round() == 0;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: LyColors.alabaster,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: LyColors.oakBorder),
                  ),
                  child: ListTile(
                    onTap: () => showSavedClosingDetailDialog(context, r),
                    title: Text(
                      '${r.documentNo} • ${r.cashierName}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: Text(
                      '${dfDate.format(r.reportDate)} • ${r.floor} • Net: ${LyFormat.rupiah(r.netSales)} • Setor: ${LyFormat.rupiah(r.depositToOwner)}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isBalanced
                            ? LyColors.statusGreenBg
                            : LyColors.statusAmberBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        isBalanced ? 'BALANCE' : r.reconciliationStatus.split(' ').first,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: isBalanced
                              ? LyColors.statusGreen
                              : LyColors.statusAmber,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSalesTableWide(
    List<({int no, TransactionRecord tx, TransactionItemRecord item})> rows,
    DateFormat dfTime,
    int totalQty,
    double totalDisc,
    double totalNet,
    int txCount,
  ) {
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columnSpacing: 16,
            headingRowColor: const WidgetStatePropertyAll(LyColors.warmCanvas),
            columns: const [
              DataColumn(label: Text('No')),
              DataColumn(label: Text('Waktu')),
              DataColumn(label: Text('No. Struk')),
              DataColumn(label: Text('Kode SKU')),
              DataColumn(label: Text('Nama Produk & Varian')),
              DataColumn(label: Text('Kategori')),
              DataColumn(label: Text('Qty'), numeric: true),
              DataColumn(label: Text('Harga'), numeric: true),
              DataColumn(label: Text('Diskon'), numeric: true),
              DataColumn(label: Text('Subtotal Bersih'), numeric: true),
              DataColumn(label: Text('Metode')),
            ],
            rows: rows.map((r) {
              return DataRow(
                cells: [
                  DataCell(Text('${r.no}')),
                  DataCell(Text(dfTime.format(r.tx.createdAt))),
                  DataCell(Text(r.tx.invoiceNo,
                      style: const TextStyle(fontWeight: FontWeight.w600))),
                  DataCell(Text(r.item.sku.isEmpty ? '-' : r.item.sku)),
                  DataCell(Text(
                      '${r.item.productName} - ${r.item.colorName} (${r.item.sizeLabel})')),
                  DataCell(Text(r.item.category)),
                  DataCell(Text('${r.item.qty}')),
                  DataCell(Text(LyFormat.rupiah(r.item.unitPrice))),
                  DataCell(Text(LyFormat.rupiah(r.item.discountAmount))),
                  DataCell(Text(
                    LyFormat.rupiah(r.item.netTotal),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  )),
                  DataCell(Text(_normalizePaymentLabel(r.tx.paymentMethod))),
                ],
              );
            }).toList(),
          ),
        ),
        const Divider(height: 18),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 14,
          runSpacing: 6,
          children: [
            Text(
              'TOTAL PENJUALAN HARIAN ($txCount Transaksi • $totalQty pcs)',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
            ),
            Text(
              'Diskon: -${LyFormat.rupiah(totalDisc)}  •  Bersih: ${LyFormat.rupiah(totalNet)}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSalesCardsMobile(
    List<({int no, TransactionRecord tx, TransactionItemRecord item})> rows,
    DateFormat dfTime,
    int totalQty,
    double totalDisc,
    double totalNet,
    int txCount,
  ) {
    return Column(
      children: [
        ...rows.map((r) {
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: LyColors.alabaster,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: LyColors.oakBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '#${r.no} • ${dfTime.format(r.tx.createdAt)} • ${r.tx.invoiceNo}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: LyColors.champagneBrass,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: LyColors.pureWhite,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: LyColors.oakBorder),
                      ),
                      child: Text(
                        _normalizePaymentLabel(r.tx.paymentMethod),
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${r.item.productName} — ${r.item.colorName} (${r.item.sizeLabel})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${r.item.sku.isEmpty ? r.item.category : '${r.item.sku} • ${r.item.category}'} • ${r.item.qty} × ${LyFormat.rupiah(r.item.unitPrice)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: LyColors.espressoMuted,
                        ),
                      ),
                    ),
                    Text(
                      LyFormat.rupiah(r.item.netTotal),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
                if (r.item.discountAmount > 0)
                  Text(
                    'Diskon: -${LyFormat.rupiah(r.item.discountAmount)}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: LyColors.statusGreen,
                    ),
                  ),
              ],
            ),
          );
        }),
        const Divider(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'TOTAL ($txCount Trx • $totalQty pcs)',
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
              ),
            ),
            Text(
              LyFormat.rupiah(totalNet),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPaymentSummaryCard(
    List<String> methods,
    Map<String, int> counts,
    Map<String, double> totals,
    double totalAll,
    int txCount,
  ) {
    return _sectionCard(
      number: '3',
      title: 'RINGKASAN METODE PEMBAYARAN',
      child: Column(
        children: [
          ...methods.map((m) {
            final cnt = counts[m] ?? 0;
            final nominal = totals[m] ?? 0;
            final pct = totalAll > 0 ? (nominal / totalAll) * 100 : 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: _paymentColor(m),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          '$m ($cnt trx)',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 12.5),
                        ),
                      ),
                      Text(
                        '${LyFormat.rupiah(nominal)} (${pct.toStringAsFixed(1)}%)',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 12.5),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (pct / 100).clamp(0.0, 1.0),
                      minHeight: 8,
                      backgroundColor: LyColors.warmCanvas,
                      color: _paymentColor(m),
                    ),
                  ),
                ],
              ),
            );
          }),
          const Divider(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  'TOTAL PENERIMAAN ($txCount trx)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                LyFormat.rupiah(totalAll),
                style:
                    const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategorySummaryCard(
    Map<String, int> catQty,
    Map<String, double> catNet,
    double totalSales,
    int totalQty,
  ) {
    final entries = catNet.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return _sectionCard(
      number: '5',
      title: 'RINGKASAN PENJUALAN PER KATEGORI',
      child: entries.isEmpty
          ? const Text(
              'Belum ada penjualan kategori pada tanggal ini.',
              style: TextStyle(color: LyColors.espressoMuted, fontSize: 12.5),
            )
          : Column(
              children: [
                ...entries.map((e) {
                  final qty = catQty[e.key] ?? 0;
                  final pct = totalSales > 0 ? (e.value / totalSales) * 100 : 0.0;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${e.key} ($qty pcs)',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                            Text(
                              '${LyFormat.rupiah(e.value)} (${pct.toStringAsFixed(1)}%)',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: (pct / 100).clamp(0.0, 1.0),
                            minHeight: 8,
                            backgroundColor: LyColors.warmCanvas,
                            color: e.key == 'Fashion'
                                ? LyColors.espresso
                                : (e.key == 'Bags'
                                    ? LyColors.champagneBrass
                                    : LyColors.dustyRose),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                const Divider(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'TOTAL KATEGORI ($totalQty pcs)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      LyFormat.rupiah(totalSales),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildOpnameReconciliationCard({
    required BuildContext context,
    required PosProvider pos,
    required double openingFloat,
    required double cashSalesToday,
    required double cashExpensesTotal,
    required double expectedCash,
    required double actualCash,
    required double cashDiff,
    required String reconStatus,
    required double depositToOwner,
  }) {
    final isBalance = cashDiff.round() == 0;
    final isOver = cashDiff > 0;
    final statusColor = isBalance
        ? LyColors.statusGreen
        : (isOver ? LyColors.statusAmber : LyColors.statusRed);
    final statusBg = isBalance
        ? LyColors.statusGreenBg
        : (isOver ? LyColors.statusAmberBg : LyColors.statusRedBg);

    return _sectionCard(
      number: '4',
      title: 'OPNAME KAS FISIK & REKONSILIASI LACI KASIR',
      trailing: Wrap(
        spacing: 6,
        children: [
          TextButton(
            onPressed: () => pos.autoFillOpnameFromExpected(expectedCash),
            child: const Text('Isi Sesuai Expected'),
          ),
          TextButton(
            onPressed: pos.resetCashOpname,
            child: const Text('Reset',
                style: TextStyle(color: LyColors.espressoMuted)),
          ),
        ],
      ),
      child: Column(
        children: [
          // Denomination rows (Rp 100.000 down to Rp 1.000)
          ...DailyClosingReport.standardDenominations.map((denom) {
            final qty = pos.cashOpnameCounts[denom] ?? 0;
            final sub = denom * qty;
            return Container(
              margin: const EdgeInsets.only(bottom: 7),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: LyColors.alabaster,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: qty > 0
                      ? LyColors.champagneBrass.withValues(alpha: 0.7)
                      : LyColors.oakBorder,
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 88,
                    child: Text(
                      LyFormat.rupiah(denom),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _miniStepBtn(
                        Icons.remove,
                        qty > 0
                            ? () => pos.setCashDenominationCount(denom, qty - 1)
                            : null,
                      ),
                      InkWell(
                        onTap: () =>
                            showDenominationInputDialog(context, pos, denom),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 42),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          alignment: Alignment.center,
                          child: Text(
                            '$qty lbr',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                              color: qty > 0
                                  ? LyColors.espresso
                                  : LyColors.espressoMuted,
                            ),
                          ),
                        ),
                      ),
                      _miniStepBtn(
                        Icons.add,
                        () => pos.setCashDenominationCount(denom, qty + 1),
                      ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      LyFormat.rupiah(sub),
                      textAlign: TextAlign.right,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          const Divider(height: 18),
          _reconRow('TOTAL UANG FISIK DI LACI (ACTUAL)', actualCash, bold: true),
          _reconRow('Modal Awal Kas (Opening Float)', openingFloat),
          _reconRow('(+) Penjualan Tunai Hari Ini', cashSalesToday),
          _reconRow('(-) Pengeluaran Kas Tunai', -cashExpensesTotal),
          _reconRow(
            '(=) Saldo Kas Seharusnya (Expected Cash)',
            expectedCash,
            bold: true,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: statusColor.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Selisih Kas (Actual − Expected)',
                        style: TextStyle(fontSize: 11.5),
                      ),
                      Text(
                        reconStatus,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${cashDiff > 0 ? '+' : ''}${LyFormat.rupiah(cashDiff)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          FlutedWoodBox(
            dark: true,
            showBrassTrim: true,
            borderRadius: BorderRadius.circular(14),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total Uang Disetor ke Owner / Bank',
                        style: TextStyle(
                          color: LyColors.brassLight,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'Actual Cash dikurangi Modal Awal Laci',
                        style: TextStyle(
                          color: LyColors.alabaster,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  LyFormat.rupiah(depositToOwner),
                  style: GoogleFonts.cormorantGaramond(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: LyColors.brassGlow,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHourlyBars(Map<int, double> hourlyTotals) {
    final sortedHours = hourlyTotals.keys.toList()..sort();
    final maxVal =
        hourlyTotals.values.fold<double>(1, (m, v) => v > m ? v : m);
    return SizedBox(
      height: 140,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: sortedHours.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, idx) {
          final h = sortedHours[idx];
          final val = hourlyTotals[h] ?? 0;
          final ratio = (val / maxVal).clamp(0.08, 1.0);
          return SizedBox(
            width: 58,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  '${(val / 1000).round()}rb',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: LyColors.espressoMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: FractionallySizedBox(
                      heightFactor: ratio,
                      child: Container(
                        width: 28,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              LyColors.champagneBrass,
                              LyColors.espresso,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${h.toString().padLeft(2, '0')}:00',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ===========================================================================
  // TAB 2: LABA RUGI (P&L) BULANAN (TETAP TERSEDIA UNTUK ANALISA OWNER)
  // ===========================================================================
  Widget _buildMonthlyPnlView(
    BuildContext context,
    PosProvider pos,
    bool isMobile,
  ) {
    final validTx = pos.transactions.where((t) {
      if (t.status != 'Selesai') return false;
      if (!pnlPeriod.matches(t.createdAt)) return false;
      if (floorFilter != 'Semua' && t.floor != floorFilter) return false;
      return true;
    }).toList();

    final periodExpenses = pos.expenses
        .where((e) => pnlPeriod.matches(e.createdAt))
        .toList();
    final periodCashExpenses =
        periodExpenses.where((e) => e.isCashDrawer).toList();

    final grossSales = validTx.fold<double>(0, (s, t) => s + t.subtotal);
    final productDiscountTotal =
        validTx.fold<double>(0, (s, t) => s + t.productDiscount);
    final memberVoucherDiscountTotal = validTx.fold<double>(
        0, (s, t) => s + t.memberDiscount + t.voucherDiscount);
    final totalDiscount =
        validTx.fold<double>(0, (s, t) => s + t.totalDiscount);
    final totalTax = validTx.fold<double>(0, (s, t) => s + t.taxAmount);
    final netSalesExTax = grossSales - totalDiscount;
    final totalCollected = validTx.fold<double>(0, (s, t) => s + t.totalAmount);
    final totalCogs = validTx.fold<double>(0, (s, t) => s + t.totalCost);
    final grossProfit = netSalesExTax - totalCogs;
    final opExpenses =
        periodExpenses.fold<double>(0, (s, e) => s + e.amount);
    final netProfit = grossProfit - opExpenses;

    final catTotals = <String, double>{'Fashion': 0, 'Bags': 0, 'Shoes': 0};
    for (final tx in validTx) {
      for (final item in tx.items) {
        final cat = item.category.isNotEmpty
            ? item.category
            : (pos.products
                    .where((p) => p.id == item.productId)
                    .firstOrNull
                    ?.category ??
                'Fashion');
        catTotals[cat] = (catTotals[cat] ?? 0) + item.lineTotal;
      }
    }
    final maxCat = catTotals.values.fold<double>(1, (m, v) => v > m ? v : m);
    final periodText = pnlPeriod.label();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
                  'Review Keuangan & Laba Rugi (P&L)',
                  style: GoogleFonts.cormorantGaramond(
                    fontSize: isMobile ? 25 : 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Periode: $periodText • $floorFilter',
                  style: const TextStyle(
                      fontSize: 12.5, color: LyColors.espressoMuted),
                ),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () {
                final docNo = pos.generateClosingDocumentNo(DateTime.now());
                final payload = DailyReportExportPayload(
                  settings: pos.settings,
                  documentNo: docNo,
                  reportDate: DateTime.now(),
                  floorFilter: floorFilter,
                  shiftName: pos.activeShift,
                  cashierName: pos.activeCashier,
                  supervisorName: pos.activeSupervisor,
                  openingFloat: pos.openingCashFloat,
                  dayTransactions: validTx,
                  allCompletedTransactions: validTx,
                  dayCashExpenses: periodCashExpenses,
                  allExpenses: periodExpenses,
                  products: pos.products,
                  cashOpnameCounts: Map<int, int>.from(pos.cashOpnameCounts),
                  cashierNotes: 'Review Keuangan Periode: $periodText',
                  periodLabel: periodText,
                );
                final csv = pos.buildDailyClosingCsv(
                  reportDate: DateTime.now(),
                  floorFilter: floorFilter,
                  dayTx: validTx,
                  dayCashExpenses: periodCashExpenses,
                );
                final wa = pos.buildDailyClosingSummaryText(
                  reportDate: DateTime.now(),
                  floorFilter: floorFilter,
                  dayTx: validTx,
                  dayCashExpenses: periodCashExpenses,
                );
                showExportClosingDialog(
                  context: context,
                  payload: payload,
                  csvContent: csv,
                  summaryText: wa,
                  docNo: docNo,
                );
              },
              icon: const Icon(Icons.download_rounded, size: 17),
              label: const Text('Excel / PDF Periode'),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Date Period Filter Card for Financial Review
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 12 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Filter Periode Tanggal Review Keuangan',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: LyColors.espressoMuted,
                  ),
                ),
                const SizedBox(height: 6),
                DatePeriodFilterBar(
                  selection: pnlPeriod,
                  compact: true,
                  onChanged: (next) => setState(() => pnlPeriod = next),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 480 ? 2 : 1);
            return GridView.count(
              crossAxisCount: cols,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: cols == 1 ? 2.8 : (cols == 2 ? 1.85 : 1.7),
              children: [
                _kpiCard(
                  'Total Omzet (Inc. PPN)',
                  LyFormat.rupiah(totalCollected),
                  '${validTx.length} Transaksi Selesai',
                  LyColors.espresso,
                ),
                _kpiCard(
                  'Laba Kotor (Gross)',
                  LyFormat.rupiah(grossProfit),
                  'Setelah HPP Produk',
                  LyColors.champagneBrass,
                ),
                _kpiCard(
                  'Beban Operasional',
                  LyFormat.rupiah(opExpenses),
                  '${periodExpenses.length} Pos Pengeluaran',
                  LyColors.dustyRose,
                ),
                _kpiCard(
                  'Laba Bersih (Net Profit)',
                  LyFormat.rupiah(netProfit),
                  netProfit >= 0 ? 'Margin Positif' : 'Perlu Evaluasi',
                  netProfit >= 0 ? LyColors.statusGreen : LyColors.statusRed,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Komposisi Penjualan per Kategori',
                  style: GoogleFonts.cormorantGaramond(
                      fontSize: 21, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                ...catTotals.entries.map((e) {
                  final ratio = (e.value / maxCat).clamp(0.0, 1.0);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(e.key,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                            Text(LyFormat.rupiah(e.value),
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 12,
                            backgroundColor: LyColors.warmCanvas,
                            color: e.key == 'Fashion'
                                ? LyColors.espresso
                                : (e.key == 'Bags'
                                    ? LyColors.champagneBrass
                                    : LyColors.dustyRose),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Laporan Laba Rugi (Profit & Loss)',
                  style: GoogleFonts.cormorantGaramond(
                      fontSize: 21, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                _plRow('Penjualan Kotor (Harga Awal)', grossSales),
                if (productDiscountTotal > 0)
                  _plRow(
                      'Diskon Produk / Hangtag', -productDiscountTotal),
                _plRow('Diskon Member & Voucher', -memberVoucherDiscountTotal),
                _plRow('Total Potongan Diskon', -totalDiscount),
                _plRow('Penjualan Bersih (Ex. PPN)', netSalesExTax, bold: true),
                _plRow('Harga Pokok Penjualan (HPP)', -totalCogs),
                const Divider(height: 20),
                _plRow('Laba Kotor (Gross Profit)', grossProfit, bold: true),
                _plRow('Total Biaya Operasional', -opExpenses),
                const Divider(height: 20),
                _plRow('Laba Bersih ($periodText)', netProfit,
                    bold: true, highlight: true),
                const SizedBox(height: 8),
                _plRow('Info: PPN Dipungut (Titipan Pajak)', totalTax),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // REUSABLE UI BUILDING BLOCKS
  // ===========================================================================
  Color _paymentColor(String method) {
    return switch (method) {
      'Tunai' => LyColors.statusGreen,
      'QRIS' => LyColors.champagneBrass,
      'Kartu EDC' => LyColors.espresso,
      _ => LyColors.dustyRose,
    };
  }

  Widget _metaPill(String label, String value, {bool highlight = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: highlight ? LyColors.warmCanvas : LyColors.alabaster,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlight ? LyColors.champagneBrass : LyColors.oakBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              color: LyColors.espressoMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: LyColors.espresso,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard({
    required String number,
    required String title,
    Widget? trailing,
    required Widget child,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: LyColors.espresso,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        number,
                        style: const TextStyle(
                          color: LyColors.brassGlow,
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                  ],
                ),
                if (trailing != null) trailing,
              ],
            ),
            const Divider(height: 20),
            child,
          ],
        ),
      ),
    );
  }

  Widget _miniStepBtn(IconData icon, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: onTap == null ? LyColors.warmCanvas : LyColors.pureWhite,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: LyColors.oakBorder),
        ),
        child: Icon(
          icon,
          size: 14,
          color: onTap == null
              ? LyColors.espressoMuted.withValues(alpha: 0.4)
              : LyColors.espresso,
        ),
      ),
    );
  }

  Widget _reconRow(String label, double val, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                color: bold ? LyColors.espresso : LyColors.espressoMuted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            LyFormat.rupiah(val),
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _signatureBox(String roleTitle, String personName, String subtitle) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: LyColors.alabaster,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LyColors.oakBorder),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            roleTitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              color: LyColors.espressoMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          Column(
            children: [
              Text(
                personName,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.cormorantGaramond(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontStyle: FontStyle.italic,
                ),
              ),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  color: LyColors.espressoMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kpiCard(String title, String value, String sub, Color accent) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: LyColors.pureWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LyColors.oakBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration:
                    BoxDecoration(color: accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: LyColors.espressoMuted,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: GoogleFonts.cormorantGaramond(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: LyColors.espresso,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, color: LyColors.espressoMuted),
          ),
        ],
      ),
    );
  }

  Widget _plRow(String label, double val,
      {bool bold = false, bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                fontSize: highlight ? 14.5 : 13,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            LyFormat.rupiah(val),
            style: TextStyle(
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              fontSize: highlight ? 15.5 : 13,
              color: highlight
                  ? (val >= 0 ? LyColors.statusGreen : LyColors.statusRed)
                  : LyColors.espresso,
            ),
          ),
        ],
      ),
    );
  }
}
