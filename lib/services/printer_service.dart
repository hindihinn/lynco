import 'dart:convert';
import 'dart:io' show Socket;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';
import 'report_export_service.dart';

/// Service Cetak Struk Pembelian & Hangtag Produk Butik Ly & Co.
/// Mendukung:
/// 1. Wi-Fi Thermal Printer (Direct TCP/IP ESC/POS port 9100)
/// 2. Bluetooth Printer (BT Print Service / 58mm & 80mm Thermal Layout + ESC/POS)
/// 3. System / AirPrint / Mopria PDF Layout
class PrinterService {
  static final _df = DateFormat('dd/MM/yyyy HH:mm');

  static String _ascii(String input) => input
      .replaceAll('•', '|')
      .replaceAll('—', '-')
      .replaceAll('–', '-')
      .replaceAll('→', '->')
      .replaceAll('×', 'x');

  static String _lr(String left, String right, int width) {
    final l = _ascii(left);
    final r = _ascii(right);
    final space = width - l.length - r.length;
    if (space <= 1) return '$l $r';
    return '$l${' ' * space}$r';
  }

  /// Membangun perintah ESC/POS mentah untuk Struk Pembelian (58mm / 80mm)
  static Uint8List buildReceiptEscPosBytes(
    TransactionRecord tx,
    StoreSettings settings, {
    int paperWidthMm = 58,
  }) {
    final w = paperWidthMm >= 80 ? 48 : 32;
    final sep = '-' * w;
    final bytes = <int>[];

    void addText(String s) => bytes.addAll(utf8.encode('${_ascii(s)}\n'));
    void cmd(List<int> c) => bytes.addAll(c);

    // ESC @ (Init printer)
    cmd([0x1B, 0x40]);
    // Center align + Bold
    cmd([0x1B, 0x61, 0x01]);
    cmd([0x1B, 0x45, 0x01]);
    addText(settings.storeName.toUpperCase());
    cmd([0x1B, 0x45, 0x00]);
    addText(settings.tagline);
    if (settings.address.isNotEmpty) addText(settings.address);
    if (settings.csContact.isNotEmpty) {
      addText('CS: ${settings.csContact}');
    }
    if (settings.phone.isNotEmpty) {
      addText('Telp: ${settings.phone}');
    }
    if (settings.instagram.isNotEmpty) {
      addText('IG: ${settings.instagram}');
    }
    addText(sep);

    // Left align metadata
    cmd([0x1B, 0x61, 0x00]);
    addText(_lr('No. Struk', tx.invoiceNo, w));
    addText(_lr('Tanggal', _df.format(tx.createdAt), w));
    addText(_lr('Kasir', tx.cashierName, w));
    addText(_lr('Lantai', tx.floor, w));
    addText(_lr('Pelanggan', tx.memberName, w));
    addText(sep);

    for (final item in tx.items) {
      addText('${item.productName} (${item.colorName}/${item.sizeLabel})');
      addText(
        _lr(
          ' ${item.qty} x ${LyFormat.rupiah(item.unitPrice)}',
          LyFormat.rupiah(item.lineTotal),
          w,
        ),
      );
      if (item.discountAmount > 0) {
        addText(_lr('  Diskon Item', '-${LyFormat.rupiah(item.discountAmount)}', w));
      }
    }
    addText(sep);
    addText(_lr('Subtotal', LyFormat.rupiah(tx.subtotal), w));
    if (tx.productDiscount > 0) {
      addText(_lr('Diskon Produk', '-${LyFormat.rupiah(tx.productDiscount)}', w));
    }
    if (tx.memberDiscount > 0) {
      addText(_lr('Diskon Member', '-${LyFormat.rupiah(tx.memberDiscount)}', w));
    }
    if (tx.voucherDiscount > 0) {
      addText(_lr('Voucher ${tx.voucherCode ?? ''}',
          '-${LyFormat.rupiah(tx.voucherDiscount)}', w));
    }
    addText(_lr('PPN', LyFormat.rupiah(tx.taxAmount), w));

    cmd([0x1B, 0x45, 0x01]);
    addText(_lr('TOTAL BAYAR', LyFormat.rupiah(tx.totalAmount), w));
    cmd([0x1B, 0x45, 0x00]);

    if (tx.isSplitPayment) {
      addText('Pembayaran Split:');
      for (final sp in tx.paymentSplits) {
        addText(_lr(' - ${sp.method}', LyFormat.rupiah(sp.amount), w));
      }
    } else {
      addText(_lr('Metode Bayar', tx.paymentMethod, w));
    }
    if (tx.cashPortion > 0) {
      addText(_lr('Tunai Diterima', LyFormat.rupiah(tx.cashReceived), w));
      addText(_lr('Kembalian', LyFormat.rupiah(tx.changeAmount), w));
    }
    addText(sep);

    // Footer centered
    cmd([0x1B, 0x61, 0x01]);
    if (settings.receiptFooter.isNotEmpty) {
      addText(settings.receiptFooter);
    }
    addText('Terima Kasih - ${settings.storeName}');
    bytes.addAll([0x0A, 0x0A, 0x0A]);
    // Partial cut (GS V 66 0)
    cmd([0x1D, 0x56, 0x42, 0x00]);

    return Uint8List.fromList(bytes);
  }

