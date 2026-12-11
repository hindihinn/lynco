import 'dart:io' show Directory, File, Platform;
import 'package:excel/excel.dart' as xl;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

/// Data lengkap yang diperlukan untuk membuat file Excel (.xlsx) & PDF (.pdf)
class DailyReportExportPayload {
  final StoreSettings settings;
  final String documentNo;
  final DateTime reportDate;
  final String floorFilter;
  final String shiftName;
  final String cashierName;
  final String supervisorName;
  final double openingFloat;
  final List<TransactionRecord> dayTransactions;
  final List<TransactionRecord> allCompletedTransactions;
  final List<CashExpense> dayCashExpenses;
  final List<CashExpense> allExpenses;
  final List<Product> products;
  final Map<int, int> cashOpnameCounts;
  final String cashierNotes;
  final String? periodLabel;

  const DailyReportExportPayload({
    required this.settings,
    required this.documentNo,
    required this.reportDate,
    required this.floorFilter,
    required this.shiftName,
    required this.cashierName,
    required this.supervisorName,
    required this.openingFloat,
    required this.dayTransactions,
    required this.allCompletedTransactions,
    required this.dayCashExpenses,
    required this.allExpenses,
    required this.products,
    required this.cashOpnameCounts,
    required this.cashierNotes,
    this.periodLabel,
  });

  double get grossSales =>
      dayTransactions.fold<double>(0, (s, t) => s + t.subtotal);
  double get totalDiscount =>
      dayTransactions.fold<double>(0, (s, t) => s + t.totalDiscount);
  double get netSales =>
      dayTransactions.fold<double>(0, (s, t) => s + t.netBeforeTax);
  double get totalTaxDay =>
      dayTransactions.fold<double>(0, (s, t) => s + t.taxAmount);
  double get cashExpensesTotal =>
      dayCashExpenses.fold<double>(0, (s, e) => s + e.amount);

  static String normalizeMethod(String raw) =>
      (raw == 'Debit/EDC' || raw == 'Kartu EDC') ? 'Kartu EDC' : raw;

  Map<String, ({int count, double total})> get paymentSummary {
    const methods = ['Tunai', 'QRIS', 'Kartu EDC', 'Transfer Bank'];
    final map = <String, ({int count, double total})>{
      for (final m in methods) m: (count: 0, total: 0),
    };
    for (final tx in dayTransactions) {
      for (final entry in tx.paymentBreakdown.entries) {
        final k = normalizeMethod(entry.key);
        final cur = map[k] ?? (count: 0, total: 0.0);
        map[k] = (count: cur.count + 1, total: cur.total + entry.value);
      }
    }
    return map;
  }

  double get cashSalesToday => paymentSummary['Tunai']?.total ?? 0;
  double get totalReceivedAll =>
      paymentSummary.values.fold<double>(0, (s, v) => s + v.total);
  double get expectedCash => openingFloat + cashSalesToday - cashExpensesTotal;
  double get actualCash {
    double sum = 0;
    cashOpnameCounts.forEach((d, q) => sum += d * q);
    return sum;
  }

  double get cashDifference => actualCash - expectedCash;
  String get reconciliationStatus =>
      DailyClosingReport.computeStatus(cashDifference);
  double get depositToOwner =>
      (actualCash - openingFloat).clamp(0, double.infinity).toDouble();

  Map<String, ({int qty, double total})> get categorySummary {
    final map = <String, ({int qty, double total})>{};
    for (final tx in dayTransactions) {
      for (final item in tx.items) {
        final cat = item.category.isNotEmpty
            ? item.category
            : (products
                    .where((pr) => pr.id == item.productId)
                    .firstOrNull
                    ?.category ??
                'Fashion');
        final cur = map[cat] ?? (qty: 0, total: 0.0);
        map[cat] = (qty: cur.qty + item.qty, total: cur.total + item.netTotal);
      }
    }
    return map;
  }
}

/// Service penghasil file asli Excel (.xlsx) dan PDF (.pdf) bergaya butik Ly & Co.
class ReportExportService {
  static final _dfDate = DateFormat('dd MMM yyyy');
  static final _dfTime = DateFormat('HH:mm');
  static final _dfFile = DateFormat('yyyyMMdd');

  /// Mengambil bytes logo toko (dari memori lokal atau download dari URL Supabase Storage)
  static Future<Uint8List?> resolveStoreLogoBytes(
      StoreSettings settings) async {
    if (settings.logoBytes != null && settings.logoBytes!.isNotEmpty) {
      return settings.logoBytes;
    }
    final url = settings.logoUrl;
    if (url != null && url.startsWith('http')) {
      try {
        final resp =
            await http.get(Uri.parse(url)).timeout(const Duration(seconds: 5));
        if (resp.statusCode == 200 && resp.bodyBytes.isNotEmpty) {
          return resp.bodyBytes;
        }
      } catch (_) {}
    }
    return null;
  }