  /// Membangun perintah ESC/POS mentah untuk Label Hangtag Produk (termasuk 2 harga diskon)
  static Uint8List buildHangtagEscPosBytes(
    Product product,
    StoreSettings settings, {
    int copies = 1,
    int paperWidthMm = 58,
  }) {
    final w = paperWidthMm >= 80 ? 48 : 32;
    final sep = '=' * w;
    final bytes = <int>[];

    void addText(String s) => bytes.addAll(utf8.encode('${_ascii(s)}\n'));
    void cmd(List<int> c) => bytes.addAll(c);

    for (int i = 0; i < copies.clamp(1, 50); i++) {
      cmd([0x1B, 0x40]);
      cmd([0x1B, 0x61, 0x01]);
      cmd([0x1B, 0x45, 0x01]);
      addText(settings.storeName.toUpperCase());
      cmd([0x1B, 0x45, 0x00]);
      addText(settings.tagline);
      addText(sep);
      cmd([0x1B, 0x45, 0x01]);
      addText(product.name);
      cmd([0x1B, 0x45, 0x00]);
      addText('${product.sku} | ${product.category.toUpperCase()}');
      addText('');
      if (product.hasDiscount) {
        addText('Harga Awal: ${LyFormat.rupiah(product.price)}');
        cmd([0x1B, 0x45, 0x01]);
        addText(
          'DISKON -${product.discountPercent.round()}%: ${LyFormat.rupiah(product.effectivePrice)}',
        );
        cmd([0x1B, 0x45, 0x00]);
      } else {
        cmd([0x1B, 0x45, 0x01]);
        addText(LyFormat.rupiah(product.price));
        cmd([0x1B, 0x45, 0x00]);
      }
      addText('');
      addText(
        '${product.uniqueColors.length} Warna | ${product.uniqueSizes.join(", ")}',
      );
      if (settings.instagram.isNotEmpty) addText(settings.instagram);
      addText(sep);
      bytes.addAll([0x0A, 0x0A]);
      cmd([0x1D, 0x56, 0x42, 0x00]);
    }
    return Uint8List.fromList(bytes);
  }

  /// Kirim langsung ESC/POS via Wi-Fi TCP Raw Socket (Port 9100)
  static Future<void> sendRawTcpEscPos({
    required String ip,
    required int port,
    required Uint8List data,
  }) async {
    if (kIsWeb) {
      throw UnsupportedError(
        'Direct TCP Socket tidak didukung di browser Web. Gunakan Print System / Wi-Fi AirPrint.',
      );
    }
    final socket = await Socket.connect(
      ip.trim(),
      port,
      timeout: const Duration(seconds: 4),
    );
    try {
      socket.add(data);
      await socket.flush();
    } finally {
      await socket.close();
    }
  }