  // ===========================================================================
  // 1. GENERATE REAL EXCEL (.XLSX) WORKBOOK (2 SHEETS: HARIAN + P&L BULANAN)
  // ===========================================================================
  static Uint8List buildExcelBytes(DailyReportExportPayload data) {
    final workbook = xl.Excel.createExcel();
    const sheetName = 'Laporan Kasir Ly & Co';
    final defaultSheet = workbook.getDefaultSheet();
    if (defaultSheet != null && defaultSheet != sheetName) {
      workbook.rename(defaultSheet, sheetName);
    }
    final sheet = workbook[sheetName];

    // Boutique Ly & Co. Excel Styles
    final espressoBg = xl.ExcelColor.fromHexString('#FF3A2A20');
    final lightOakBg = xl.ExcelColor.fromHexString('#FFEBE0D0');
    final warmCanvasBg = xl.ExcelColor.fromHexString('#FFF3ECE1');
    final alabasterBg = xl.ExcelColor.fromHexString('#FFFAF6F0');
    final goldHex = xl.ExcelColor.fromHexString('#FFEED6A1');
    final creamText = xl.ExcelColor.fromHexString('#FFFAF6F0');
    final darkText = xl.ExcelColor.fromHexString('#FF261A13');
    final greenBg = xl.ExcelColor.fromHexString('#FFEAF6EF');
    final redBg = xl.ExcelColor.fromHexString('#FFFCEBEB');

    final titleStyle = xl.CellStyle(
      bold: true,
      fontSize: 16,
      backgroundColorHex: espressoBg,
      fontColorHex: goldHex,
      horizontalAlign: xl.HorizontalAlign.Center,
      verticalAlign: xl.VerticalAlign.Center,
    );
    final subtitleStyle = xl.CellStyle(
      bold: true,
      fontSize: 11,
      backgroundColorHex: espressoBg,
      fontColorHex: creamText,
      horizontalAlign: xl.HorizontalAlign.Center,
    );
    final infoStyle = xl.CellStyle(
      fontSize: 9,
      backgroundColorHex: lightOakBg,
      fontColorHex: darkText,
      horizontalAlign: xl.HorizontalAlign.Center,
    );
    final sectionStyle = xl.CellStyle(
      bold: true,
      fontSize: 11,
      backgroundColorHex: espressoBg,
      fontColorHex: goldHex,
    );
    final tableHeaderStyle = xl.CellStyle(
      bold: true,
      fontSize: 10,
      backgroundColorHex: lightOakBg,
      fontColorHex: darkText,
      horizontalAlign: xl.HorizontalAlign.Center,
    );
    final totalStyle = xl.CellStyle(
      bold: true,
      fontSize: 10,
      backgroundColorHex: warmCanvasBg,
      fontColorHex: darkText,
    );
    final kpiHeaderStyle = xl.CellStyle(
      bold: true,
      fontSize: 9,
      backgroundColorHex: lightOakBg,
      fontColorHex: darkText,
      horizontalAlign: xl.HorizontalAlign.Center,
    );
    final kpiValueStyle = xl.CellStyle(
      bold: true,
      fontSize: 12,
      backgroundColorHex: alabasterBg,
      fontColorHex: darkText,
      horizontalAlign: xl.HorizontalAlign.Center,
    );

    void setCell(
      int col,
      int row,
      xl.CellValue val, {
      xl.CellStyle? style,
    }) {
      final cell = sheet
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row));
      cell.value = val;
      if (style != null) cell.cellStyle = style;
    }

    // Header Banner (Rows 0..2)
    sheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      xl.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: 0),
    );
    setCell(0, 0,
        xl.TextCellValue('${data.settings.storeName.toUpperCase()} BOUTIQUE'),
        style: titleStyle);

    sheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 1),
      xl.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: 1),
    );
    setCell(
      0,
      1,
      xl.TextCellValue(
          'LAPORAN KEUANGAN & PENUTUPAN KASIR HARIAN (DAILY CASHIER CLOSING REPORT)'),
      style: subtitleStyle,
    );

    sheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 2),
      xl.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: 2),
    );
    setCell(
      0,
      2,
      xl.TextCellValue(
          '${data.settings.address}  |  IG: ${data.settings.instagram}  |  Telp: ${data.settings.phone}'),
      style: infoStyle,
    );

    // Metadata Shift (Rows 4..5)
    final dateText = data.periodLabel ?? _dfDate.format(data.reportDate);
    setCell(0, 4, xl.TextCellValue('Periode / Tanggal'), style: totalStyle);
    setCell(2, 4, xl.TextCellValue(dateText));
    setCell(4, 4, xl.TextCellValue('Nama Kasir'), style: totalStyle);
    setCell(5, 4, xl.TextCellValue(data.cashierName));
    setCell(7, 4, xl.TextCellValue('No. Dokumen'), style: totalStyle);
    setCell(9, 4, xl.TextCellValue(data.documentNo));

    setCell(0, 5, xl.TextCellValue('Shift Operasional'), style: totalStyle);
    setCell(2, 5, xl.TextCellValue('${data.shiftName} (${data.floorFilter})'));
    setCell(4, 5, xl.TextCellValue('Supervisor'), style: totalStyle);
    setCell(5, 5, xl.TextCellValue(data.supervisorName));
    setCell(7, 5, xl.TextCellValue('Modal Awal Kas (Float)'),
        style: totalStyle);
    setCell(9, 5, xl.IntCellValue(data.openingFloat.round()));

    // 5 KPI Strip (Rows 7..8)
    final kpis = [
      ('PENJUALAN KOTOR', data.grossSales.round()),
      ('TOTAL DISKON / PROMO', data.totalDiscount.round()),
      ('PENJUALAN BERSIH (NET)', data.netSales.round()),
      ('PENGELUARAN KASIR', data.cashExpensesTotal.round()),
      ('SALDO KAS SEHARUSNYA', data.expectedCash.round()),
    ];
    for (int i = 0; i < kpis.length; i++) {
      final colStart = i * 2;
      final colEnd = i == 4 ? 10 : colStart + 1;
      sheet.merge(
        xl.CellIndex.indexByColumnRow(columnIndex: colStart, rowIndex: 7),
        xl.CellIndex.indexByColumnRow(columnIndex: colEnd, rowIndex: 7),
      );
      sheet.merge(
        xl.CellIndex.indexByColumnRow(columnIndex: colStart, rowIndex: 8),
        xl.CellIndex.indexByColumnRow(columnIndex: colEnd, rowIndex: 8),
      );
      setCell(colStart, 7, xl.TextCellValue(kpis[i].$1), style: kpiHeaderStyle);
      setCell(colStart, 8, xl.IntCellValue(kpis[i].$2), style: kpiValueStyle);
    }

    // SECTION 1: RINCIAN TRANSAKSI PENJUALAN HARIAN
    int r = 10;
    sheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r),
      xl.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: r),
    );
    setCell(0, r, xl.TextCellValue('1. RINCIAN TRANSAKSI PENJUALAN HARIAN'),
        style: sectionStyle);
    r++;

    const txHeaders = [
      'No',
      'Waktu',
      'No. Struk',
      'Kode SKU',
      'Nama Produk & Varian',
      'Kategori',
      'Qty',
      'Harga Satuan',
      'Diskon',
      'Subtotal Bersih',
      'Metode Bayar',
    ];
    for (int c = 0; c < txHeaders.length; c++) {
      setCell(c, r, xl.TextCellValue(txHeaders[c]), style: tableHeaderStyle);
    }
    r++;

    int lineNo = 1;
    int totalQty = 0;
    for (final tx in data.dayTransactions) {
      for (final item in tx.items) {
        totalQty += item.qty;
        setCell(0, r, xl.IntCellValue(lineNo++));
        setCell(1, r, xl.TextCellValue(_dfTime.format(tx.createdAt)));
        setCell(2, r, xl.TextCellValue(tx.invoiceNo));
        setCell(3, r, xl.TextCellValue(item.sku.isEmpty ? '-' : item.sku));
        setCell(
          4,
          r,
          xl.TextCellValue(
              '${item.productName} - ${item.colorName} (${item.sizeLabel})'),
        );
        setCell(5, r, xl.TextCellValue(item.category));
        setCell(6, r, xl.IntCellValue(item.qty));
        setCell(7, r, xl.IntCellValue(item.unitPrice.round()));
        setCell(8, r, xl.IntCellValue(item.discountAmount.round()));
        setCell(9, r, xl.IntCellValue(item.netTotal.round()));
        setCell(
            10,
            r,
            xl.TextCellValue(
                DailyReportExportPayload.normalizeMethod(tx.paymentMethod)));
        r++;
      }
    }
    setCell(0, r, xl.TextCellValue('TOTAL PENJUALAN HARIAN'),
        style: totalStyle);
    setCell(6, r, xl.IntCellValue(totalQty), style: totalStyle);
    setCell(8, r, xl.IntCellValue(data.totalDiscount.round()),
        style: totalStyle);
    setCell(9, r, xl.IntCellValue(data.netSales.round()), style: totalStyle);
    setCell(10, r, xl.TextCellValue('${data.dayTransactions.length} Transaksi'),
        style: totalStyle);
    r += 2;

    // SECTION 2: RINCIAN PENGELUARAN KASIR (PETTY CASH)
    sheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r),
      xl.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: r),
    );
    setCell(
      0,
      r,
      xl.TextCellValue(
          '2. RINCIAN PENGELUARAN KASIR (PETTY CASH / KAS KELUAR)'),
      style: sectionStyle,
    );
    r++;
    setCell(0, r, xl.TextCellValue('No'), style: tableHeaderStyle);
    setCell(1, r, xl.TextCellValue('Waktu'), style: tableHeaderStyle);
    setCell(2, r, xl.TextCellValue('No. Bukti'), style: tableHeaderStyle);
    sheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r),
      xl.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: r),
    );
    setCell(3, r, xl.TextCellValue('Keterangan Pengeluaran'),
        style: tableHeaderStyle);
    sheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: r),
      xl.CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: r),
    );
    setCell(7, r, xl.TextCellValue('Kategori Biaya'), style: tableHeaderStyle);
    setCell(9, r, xl.TextCellValue('Nominal (Rp)'), style: tableHeaderStyle);
    setCell(10, r, xl.TextCellValue('Sumber Dana'), style: tableHeaderStyle);
    r++;

    for (int i = 0; i < data.dayCashExpenses.length; i++) {
      final e = data.dayCashExpenses[i];
      setCell(0, r, xl.IntCellValue(i + 1));
      setCell(1, r, xl.TextCellValue(_dfTime.format(e.createdAt)));
      setCell(2, r, xl.TextCellValue(e.receiptNo.isEmpty ? '-' : e.receiptNo));
      sheet.merge(
        xl.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r),
        xl.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: r),
      );
      setCell(3, r, xl.TextCellValue(e.title));
      sheet.merge(
        xl.CellIndex.indexByColumnRow(columnIndex: 7, rowIndex: r),
        xl.CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: r),
      );
      setCell(7, r, xl.TextCellValue(e.category));
      setCell(9, r, xl.IntCellValue(e.amount.round()));
      setCell(10, r, xl.TextCellValue(e.source));
      r++;
    }
    setCell(0, r, xl.TextCellValue('TOTAL PENGELUARAN KASIR'),
        style: totalStyle);
    setCell(9, r, xl.IntCellValue(data.cashExpensesTotal.round()),
        style: totalStyle);
    setCell(10, r, xl.TextCellValue('${data.dayCashExpenses.length} Item'),
        style: totalStyle);
    r += 2;

    // SECTION 3 (Left) & SECTION 4 (Right): PAYMENT SUMMARY + OPNAME KAS FISIK
    final sideStartRow = r;
    sheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r),
      xl.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: r),
    );
    setCell(0, r, xl.TextCellValue('3. RINGKASAN METODE PEMBAYARAN'),
        style: sectionStyle);

    sheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: r),
      xl.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: r),
    );
    setCell(6, r, xl.TextCellValue('4. OPNAME KAS FISIK & REKONSILIASI LACI'),
        style: sectionStyle);
    r++;

    // Sub-headers
    setCell(0, r, xl.TextCellValue('Metode Bayar'), style: tableHeaderStyle);
    setCell(2, r, xl.TextCellValue('Jml Trx'), style: tableHeaderStyle);
    setCell(3, r, xl.TextCellValue('Total Nominal (Rp)'),
        style: tableHeaderStyle);
    setCell(4, r, xl.TextCellValue('Porsi (%)'), style: tableHeaderStyle);

    setCell(6, r, xl.TextCellValue('Pecahan Uang'), style: tableHeaderStyle);
    setCell(8, r, xl.TextCellValue('Jml Lembar'), style: tableHeaderStyle);
    setCell(9, r, xl.TextCellValue('Subtotal Fisik (Rp)'),
        style: tableHeaderStyle);

    // Populate Section 3 rows
    int payRow = sideStartRow + 2;
    final paySum = data.paymentSummary;
    final totalAllPay = data.totalReceivedAll;
    for (final entry in paySum.entries) {
      final pct = totalAllPay > 0 ? (entry.value.total / totalAllPay) * 100 : 0;
      setCell(0, payRow, xl.TextCellValue(entry.key));
      setCell(2, payRow, xl.IntCellValue(entry.value.count));
      setCell(3, payRow, xl.IntCellValue(entry.value.total.round()));
      setCell(4, payRow, xl.TextCellValue('${pct.toStringAsFixed(1)}%'));
      payRow++;
    }
    setCell(0, payRow, xl.TextCellValue('TOTAL PENERIMAAN'), style: totalStyle);
    setCell(2, payRow, xl.IntCellValue(data.dayTransactions.length),
        style: totalStyle);
    setCell(3, payRow, xl.IntCellValue(totalAllPay.round()), style: totalStyle);
    setCell(4, payRow, xl.TextCellValue('100.0%'), style: totalStyle);

    // Section 5 (Left below Section 3): CATEGORY SUMMARY
    int catRow = payRow + 2;
    sheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: catRow),
      xl.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: catRow),
    );
    setCell(0, catRow, xl.TextCellValue('5. RINGKASAN PENJUALAN PER KATEGORI'),
        style: sectionStyle);
    catRow++;
    setCell(0, catRow, xl.TextCellValue('Kategori Produk'),
        style: tableHeaderStyle);
    setCell(2, catRow, xl.TextCellValue('Qty'), style: tableHeaderStyle);
    setCell(3, catRow, xl.TextCellValue('Total Penjualan'),
        style: tableHeaderStyle);
    setCell(4, catRow, xl.TextCellValue('Kontribusi'), style: tableHeaderStyle);
    catRow++;

    final catSum = data.categorySummary;
    final totalCatVal = catSum.values.fold<double>(0, (s, v) => s + v.total);
    int totalCatQty = 0;
    for (final entry in catSum.entries) {
      totalCatQty += entry.value.qty;
      final pct = totalCatVal > 0 ? (entry.value.total / totalCatVal) * 100 : 0;
      setCell(0, catRow, xl.TextCellValue(entry.key));
      setCell(2, catRow, xl.IntCellValue(entry.value.qty));
      setCell(3, catRow, xl.IntCellValue(entry.value.total.round()));
      setCell(4, catRow, xl.TextCellValue('${pct.toStringAsFixed(1)}%'));
      catRow++;
    }
    setCell(0, catRow, xl.TextCellValue('TOTAL KATEGORI'), style: totalStyle);
    setCell(2, catRow, xl.IntCellValue(totalCatQty), style: totalStyle);
    setCell(3, catRow, xl.IntCellValue(totalCatVal.round()), style: totalStyle);
    setCell(4, catRow, xl.TextCellValue('100.0%'), style: totalStyle);

    // Populate Section 4 (Right): Denominations & Reconciliation
    int opRow = sideStartRow + 2;
    for (final d in DailyClosingReport.standardDenominations) {
      final qty = data.cashOpnameCounts[d] ?? 0;
      setCell(6, opRow, xl.IntCellValue(d));
      setCell(8, opRow, xl.IntCellValue(qty));
      setCell(9, opRow, xl.IntCellValue(d * qty));
      opRow++;
    }
    setCell(6, opRow, xl.TextCellValue('TOTAL UANG FISIK DI LACI (ACTUAL)'),
        style: totalStyle);
    setCell(9, opRow, xl.IntCellValue(data.actualCash.round()),
        style: totalStyle);
    opRow++;
    setCell(6, opRow, xl.TextCellValue('Modal Awal Kas (Opening Float)'));
    setCell(9, opRow, xl.IntCellValue(data.openingFloat.round()));
    opRow++;
    setCell(6, opRow, xl.TextCellValue('(+) Penjualan Tunai Hari Ini'));
    setCell(9, opRow, xl.IntCellValue(data.cashSalesToday.round()));
    opRow++;
    setCell(6, opRow, xl.TextCellValue('(-) Pengeluaran Kas Tunai'));
    setCell(9, opRow, xl.IntCellValue(-data.cashExpensesTotal.round()));
    opRow++;
    setCell(6, opRow, xl.TextCellValue('(=) Saldo Kas Seharusnya (Expected)'),
        style: totalStyle);
    setCell(9, opRow, xl.IntCellValue(data.expectedCash.round()),
        style: totalStyle);
    opRow++;
    final statusStyle = xl.CellStyle(
      bold: true,
      backgroundColorHex: data.cashDifference.round() == 0 ? greenBg : redBg,
      fontColorHex: darkText,
    );
    setCell(6, opRow, xl.TextCellValue('Selisih Kas (Actual - Expected)'),
        style: statusStyle);
    setCell(9, opRow, xl.IntCellValue(data.cashDifference.round()),
        style: statusStyle);
    opRow++;
    setCell(6, opRow, xl.TextCellValue('Status Rekonsiliasi Kasir'),
        style: statusStyle);
    setCell(9, opRow, xl.TextCellValue(data.reconciliationStatus),
        style: statusStyle);
    opRow++;
    setCell(6, opRow, xl.TextCellValue('Total Uang Disetor ke Owner / Bank'),
        style: sectionStyle);
    setCell(9, opRow, xl.IntCellValue(data.depositToOwner.round()),
        style: sectionStyle);

    // Notes & Signatures
    final footerRow = (opRow > catRow ? opRow : catRow) + 2;
    sheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: footerRow),
      xl.CellIndex.indexByColumnRow(columnIndex: 10, rowIndex: footerRow),
    );
    setCell(
      0,
      footerRow,
      xl.TextCellValue(
          'Catatan Kasir: ${data.cashierNotes.isEmpty ? '-' : data.cashierNotes}'),
      style: infoStyle,
    );

    final sigRow = footerRow + 2;
    setCell(0, sigRow, xl.TextCellValue('Dibuat Oleh (Kasir),'));
    setCell(4, sigRow, xl.TextCellValue('Diperiksa Oleh (Supervisor),'));
    setCell(8, sigRow, xl.TextCellValue('Disetujui Oleh (Owner / Finance),'));

    setCell(0, sigRow + 3, xl.TextCellValue('( ${data.cashierName} )'),
        style: totalStyle);
    setCell(4, sigRow + 3, xl.TextCellValue('( ${data.supervisorName} )'),
        style: totalStyle);
    setCell(8, sigRow + 3, xl.TextCellValue('( ${data.settings.ownerName} )'),
        style: totalStyle);

    // Column widths for crisp Excel layout
    final widths = <int, double>{
      0: 14,
      1: 10,
      2: 18,
      3: 15,
      4: 34,
      5: 13,
      6: 18,
      7: 15,
      8: 13,
      9: 18,
      10: 16,
    };
    widths.forEach((col, w) => sheet.setColumnWidth(col, w));

    // SHEET 2: LABA RUGI BULANAN (P&L)
    final pnlSheet = workbook['Laba Rugi (P&L)'];
    final allTx = data.allCompletedTransactions;
    final mGross = allTx.fold<double>(0, (s, t) => s + t.subtotal);
    final mDisc = allTx.fold<double>(0, (s, t) => s + t.totalDiscount);
    final mTax = allTx.fold<double>(0, (s, t) => s + t.taxAmount);
    final mNetExTax = mGross - mDisc;
    final mCogs = allTx.fold<double>(0, (s, t) => s + t.totalCost);
    final mGrossProfit = mNetExTax - mCogs;
    final mExpenses = data.allExpenses.fold<double>(0, (s, e) => s + e.amount);
    final mNetProfit = mGrossProfit - mExpenses;

    void setPnl(int col, int row, xl.CellValue val, {xl.CellStyle? style}) {
      final cell = pnlSheet
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row));
      cell.value = val;
      if (style != null) cell.cellStyle = style;
    }

    pnlSheet.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      xl.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: 0),
    );
    setPnl(
      0,
      0,
      xl.TextCellValue(
          '${data.settings.storeName.toUpperCase()} — LABA RUGI (P&L) • ${data.periodLabel ?? _dfDate.format(data.reportDate)}'),
      style: titleStyle,
    );
    setPnl(0, 2, xl.TextCellValue('Komponen Laporan Laba Rugi'),
        style: tableHeaderStyle);
    setPnl(1, 2, xl.TextCellValue('Nominal (Rp)'), style: tableHeaderStyle);
    setPnl(2, 2, xl.TextCellValue('Keterangan'), style: tableHeaderStyle);

    final pnlRows = [
      (
        'Penjualan Kotor (Gross Sales)',
        mGross.round(),
        '${allTx.length} Transaksi Selesai'
      ),
      ('Total Diskon Member & Voucher', -mDisc.round(), 'Potongan promo & VIP'),
      (
        'Penjualan Bersih (Ex. PPN)',
        mNetExTax.round(),
        'Omzet murni sebelum pajak'
      ),
      (
        'Harga Pokok Penjualan (HPP)',
        -mCogs.round(),
        'Total biaya pokok barang'
      ),
      (
        'Laba Kotor (Gross Profit)',
        mGrossProfit.round(),
        'Margin kotor produk'
      ),
      (
        'Total Biaya Operasional',
        -mExpenses.round(),
        '${data.allExpenses.length} Pos Beban'
      ),
      (
        'Laba Bersih (Net Profit)',
        mNetProfit.round(),
        'Profit bersih berjalan'
      ),
      ('Info: PPN Dipungut', mTax.round(), 'Titipan pajak PPN'),
    ];
    for (int i = 0; i < pnlRows.length; i++) {
      final highlight = i == 2 || i == 4 || i == 6;
      setPnl(0, 3 + i, xl.TextCellValue(pnlRows[i].$1),
          style: highlight ? totalStyle : null);
      setPnl(1, 3 + i, xl.IntCellValue(pnlRows[i].$2),
          style: highlight ? totalStyle : null);
      setPnl(2, 3 + i, xl.TextCellValue(pnlRows[i].$3),
          style: highlight ? totalStyle : null);
    }
    pnlSheet.setColumnWidth(0, 34);
    pnlSheet.setColumnWidth(1, 20);
    pnlSheet.setColumnWidth(2, 30);

    final encoded = workbook.encode();
    return Uint8List.fromList(encoded ?? []);
  }

  // ===========================================================================
  // 2. GENERATE REAL BOUTIQUE PDF (.PDF) WITH EMBEDDED STORE LOGO
  // ===========================================================================
  static Future<Uint8List> buildPdfBytes(DailyReportExportPayload data) async {
    final doc = pw.Document(
      title: 'Laporan Keuangan Kasir ${data.settings.storeName}',
      author: data.cashierName,
    );

    final logoBytes = await resolveStoreLogoBytes(data.settings);
    pw.MemoryImage? logoImg;
    if (logoBytes != null) {
      try {
        logoImg = pw.MemoryImage(logoBytes);
      } catch (_) {}
    }

    const espresso = PdfColor.fromInt(0xFF3A2A20);
    const espressoDark = PdfColor.fromInt(0xFF261A13);
    const brass = PdfColor.fromInt(0xFFC4A062);
    const brassGlow = PdfColor.fromInt(0xFFEED6A1);
    const lightOak = PdfColor.fromInt(0xFFEBE0D0);
    const warmCanvas = PdfColor.fromInt(0xFFF3ECE1);
    const alabaster = PdfColor.fromInt(0xFFFAF6F0);
    const oakBorder = PdfColor.fromInt(0xFFE1D2BD);
    const muted = PdfColor.fromInt(0xFF725E51);
    const green = PdfColor.fromInt(0xFF2E7D52);
    const greenBg = PdfColor.fromInt(0xFFEAF6EF);
    const red = PdfColor.fromInt(0xFFB63E3E);
    const redBg = PdfColor.fromInt(0xFFFCEBEB);

    final paySummary = data.paymentSummary;
    final catSummary = data.categorySummary;

    final txTableData = <List<String>>[];
    int no = 1;
    int totalQty = 0;
    for (final tx in data.dayTransactions) {
      for (final item in tx.items) {
        totalQty += item.qty;
        txTableData.add([
          '${no++}',
          _dfTime.format(tx.createdAt),
          tx.invoiceNo,
          item.sku.isEmpty ? '-' : item.sku,
          _pdfSafe(
              '${item.productName}\n${item.colorName} (${item.sizeLabel})'),
          '${item.qty}',
          LyFormat.rupiah(item.unitPrice),
          LyFormat.rupiah(item.discountAmount),
          LyFormat.rupiah(item.netTotal),
          DailyReportExportPayload.normalizeMethod(tx.paymentMethod),
        ]);
      }
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        build: (ctx) => [
          // HEADER BANNER WITH EMBEDDED STORE LOGO
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: espresso,
              borderRadius: pw.BorderRadius.circular(10),
              border: pw.Border.all(color: brass, width: 1.2),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Container(
                  width: 52,
                  height: 52,
                  decoration: pw.BoxDecoration(
                    color: alabaster,
                    borderRadius: pw.BorderRadius.circular(8),
                    border: pw.Border.all(color: brass, width: 1.2),
                  ),
                  alignment: pw.Alignment.center,
                  child: logoImg != null
                      ? pw.ClipRRect(
                          horizontalRadius: 7,
                          verticalRadius: 7,
                          child: pw.Image(logoImg,
                              width: 50, height: 50, fit: pw.BoxFit.cover),
                        )
                      : pw.Text(
                          LyFormat.initials(data.settings.storeName),
                          style: pw.TextStyle(
                            fontSize: 18,
                            fontWeight: pw.FontWeight.bold,
                            color: espresso,
                          ),
                        ),
                ),
                pw.SizedBox(width: 12),
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        '${data.settings.storeName.toUpperCase()} BOUTIQUE',
                        style: pw.TextStyle(
                          fontSize: 16,
                          fontWeight: pw.FontWeight.bold,
                          color: brassGlow,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'LAPORAN KEUANGAN & PENUTUPAN KASIR HARIAN',
                        style: pw.TextStyle(
                          fontSize: 9.5,
                          fontWeight: pw.FontWeight.bold,
                          color: alabaster,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        _pdfSafe(
                            '${data.settings.address}  |  IG: ${data.settings.instagram}  |  Telp: ${data.settings.phone}'),
                        style: const pw.TextStyle(
                          fontSize: 7.8,
                          color: lightOak,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),

          // SHIFT METADATA BOX
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: alabaster,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: oakBorder),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _pdfMetaCol(
                    'Periode / Lantai',
                    _pdfSafe(
                        '${data.periodLabel ?? _dfDate.format(data.reportDate)} (${data.floorFilter})')),
                _pdfMetaCol('No. Dokumen', data.documentNo),
                _pdfMetaCol(
                    'Shift / Kasir', '${data.cashierName}\n${data.shiftName}'),
                _pdfMetaCol('Supervisor / Float',
                    '${data.supervisorName}\nModal: ${LyFormat.rupiah(data.openingFloat)}'),
              ],
            ),
          ),
          pw.SizedBox(height: 10),

          // 5 KPI BOXES
          pw.Row(
            children: [
              _pdfKpiBox('PENJUALAN KOTOR', LyFormat.rupiah(data.grossSales),
                  warmCanvas, espresso),
              pw.SizedBox(width: 6),
              _pdfKpiBox('DISKON / PROMO', LyFormat.rupiah(data.totalDiscount),
                  warmCanvas, espresso),
              pw.SizedBox(width: 6),
              _pdfKpiBox('PENJUALAN BERSIH', LyFormat.rupiah(data.netSales),
                  lightOak, espresso),
              pw.SizedBox(width: 6),
              _pdfKpiBox('PETTY CASH', LyFormat.rupiah(data.cashExpensesTotal),
                  redBg, red),
              pw.SizedBox(width: 6),
              _pdfKpiBox('KAS SEHARUSNYA', LyFormat.rupiah(data.expectedCash),
                  greenBg, green),
            ],
          ),
          pw.SizedBox(height: 12),

          // SECTION 1: SALES TABLE
          _pdfSectionHeader(
              '1. RINCIAN TRANSAKSI PENJUALAN HARIAN', espresso, brassGlow),
          pw.SizedBox(height: 5),
          if (txTableData.isEmpty)
            pw.Text('Belum ada transaksi penjualan selesai pada tanggal ini.',
                style: const pw.TextStyle(fontSize: 9, color: muted))
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: pw.FontWeight.bold,
                color: espresso,
              ),
              headerDecoration: const pw.BoxDecoration(color: lightOak),
              cellStyle: const pw.TextStyle(fontSize: 7.2),
              cellPadding:
                  const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              border: pw.TableBorder.all(color: oakBorder, width: 0.6),
              headers: const [
                'No',
                'Jam',
                'No. Struk',
                'SKU',
                'Produk & Varian',
                'Qty',
                'Harga',
                'Diskon',
                'Bersih',
                'Bayar',
              ],
              data: [
                ...txTableData,
                [
                  '',
                  '',
                  'TOTAL',
                  '',
                  '${data.dayTransactions.length} Transaksi',
                  '$totalQty',
                  '',
                  LyFormat.rupiah(data.totalDiscount),
                  LyFormat.rupiah(data.netSales),
                  '',
                ],
              ],
            ),
          pw.SizedBox(height: 12),

          // SECTION 2: PETTY CASH TABLE
          _pdfSectionHeader(
              '2. RINCIAN PENGELUARAN KASIR (PETTY CASH)', espresso, brassGlow),
          pw.SizedBox(height: 5),
          if (data.dayCashExpenses.isEmpty)
            pw.Text('Tidak ada pengeluaran petty cash pada tanggal ini.',
                style: const pw.TextStyle(fontSize: 9, color: muted))
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: pw.FontWeight.bold,
                color: espresso,
              ),
              headerDecoration: const pw.BoxDecoration(color: lightOak),
              cellStyle: const pw.TextStyle(fontSize: 7.5),
              cellPadding:
                  const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
              border: pw.TableBorder.all(color: oakBorder, width: 0.6),
              headers: const [
                'No',
                'Jam',
                'No. Bukti',
                'Keterangan Pengeluaran',
                'Kategori',
                'Nominal',
                'Sumber',
              ],
              data: [
                ...data.dayCashExpenses.asMap().entries.map((entry) {
                  final e = entry.value;
                  return [
                    '${entry.key + 1}',
                    _dfTime.format(e.createdAt),
                    e.receiptNo.isEmpty ? '-' : e.receiptNo,
                    e.title,
                    e.category,
                    LyFormat.rupiah(e.amount),
                    e.source,
                  ];
                }),
                [
                  '',
                  '',
                  'TOTAL',
                  '${data.dayCashExpenses.length} Item Pengeluaran',
                  '',
                  LyFormat.rupiah(data.cashExpensesTotal),
                  '',
                ],
              ],
            ),
          pw.SizedBox(height: 12),

          // SECTION 3 + 4 SIDE BY SIDE
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // LEFT: Payment + Category
              pw.Expanded(
                flex: 5,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    _pdfSectionHeader(
                        '3. METODE PEMBAYARAN', espresso, brassGlow),
                    pw.SizedBox(height: 4),
                    pw.TableHelper.fromTextArray(
                      headerStyle: pw.TextStyle(
                          fontSize: 7.5,
                          fontWeight: pw.FontWeight.bold,
                          color: espresso),
                      headerDecoration: const pw.BoxDecoration(color: lightOak),
                      cellStyle: const pw.TextStyle(fontSize: 7.5),
                      cellPadding: const pw.EdgeInsets.all(4),
                      border: pw.TableBorder.all(color: oakBorder, width: 0.6),
                      headers: const ['Metode', 'Trx', 'Nominal', 'Porsi'],
                      data: [
                        ...paySummary.entries.map((e) {
                          final pct = data.totalReceivedAll > 0
                              ? (e.value.total / data.totalReceivedAll) * 100
                              : 0.0;
                          return [
                            e.key,
                            '${e.value.count}',
                            LyFormat.rupiah(e.value.total),
                            '${pct.toStringAsFixed(1)}%',
                          ];
                        }),
                        [
                          'TOTAL',
                          '${data.dayTransactions.length}',
                          LyFormat.rupiah(data.totalReceivedAll),
                          '100%',
                        ],
                      ],
                    ),
                    pw.SizedBox(height: 10),
                    _pdfSectionHeader(
                        '5. PENJUALAN PER KATEGORI', espresso, brassGlow),
                    pw.SizedBox(height: 4),
                    pw.TableHelper.fromTextArray(
                      headerStyle: pw.TextStyle(
                          fontSize: 7.5,
                          fontWeight: pw.FontWeight.bold,
                          color: espresso),
                      headerDecoration: const pw.BoxDecoration(color: lightOak),
                      cellStyle: const pw.TextStyle(fontSize: 7.5),
                      cellPadding: const pw.EdgeInsets.all(4),
                      border: pw.TableBorder.all(color: oakBorder, width: 0.6),
                      headers: const ['Kategori', 'Qty', 'Penjualan', 'Porsi'],
                      data: catSummary.entries.map((e) {
                        final sumCat = catSummary.values
                            .fold<double>(0, (s, v) => s + v.total);
                        final pct =
                            sumCat > 0 ? (e.value.total / sumCat) * 100 : 0.0;
                        return [
                          e.key,
                          '${e.value.qty}',
                          LyFormat.rupiah(e.value.total),
                          '${pct.toStringAsFixed(1)}%',
                        ];
                      }).toList(),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 10),
              // RIGHT: Opname Kas Fisik & Rekonsiliasi
              pw.Expanded(
                flex: 6,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    _pdfSectionHeader('4. OPNAME KAS FISIK & REKONSILIASI',
                        espresso, brassGlow),
                    pw.SizedBox(height: 4),
                    pw.TableHelper.fromTextArray(
                      headerStyle: pw.TextStyle(
                          fontSize: 7.5,
                          fontWeight: pw.FontWeight.bold,
                          color: espresso),
                      headerDecoration: const pw.BoxDecoration(color: lightOak),
                      cellStyle: const pw.TextStyle(fontSize: 7.5),
                      cellPadding: const pw.EdgeInsets.all(3.5),
                      border: pw.TableBorder.all(color: oakBorder, width: 0.6),
                      headers: const ['Pecahan', 'Lbr', 'Subtotal Fisik'],
                      data: [
                        ...DailyClosingReport.standardDenominations.map((d) {
                          final q = data.cashOpnameCounts[d] ?? 0;
                          return [
                            LyFormat.rupiah(d),
                            '$q',
                            LyFormat.rupiah(d * q),
                          ];
                        }),
                        [
                          'TOTAL UANG FISIK',
                          '',
                          LyFormat.rupiah(data.actualCash),
                        ],
                      ],
                    ),
                    pw.SizedBox(height: 6),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(8),
                      decoration: pw.BoxDecoration(
                        color: alabaster,
                        borderRadius: pw.BorderRadius.circular(6),
                        border: pw.Border.all(color: oakBorder),
                      ),
                      child: pw.Column(
                        children: [
                          _pdfKvRow('Modal Awal (Float)',
                              LyFormat.rupiah(data.openingFloat)),
                          _pdfKvRow('(+) Penjualan Tunai',
                              LyFormat.rupiah(data.cashSalesToday)),
                          _pdfKvRow('(-) Petty Cash Tunai',
                              '-${LyFormat.rupiah(data.cashExpensesTotal)}'),
                          _pdfKvRow('(=) Expected Cash',
                              LyFormat.rupiah(data.expectedCash),
                              bold: true),
                          _pdfKvRow('Actual Cash (Opname)',
                              LyFormat.rupiah(data.actualCash),
                              bold: true),
                          pw.Divider(color: oakBorder, height: 8),
                          _pdfKvRow(
                            'Selisih (${data.reconciliationStatus})',
                            LyFormat.rupiah(data.cashDifference),
                            bold: true,
                            valueColor:
                                data.cashDifference.round() == 0 ? green : red,
                          ),
                        ],
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                          horizontal: 10, vertical: 7),
                      decoration: pw.BoxDecoration(
                        color: espressoDark,
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'DISETOR KE OWNER / BANK',
                            style: pw.TextStyle(
                              fontSize: 8,
                              fontWeight: pw.FontWeight.bold,
                              color: alabaster,
                            ),
                          ),
                          pw.Text(
                            LyFormat.rupiah(data.depositToOwner),
                            style: pw.TextStyle(
                              fontSize: 11,
                              fontWeight: pw.FontWeight.bold,
                              color: brassGlow,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 12),

          // NOTES
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              color: warmCanvas,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: oakBorder),
            ),
            child: pw.Text(
              _pdfSafe(
                  'Catatan Kasir: ${data.cashierNotes.isEmpty ? '-' : data.cashierNotes}'),
              style: const pw.TextStyle(fontSize: 8, color: espresso),
            ),
          ),
          pw.SizedBox(height: 16),

          // 3 SIGNATURE BLOCKS
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              _pdfSignatureBlock(
                  'Dibuat Oleh (Kasir)', data.cashierName, data.shiftName),
              _pdfSignatureBlock('Diperiksa Oleh (Supervisor)',
                  data.supervisorName, 'Kepala Toko / Store Leader'),
              _pdfSignatureBlock('Disetujui Oleh (Owner / Finance)',
                  data.settings.ownerName, data.settings.storeName),
            ],
          ),
        ],
      ),
    );

    return doc.save();
  }

  static String _pdfSafe(String text) {
    return text
        .replaceAll('•', '|')
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('“', '"')
        .replaceAll('”', '"');
  }

  static pw.Widget _pdfSectionHeader(String title, PdfColor bg, PdfColor fg) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: pw.BoxDecoration(
        color: bg,
        borderRadius: pw.BorderRadius.circular(5),
      ),
      child: pw.Text(
        title,
        style: pw.TextStyle(
          fontSize: 8.5,
          fontWeight: pw.FontWeight.bold,
          color: fg,
        ),
      ),
    );
  }

  static pw.Widget _pdfMetaCol(String label, String value) {
    return pw.Expanded(
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label,
              style: const pw.TextStyle(
                  fontSize: 7, color: PdfColor.fromInt(0xFF725E51))),
          pw.SizedBox(height: 2),
          pw.Text(value,
              style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }

  static pw.Widget _pdfKpiBox(
      String label, String value, PdfColor bg, PdfColor fg) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        decoration: pw.BoxDecoration(
          color: bg,
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label,
                style: pw.TextStyle(
                    fontSize: 6.5, fontWeight: pw.FontWeight.bold, color: fg)),
            pw.SizedBox(height: 3),
            pw.Text(value,
                style: pw.TextStyle(
                    fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: fg)),
          ],
        ),
      ),
    );
  }

  static pw.Widget _pdfKvRow(String k, String v,
      {bool bold = false, PdfColor? valueColor}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 2.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(k,
              style: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              )),
          pw.Text(v,
              style: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                color: valueColor,
              )),
        ],
      ),
    );
  }

  static pw.Widget _pdfSignatureBlock(
      String title, String name, String subtitle) {
    return pw.Expanded(
      child: pw.Column(
        children: [
          pw.Text(title, style: const pw.TextStyle(fontSize: 7.5)),
          pw.SizedBox(height: 34),
          pw.Text(
            '( $name )',
            style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(
            subtitle,
            style: const pw.TextStyle(
                fontSize: 7, color: PdfColor.fromInt(0xFF725E51)),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 3. SAVE & SHARE HELPERS (EXCEL .XLSX & PDF .PDF)
  // ===========================================================================
  static Future<String> _saveBytesToExportFile(
      Uint8List bytes, String fileName) async {
    Directory targetDir;
    if (!kIsWeb && Platform.isWindows) {
      targetDir = (await getDownloadsDirectory()) ??
          await getApplicationDocumentsDirectory();
    } else {
      targetDir = await getApplicationDocumentsDirectory();
    }
    final filePath = p.join(targetDir.path, fileName);
    final file = File(filePath);
    await file.writeAsBytes(bytes, flush: true);
    return filePath;
  }

  /// Export Excel (.xlsx): simpan file + buka native share sheet di mobile/tablet
  static Future<String> exportExcelFile(DailyReportExportPayload data) async {
    final bytes = buildExcelBytes(data);
    final fileName =
        'Laporan_Kasir_${_dfFile.format(data.reportDate)}_${data.documentNo}.xlsx';
    final savedPath = await _saveBytesToExportFile(bytes, fileName);

    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(savedPath)],
          subject: 'Laporan Kasir Harian ${data.settings.storeName}',
          text: 'Laporan Keuangan Kasir ${data.documentNo}',
        ),
      );
    }
    return savedPath;
  }

  /// Export & Preview/Print/Simpan PDF (.pdf)
  static Future<String> exportPdfFile(
    DailyReportExportPayload data, {
    bool openPrintPreview = true,
  }) async {
    final bytes = await buildPdfBytes(data);
    final fileName =
        'Laporan_Kasir_${_dfFile.format(data.reportDate)}_${data.documentNo}.pdf';

    String savedPath = fileName;
    if (!kIsWeb) {
      savedPath = await _saveBytesToExportFile(bytes, fileName);
    }

    if (openPrintPreview) {
      await Printing.layoutPdf(
        name: fileName,
        onLayout: (_) async => bytes,
      );
    } else {
      await Printing.sharePdf(bytes: bytes, filename: fileName);
    }
    return savedPath;
  }

  // ===========================================================================
  // 4. EKSPOR DATA RELASIONAL STOK & KATALOG INVENTORY (.XLSX)
  //    KHUSUS SUPERVISOR / MANAGER & OWNER / ADMIN (SESI 2 ITEM 3)
  // ===========================================================================
  static Uint8List buildInventoryExcelBytes({
    required StoreSettings settings,
    required String exportedBy,
    required String exportedRole,
    required List<Product> products,
    required List<RestockReceipt> restockReceipts,
    required List<RestockOrderRecord> restockOrders,
    required List<FloorTransferRecord> floorTransfers,
    required List<StockOpnameAuditRecord> stockOpnameAudits,
  }) {
    final excel = xl.Excel.createExcel();
    final dfDateTime = DateFormat('dd/MM/yyyy HH:mm');
    final dfShort = DateFormat('dd/MM/yyyy');

    final titleStyle = xl.CellStyle(
      bold: true,
      fontSize: 14,
      fontColorHex: xl.ExcelColor.fromHexString('#FAF7F2'),
      backgroundColorHex: xl.ExcelColor.fromHexString('#261C15'),
      horizontalAlign: xl.HorizontalAlign.Left,
    );
    final headerStyle = xl.CellStyle(
      bold: true,
      fontSize: 10,
      fontColorHex: xl.ExcelColor.fromHexString('#3A2A20'),
      backgroundColorHex: xl.ExcelColor.fromHexString('#EFE3D0'),
      horizontalAlign: xl.HorizontalAlign.Center,
    );
    final totalStyle = xl.CellStyle(
      bold: true,
      fontSize: 10,
      fontColorHex: xl.ExcelColor.fromHexString('#261C15'),
      backgroundColorHex: xl.ExcelColor.fromHexString('#F5EDE0'),
    );

    void writeRow(xl.Sheet sh, int row, List<xl.CellValue> vals,
        {xl.CellStyle? style}) {
      for (int c = 0; c < vals.length; c++) {
        final cell = sh.cell(
          xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: row),
        );
        cell.value = vals[c];
        if (style != null) cell.cellStyle = style;
      }
    }

    // -------------------------------------------------------------------------
    // SHEET 1: KATALOG PRODUK MASTER
    // -------------------------------------------------------------------------
    const s1Name = 'Katalog_Produk';
    excel.rename(excel.getDefaultSheet() ?? 'Sheet1', s1Name);
    final s1 = excel[s1Name];
    s1.merge(
      xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      xl.CellIndex.indexByColumnRow(columnIndex: 14, rowIndex: 0),
    );
    writeRow(
      s1,
      0,
      [
        xl.TextCellValue(
          '${settings.storeName.toUpperCase()} — DATA RELASIONAL KATALOG & STOK INVENTORY (${dfDateTime.format(DateTime.now())})',
        ),
      ],
      style: titleStyle,
    );
    writeRow(s1, 1, [
      xl.TextCellValue('Ditarik oleh: $exportedBy ($exportedRole)'),
      xl.TextCellValue('Total Produk: ${products.length} SKU'),
      xl.TextCellValue(
        'Total Stok: ${products.fold<int>(0, (s, p) => s + p.totalStock)} pcs',
      ),
    ]);
    writeRow(
      s1,
      3,
      [
        xl.TextCellValue('No'),
        xl.TextCellValue('Kode SKU'),
        xl.TextCellValue('Nama Produk'),
        xl.TextCellValue('Kategori'),
        xl.TextCellValue('Harga Awal (Rp)'),
        xl.TextCellValue('Harga Diskon (Rp)'),
        xl.TextCellValue('Diskon (%)'),
        xl.TextCellValue('Harga Efektif (Rp)'),
        xl.TextCellValue('HPP / Modal (Rp)'),
        xl.TextCellValue('Margin (%)'),
        xl.TextCellValue('Jml Varian'),
        xl.TextCellValue('Stok Lt. 1'),
        xl.TextCellValue('Stok Lt. 2'),
        xl.TextCellValue('Total Stok'),
        xl.TextCellValue('Nilai Modal Total (Rp)'),
      ],
      style: headerStyle,
    );

    int r1 = 4;
    int sumF1 = 0;
    int sumF2 = 0;
    int sumTot = 0;
    double sumCostVal = 0;
    for (int i = 0; i < products.length; i++) {
      final p = products[i];
      final f1 = p.totalStockForFloor('Lantai 1');
      final f2 = p.totalStockForFloor('Lantai 2');
      final tot = p.totalStock;
      final costVal = tot * p.costPrice;
      sumF1 += f1;
      sumF2 += f2;
      sumTot += tot;
      sumCostVal += costVal;
      writeRow(s1, r1++, [
        xl.IntCellValue(i + 1),
        xl.TextCellValue(p.sku),
        xl.TextCellValue(p.name),
        xl.TextCellValue(p.category),
        xl.IntCellValue(p.price.round()),
        xl.IntCellValue(p.hasDiscount ? p.discountPrice!.round() : 0),
        xl.TextCellValue(
            p.hasDiscount ? '${p.discountPercent.toStringAsFixed(1)}%' : '-'),
        xl.IntCellValue(p.effectivePrice.round()),
        xl.IntCellValue(p.costPrice.round()),
        xl.TextCellValue('${p.marginPercent.toStringAsFixed(1)}%'),
        xl.IntCellValue(p.variants.length),
        xl.IntCellValue(f1),
        xl.IntCellValue(f2),
        xl.IntCellValue(tot),
        xl.IntCellValue(costVal.round()),
      ]);
    }
    writeRow(
      s1,
      r1,
      [
        xl.TextCellValue(''),
        xl.TextCellValue('TOTAL'),
        xl.TextCellValue('${products.length} Produk Master'),
        xl.TextCellValue(''),
        xl.TextCellValue(''),
        xl.TextCellValue(''),
        xl.TextCellValue(''),
        xl.TextCellValue(''),
        xl.TextCellValue(''),
        xl.TextCellValue(''),
        xl.IntCellValue(
            products.fold<int>(0, (s, p) => s + p.variants.length)),
        xl.IntCellValue(sumF1),
        xl.IntCellValue(sumF2),
        xl.IntCellValue(sumTot),
        xl.IntCellValue(sumCostVal.round()),
      ],
      style: totalStyle,
    );

    // -------------------------------------------------------------------------
    // SHEET 2: STOK VARIAN RELASIONAL (PRODUCT <-> PRODUCT_VARIANTS)
    // -------------------------------------------------------------------------
    final s2 = excel['Stok_Varian_Relasional'];
    writeRow(
      s2,
      0,
      [
        xl.TextCellValue('No'),
        xl.TextCellValue('SKU Induk'),
        xl.TextCellValue('SKU Varian / Stock Code'),
        xl.TextCellValue('Nama Produk'),
        xl.TextCellValue('Kategori'),
        xl.TextCellValue('Warna'),
        xl.TextCellValue('Ukuran'),
        xl.TextCellValue('Stok Lt. 1'),
        xl.TextCellValue('Stok Lt. 2'),
        xl.TextCellValue('Total Stok'),
        xl.TextCellValue('Status Stok'),
        xl.TextCellValue('HPP Satuan (Rp)'),
        xl.TextCellValue('Nilai Modal Varian (Rp)'),
        xl.TextCellValue('Harga Jual Efektif (Rp)'),
      ],
      style: headerStyle,
    );
    int r2 = 1;
    int varSeq = 1;
    for (final p in products) {
      for (final v in p.variants) {
        final tot = v.totalStock;
        final status = tot == 0 ? 'Habis' : (tot <= 4 ? 'Menipis' : 'Aman');
        writeRow(s2, r2++, [
          xl.IntCellValue(varSeq++),
          xl.TextCellValue(p.sku),
          xl.TextCellValue(v.skuVariant ?? '${p.sku}-${v.sizeLabel}'),
          xl.TextCellValue(p.name),
          xl.TextCellValue(p.category),
          xl.TextCellValue(v.colorName),
          xl.TextCellValue(v.sizeLabel),
          xl.IntCellValue(v.stockFloor1),
          xl.IntCellValue(v.stockFloor2),
          xl.IntCellValue(tot),
          xl.TextCellValue(status),
          xl.IntCellValue(p.costPrice.round()),
          xl.IntCellValue((tot * p.costPrice).round()),
          xl.IntCellValue(p.effectivePrice.round()),
        ]);
      }
    }

    // -------------------------------------------------------------------------
    // SHEET 3: MONITORING PEMESANAN & PENERIMAAN RESTOCK
    // -------------------------------------------------------------------------
    final s3 = excel['Restock_Pemesanan'];
    writeRow(
      s3,
      0,
      [
        xl.TextCellValue('No'),
        xl.TextCellValue('Tipe'),
        xl.TextCellValue('No. PO / Resi'),
        xl.TextCellValue('Tanggal'),
        xl.TextCellValue('Supplier / Toko'),
        xl.TextCellValue('SKU'),
        xl.TextCellValue('Produk & Varian'),
        xl.TextCellValue('Lantai'),
        xl.TextCellValue('Qty Pesan/Masuk'),
        xl.TextCellValue('Qty Diterima'),
        xl.TextCellValue('Est. Total Modal (Rp)'),
        xl.TextCellValue('Status'),
        xl.TextCellValue('Petugas'),
        xl.TextCellValue('Catatan'),
      ],
      style: headerStyle,
    );
    int r3 = 1;
    int seq3 = 1;
    for (final o in restockOrders) {
      writeRow(s3, r3++, [
        xl.IntCellValue(seq3++),
        xl.TextCellValue('PO Pemesanan'),
        xl.TextCellValue(
            o.trackingNo.isNotEmpty ? '${o.poNumber} / ${o.trackingNo}' : o.poNumber),
        xl.TextCellValue(dfShort.format(o.orderedAt)),
        xl.TextCellValue(o.supplierName),
        xl.TextCellValue(o.productSku),
        xl.TextCellValue('${o.productName} (${o.variantLabel})'),
        xl.TextCellValue(o.targetFloor),
        xl.IntCellValue(o.orderedQty),
        xl.IntCellValue(o.receivedQty),
        xl.IntCellValue(o.estimatedTotalCost.round()),
        xl.TextCellValue(o.status),
        xl.TextCellValue(o.orderedBy),
        xl.TextCellValue(o.note),
      ]);
    }
    for (final rc in restockReceipts) {
      writeRow(s3, r3++, [
        xl.IntCellValue(seq3++),
        xl.TextCellValue('Penerimaan Restock'),
        xl.TextCellValue(rc.trackingNo.isEmpty ? '-' : rc.trackingNo),
        xl.TextCellValue(dfShort.format(rc.receiptDate)),
        xl.TextCellValue(rc.supplierName),
        xl.TextCellValue('-'),
        xl.TextCellValue(rc.productName),
        xl.TextCellValue(rc.floor),
        xl.IntCellValue(rc.totalQty),
        xl.IntCellValue(rc.totalQty),
        xl.IntCellValue(0),
        xl.TextCellValue('Diterima'),
        xl.TextCellValue(rc.actorName),
        xl.TextCellValue(rc.note),
      ]);
    }

    // -------------------------------------------------------------------------
    // SHEET 4: HISTORICAL TRANSFER LANTAI
    // -------------------------------------------------------------------------
    final s4 = excel['Transfer_Lantai'];
    writeRow(
      s4,
      0,
      [
        xl.TextCellValue('No'),
        xl.TextCellValue('No. Transfer'),
        xl.TextCellValue('Waktu'),
        xl.TextCellValue('Nama Pengguna'),
        xl.TextCellValue('Role'),
        xl.TextCellValue('Kode SKU'),
        xl.TextCellValue('Item & Varian'),
        xl.TextCellValue('Dari Lantai'),
        xl.TextCellValue('Ke Lantai'),
        xl.TextCellValue('Qty'),
        xl.TextCellValue('Alasan (Reason)'),
      ],
      style: headerStyle,
    );
    int r4 = 1;
    for (int i = 0; i < floorTransfers.length; i++) {
      final t = floorTransfers[i];
      writeRow(s4, r4++, [
        xl.IntCellValue(i + 1),
        xl.TextCellValue(t.transferNo),
        xl.TextCellValue(dfDateTime.format(t.createdAt)),
        xl.TextCellValue(t.userName),
        xl.TextCellValue(t.userRole),
        xl.TextCellValue(t.productSku),
        xl.TextCellValue('${t.productName} (${t.variantLabel})'),
        xl.TextCellValue(t.fromFloor),
        xl.TextCellValue(t.toFloor),
        xl.IntCellValue(t.qty),
        xl.TextCellValue(t.reason),
      ]);
    }

    // -------------------------------------------------------------------------
    // SHEET 5: HISTORICAL AUDIT STOCK OPNAME
    // -------------------------------------------------------------------------
    final s5 = excel['Audit_Stock_Opname'];
    writeRow(
      s5,
      0,
      [
        xl.TextCellValue('No'),
        xl.TextCellValue('No. Audit'),
        xl.TextCellValue('Waktu Opname'),
        xl.TextCellValue('Lantai'),
        xl.TextCellValue('Kategori'),
        xl.TextCellValue('Petugas'),
        xl.TextCellValue('Role'),
        xl.TextCellValue('Varian Dicek'),
        xl.TextCellValue('Jml Selisih'),
        xl.TextCellValue('Selisih Qty'),
        xl.TextCellValue('Status Verifikasi'),
        xl.TextCellValue('Auditor'),
        xl.TextCellValue('Catatan'),
      ],
      style: headerStyle,
    );
    int r5 = 1;
    for (int i = 0; i < stockOpnameAudits.length; i++) {
      final a = stockOpnameAudits[i];
      writeRow(s5, r5++, [
        xl.IntCellValue(i + 1),
        xl.TextCellValue(a.auditNo),
        xl.TextCellValue(dfDateTime.format(a.conductedAt)),
        xl.TextCellValue(a.floor),
        xl.TextCellValue(a.categoryFilter),
        xl.TextCellValue(a.conductedBy),
        xl.TextCellValue(a.conductedRole),
        xl.IntCellValue(a.totalVariantsChecked),
        xl.IntCellValue(a.discrepancyCount),
        xl.IntCellValue(a.totalQtyVariance),
        xl.TextCellValue(a.auditStatus),
        xl.TextCellValue(a.auditedBy ?? '-'),
        xl.TextCellValue(a.auditNote ?? a.note),
      ]);
    }

    final encoded = excel.encode();
    return Uint8List.fromList(encoded ?? const []);
  }

  /// Simpan & bagikan file Excel Inventory (.xlsx) khusus Supervisor/Owner
  static Future<String> exportInventoryExcelFile({
    required StoreSettings settings,
    required String exportedBy,
    required String exportedRole,
    required List<Product> products,
    required List<RestockReceipt> restockReceipts,
    required List<RestockOrderRecord> restockOrders,
    required List<FloorTransferRecord> floorTransfers,
    required List<StockOpnameAuditRecord> stockOpnameAudits,
  }) async {
    final bytes = buildInventoryExcelBytes(
      settings: settings,
      exportedBy: exportedBy,
      exportedRole: exportedRole,
      products: products,
      restockReceipts: restockReceipts,
      restockOrders: restockOrders,
      floorTransfers: floorTransfers,
      stockOpnameAudits: stockOpnameAudits,
    );
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    final fileName = 'Inventory_Stok_LyAndCo_$stamp.xlsx';
    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              name: fileName,
              mimeType:
                  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          subject: 'Data Inventory & Stok ${settings.storeName}',
        ),
      );
      return fileName;
    }
    final savedPath = await _saveBytesToExportFile(bytes, fileName);
    if (Platform.isAndroid || Platform.isIOS) {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(savedPath)],
          subject: 'Data Inventory & Stok ${settings.storeName}',
          text: 'Penarikan data relasional stok & katalog ($fileName)',
        ),
      );
    }
    return savedPath;
  }
}