  /// Generate PDF Struk Thermal 58mm / 80mm untuk cetak BT / Wi-Fi / System Printer
  static Future<Uint8List> buildReceiptThermalPdfBytes(
    TransactionRecord tx,
    StoreSettings settings, {
    int paperWidthMm = 58,
  }) async {
    final doc = pw.Document(title: 'Struk #${tx.invoiceNo}');
    final logoBytes = await ReportExportService.resolveStoreLogoBytes(settings);
    pw.MemoryImage? logoImg;
    if (logoBytes != null) {
      try {
        logoImg = pw.MemoryImage(logoBytes);
      } catch (_) {}
    }

    final rollWidth = paperWidthMm >= 80
        ? 80 * PdfPageFormat.mm
        : 58 * PdfPageFormat.mm;
    final pageFormat = PdfPageFormat(
      rollWidth,
      double.infinity,
      marginAll: 4 * PdfPageFormat.mm,
    );

    doc.addPage(
      pw.Page(
        pageFormat: pageFormat,
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            if (logoImg != null)
              pw.Center(
                child: pw.Container(
                  width: 34,
                  height: 34,
                  margin: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Image(logoImg, fit: pw.BoxFit.contain),
                ),
              ),
            pw.Text(
              _ascii(settings.storeName.toUpperCase()),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              _ascii(settings.tagline),
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 7),
            ),
            if (settings.address.isNotEmpty)
              pw.Text(
                _ascii(settings.address),
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 7),
              ),
            if (settings.csContact.isNotEmpty || settings.phone.isNotEmpty)
              pw.Text(
                _ascii(
                  'CS: ${settings.csContact.isNotEmpty ? settings.csContact : settings.phone} | IG: ${settings.instagram}',
                ),
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 6.8),
              ),
            pw.Divider(thickness: 0.6),
            _pdfRow('Struk', '#${tx.invoiceNo}'),
            _pdfRow('Waktu', _df.format(tx.createdAt)),
            _pdfRow('Kasir', tx.cashierName),
            _pdfRow('Lantai', tx.floor),
            _pdfRow('Pelanggan', tx.memberName),
            pw.Divider(thickness: 0.6),
            ...tx.items.map(
              (i) => pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 3),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      _ascii('${i.qty}x ${i.productName}'),
                      style: pw.TextStyle(
                          fontSize: 7.8, fontWeight: pw.FontWeight.bold),
                    ),
                    _pdfRow(
                      '  ${i.colorName}/${i.sizeLabel}',
                      LyFormat.rupiah(i.lineTotal),
                    ),
                  ],
                ),
              ),
            ),
            pw.Divider(thickness: 0.6),
            _pdfRow('Subtotal', LyFormat.rupiah(tx.subtotal)),
            if (tx.productDiscount > 0)
              _pdfRow('Diskon Produk', '-${LyFormat.rupiah(tx.productDiscount)}'),
            if (tx.memberDiscount > 0)
              _pdfRow('Diskon Member', '-${LyFormat.rupiah(tx.memberDiscount)}'),
            if (tx.voucherDiscount > 0)
              _pdfRow(
                'Voucher (${tx.voucherCode ?? ''})',
                '-${LyFormat.rupiah(tx.voucherDiscount)}',
              ),
            _pdfRow('PPN', LyFormat.rupiah(tx.taxAmount)),
            pw.SizedBox(height: 2),
            _pdfRow(
              'TOTAL BAYAR',
              LyFormat.rupiah(tx.totalAmount),
              bold: true,
              fontSize: 9,
            ),
            if (tx.isSplitPayment) ...[
              pw.SizedBox(height: 2),
              pw.Text(
                'Rincian Split Payment:',
                style: pw.TextStyle(
                    fontSize: 7, fontWeight: pw.FontWeight.bold),
              ),
              ...tx.paymentSplits.map(
                (sp) => _pdfRow('  ${sp.method}', LyFormat.rupiah(sp.amount)),
              ),
            ] else
              _pdfRow('Metode Bayar', tx.paymentMethod),
            if (tx.cashPortion > 0) ...[
              _pdfRow('Tunai Diterima', LyFormat.rupiah(tx.cashReceived)),
              _pdfRow('Kembalian', LyFormat.rupiah(tx.changeAmount)),
            ],
            pw.Divider(thickness: 0.6),
            if (settings.receiptFooter.isNotEmpty)
              pw.Text(
                _ascii(settings.receiptFooter),
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 6.8),
              ),
          ],
        ),
      ),
    );
    return doc.save();
  }

  /// Generate PDF Label Hangtag Butik (54x85mm) dengan 2 harga coret + bold bila diskon
  static Future<Uint8List> buildHangtagPdfBytes(
    Product product,
    StoreSettings settings, {
    int copies = 1,
  }) async {
    final doc = pw.Document(title: 'Hangtag ${product.sku}');
    final logoBytes = await ReportExportService.resolveStoreLogoBytes(settings);
    pw.MemoryImage? logoImg;
    if (logoBytes != null) {
      try {
        logoImg = pw.MemoryImage(logoBytes);
      } catch (_) {}
    }

    const labelFormat = PdfPageFormat(
      54 * PdfPageFormat.mm,
      85 * PdfPageFormat.mm,
      marginAll: 4 * PdfPageFormat.mm,
    );
    const espresso = PdfColor.fromInt(0xFF3A2A20);
    const brass = PdfColor.fromInt(0xFFC4A062);
    const muted = PdfColor.fromInt(0xFF725E51);
    const red = PdfColor.fromInt(0xFFB63E3E);

    for (int c = 0; c < copies.clamp(1, 50); c++) {
      doc.addPage(
        pw.Page(
          pageFormat: labelFormat,
          build: (_) => pw.Container(
            padding: const pw.EdgeInsets.all(6),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: brass, width: 1.3),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Column(
                  children: [
                    pw.Container(
                      width: 9,
                      height: 9,
                      decoration: pw.BoxDecoration(
                        shape: pw.BoxShape.circle,
                        border: pw.Border.all(color: brass, width: 1.2),
                      ),
                    ),
                    pw.SizedBox(height: 5),
                    if (logoImg != null)
                      pw.Container(
                        width: 24,
                        height: 24,
                        margin: const pw.EdgeInsets.only(bottom: 3),
                        child: pw.Image(logoImg, fit: pw.BoxFit.contain),
                      ),
                    pw.Text(
                      _ascii(settings.storeName.toUpperCase()),
                      style: pw.TextStyle(
                        fontSize: 11,
                        fontWeight: pw.FontWeight.bold,
                        color: espresso,
                      ),
                    ),
                    pw.Text(
                      _ascii(settings.tagline),
                      style: const pw.TextStyle(fontSize: 6, color: muted),
                    ),
                  ],
                ),
                pw.Divider(color: brass, thickness: 0.6),
                pw.Column(
                  children: [
                    pw.Text(
                      _ascii(product.name),
                      textAlign: pw.TextAlign.center,
                      maxLines: 2,
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                        color: espresso,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      _ascii('${product.sku} | ${product.category.toUpperCase()}'),
                      style: const pw.TextStyle(fontSize: 6.5, color: muted),
                    ),
                    pw.SizedBox(height: 6),
                    if (product.hasDiscount) ...[
                      pw.Text(
                        LyFormat.rupiah(product.price),
                        style: const pw.TextStyle(
                          fontSize: 8.5,
                          color: muted,
                          decoration: pw.TextDecoration.lineThrough,
                        ),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        LyFormat.rupiah(product.effectivePrice),
                        style: pw.TextStyle(
                          fontSize: 13.5,
                          fontWeight: pw.FontWeight.bold,
                          color: red,
                        ),
                      ),
                      pw.Text(
                        'HEMAT ${product.discountPercent.round()}%',
                        style: pw.TextStyle(
                          fontSize: 6.5,
                          fontWeight: pw.FontWeight.bold,
                          color: red,
                        ),
                      ),
                    ] else
                      pw.Text(
                        LyFormat.rupiah(product.price),
                        style: pw.TextStyle(
                          fontSize: 13,
                          fontWeight: pw.FontWeight.bold,
                          color: espresso,
                        ),
                      ),
                  ],
                ),
                pw.Column(
                  children: [
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.code128(),
                      data: product.sku.isEmpty ? 'LYCO' : product.sku,
                      width: 96,
                      height: 22,
                      drawText: false,
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      _ascii(
                        '${product.uniqueColors.length} Warna | ${product.uniqueSizes.join(", ")}',
                      ),
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(fontSize: 6, color: muted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    return doc.save();
  }

  static pw.Widget _pdfRow(
    String k,
    String v, {
    bool bold = false,
    double fontSize = 7.4,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Text(
              _ascii(k),
              style: pw.TextStyle(
                fontSize: fontSize,
                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ),
          pw.Text(
            _ascii(v),
            style: pw.TextStyle(
              fontSize: fontSize,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}

/// Dialog Pilihan Printer Bluetooth (BT) / Wi-Fi (TCP 9100) / System Print
/// untuk mencetak Struk Pembelian maupun Label Hangtag Produk.
void showPrinterActionDialog({
  required BuildContext context,
  required PosProvider pos,
  required String title,
  TransactionRecord? receiptTx,
  Product? hangtagProduct,
}) {
  final cfg = pos.printerConfig;
  String connType = cfg.connectionType; // 'wifi', 'bluetooth', 'system'
  int paperMm = cfg.paperWidthMm;
  int copies = 1;
  final ipCtrl = TextEditingController(text: cfg.wifiIp);
  final portCtrl = TextEditingController(text: cfg.wifiPort.toString());
  final btNameCtrl = TextEditingController(text: cfg.bluetoothName);
  final btAddrCtrl = TextEditingController(text: cfg.bluetoothAddress);
  bool printing = false;
  String? statusMsg;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) => Dialog(
        backgroundColor: LyColors.alabaster,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.print_rounded,
                        color: LyColors.champagneBrass, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.cormorantGaramond(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: printing ? null : () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Pilih Koneksi Printer',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      avatar: const Icon(Icons.wifi_rounded, size: 16),
                      label: const Text('Wi-Fi Printer'),
                      selected: connType == 'wifi',
                      onSelected: (_) => setModalState(() {
                        connType = 'wifi';
                        statusMsg = null;
                      }),
                    ),
                    ChoiceChip(
                      avatar: const Icon(Icons.bluetooth_rounded, size: 16),
                      label: const Text('Bluetooth (BT)'),
                      selected: connType == 'bluetooth',
                      onSelected: (_) => setModalState(() {
                        connType = 'bluetooth';
                        statusMsg = null;
                      }),
                    ),
                    ChoiceChip(
                      avatar: const Icon(Icons.print_outlined, size: 16),
                      label: const Text('System / PDF'),
                      selected: connType == 'system',
                      onSelected: (_) => setModalState(() {
                        connType = 'system';
                        statusMsg = null;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (connType == 'wifi') ...[
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: ipCtrl,
                          decoration: const InputDecoration(
                            labelText: 'IP Printer Wi-Fi / LAN',
                            hintText: '192.168.1.100',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 1,
                        child: TextField(
                          controller: portCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Port',
                            hintText: '9100',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Mengirim ESC/POS langsung ke printer thermal Wi-Fi/LAN pada port 9100.',
                    style:
                        TextStyle(fontSize: 11, color: LyColors.espressoMuted),
                  ),
                ] else if (connType == 'bluetooth') ...[
                  TextField(
                    controller: btNameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Perangkat Bluetooth',
                      hintText: 'Contoh: RPP02N / Panda PRJ-58',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: btAddrCtrl,
                    decoration: const InputDecoration(
                      labelText: 'MAC Address Bluetooth',
                      hintText: 'Contoh: 00:11:22:33:44:55',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Membuka dialog cetak Bluetooth / Thermal Print Service perangkat untuk printer BT yang terpairing.',
                    style:
                        TextStyle(fontSize: 11, color: LyColors.espressoMuted),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (receiptTx != null)
                      Expanded(
                        child: SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(value: 58, label: Text('58 mm')),
                            ButtonSegment(value: 80, label: Text('80 mm')),
                          ],
                          selected: {paperMm},
                          onSelectionChanged: (s) =>
                              setModalState(() => paperMm = s.first),
                        ),
                      ),
                    if (hangtagProduct != null) ...[
                      const Text(
                        'Jumlah Label:',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: copies <= 1
                            ? null
                            : () => setModalState(() => copies--),
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                      ),
                      Text(
                        '$copies',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        onPressed: copies >= 20
                            ? null
                            : () => setModalState(() => copies++),
                        icon: const Icon(Icons.add_circle_outline_rounded),
                      ),
                    ],
                  ],
                ),
                if (statusMsg != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: LyColors.warmCanvas,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: LyColors.oakBorder),
                    ),
                    child: Text(
                      statusMsg!,
                      style: const TextStyle(
                          fontSize: 11.5, color: LyColors.espresso),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: printing
                      ? null
                      : () async {
                          setModalState(() {
                            printing = true;
                            statusMsg = null;
                          });
                          final nextCfg = PrinterConfig(
                            connectionType: connType,
                            wifiIp: ipCtrl.text.trim(),
                            wifiPort: int.tryParse(portCtrl.text.trim()) ?? 9100,
                            bluetoothName: btNameCtrl.text.trim(),
                            bluetoothAddress: btAddrCtrl.text.trim(),
                            paperWidthMm: paperMm,
                          );
                          await pos.updatePrinterConfig(nextCfg);

                          try {
                            if (connType == 'wifi') {
                              final escBytes = receiptTx != null
                                  ? PrinterService.buildReceiptEscPosBytes(
                                      receiptTx,
                                      pos.settings,
                                      paperWidthMm: paperMm,
                                    )
                                  : PrinterService.buildHangtagEscPosBytes(
                                      hangtagProduct!,
                                      pos.settings,
                                      copies: copies,
                                      paperWidthMm: paperMm,
                                    );
                              await PrinterService.sendRawTcpEscPos(
                                ip: nextCfg.wifiIp,
                                port: nextCfg.wifiPort,
                                data: escBytes,
                              );
                              if (ctx.mounted) {
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Berhasil kirim cetak ke Printer Wi-Fi (${nextCfg.wifiIp}:${nextCfg.wifiPort}).',
                                    ),
                                  ),
                                );
                              }
                            } else {
                              final pdfBytes = receiptTx != null
                                  ? await PrinterService
                                      .buildReceiptThermalPdfBytes(
                                      receiptTx,
                                      pos.settings,
                                      paperWidthMm: paperMm,
                                    )
                                  : await PrinterService.buildHangtagPdfBytes(
                                      hangtagProduct!,
                                      pos.settings,
                                      copies: copies,
                                    );
                              final docTitle = receiptTx != null
                                  ? 'Struk_${receiptTx.invoiceNo}.pdf'
                                  : 'Hangtag_${hangtagProduct!.sku}.pdf';
                              await Printing.layoutPdf(
                                name: docTitle,
                                onLayout: (_) async => pdfBytes,
                              );
                              if (ctx.mounted) Navigator.pop(ctx);
                            }
                          } catch (e) {
                            setModalState(() {
                              printing = false;
                              statusMsg =
                                  'Koneksi Wi-Fi/BT gagal ($e). Anda dapat memilih mode "System / PDF" untuk cetak lewat antrean printer perangkat.';
                            });
                          }
                        },
                  icon: printing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: LyColors.alabaster,
                          ),
                        )
                      : Icon(
                          connType == 'wifi'
                              ? Icons.wifi_rounded
                              : (connType == 'bluetooth'
                                  ? Icons.bluetooth_rounded
                                  : Icons.print_rounded),
                          size: 18,
                        ),
                  label: Text(
                    printing
                        ? 'Mengirim ke Printer...'
                        : (connType == 'wifi'
                            ? 'Cetak via Wi-Fi Printer'
                            : (connType == 'bluetooth'
                                ? 'Cetak via Bluetooth (BT)'
                                : 'Cetak / Preview Printer')),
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
