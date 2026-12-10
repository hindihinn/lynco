import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../services/printer_service.dart';
import '../theme/app_theme.dart';
import 'fluted_wood_painter.dart';

/// Dialog Struk Digital Butik Ly & Co. yang bisa dipakai ulang
/// baik setelah Checkout maupun dari Riwayat Transaksi.
void showBoutiqueReceiptDialog(
  BuildContext context,
  TransactionRecord tx,
  StoreSettings settings,
) {
  final df = DateFormat('dd MMM yyyy • HH:mm');
  showDialog(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
      backgroundColor: LyColors.pureWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: LyColors.champagneBrass.withValues(alpha: 0.6)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400, maxHeight: 680),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: tx.status == 'Selesai'
                      ? LyColors.statusGreenBg
                      : LyColors.statusRedBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  tx.status == 'Selesai'
                      ? Icons.check_circle_rounded
                      : Icons.cancel_rounded,
                  color: tx.status == 'Selesai'
                      ? LyColors.statusGreen
                      : LyColors.statusRed,
                  size: 34,
                ),
              ),
              const SizedBox(height: 10),
              LyBrandLogo(
                name: settings.storeName,
                tagline: settings.tagline,
                fontSize: 28,
                centered: true,
                logoBytes: settings.logoBytes,
                logoUrl: settings.logoUrl,
              ),
              if (settings.address.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  settings.address,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    color: LyColors.espressoMuted,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: LyColors.warmCanvas,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '#${tx.invoiceNo} • ${tx.floor} • ${tx.paymentMethod}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: LyColors.espresso,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${df.format(tx.createdAt)} • Kasir: ${tx.cashierName}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  color: LyColors.espressoMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Pelanggan: ${tx.memberName}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: LyColors.espresso,
                ),
              ),
              const Divider(height: 22),
              ...tx.items.map(
                (i) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${i.qty}x ${i.productName}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '${i.colorName} • ${i.sizeLabel}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: LyColors.espressoMuted,
                              ),
                            ),
                            if (i.note != null && i.note!.isNotEmpty)
                              Text(
                                'Catatan: ${i.note}',
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  color: LyColors.champagneBrass,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        LyFormat.rupiah(i.lineTotal),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 20),
              _receiptRow(
                tx.productDiscount > 0 ? 'Subtotal Harga Awal' : 'Subtotal',
                tx.subtotal,
              ),
              if (tx.productDiscount > 0)
                _receiptRow('Diskon Produk / Hangtag', -tx.productDiscount),
              if (tx.memberDiscount > 0)
                _receiptRow('Diskon Member', -tx.memberDiscount),
              if (tx.voucherDiscount > 0)
                _receiptRow('Voucher (${tx.voucherCode ?? ''})', -tx.voucherDiscount),
              _receiptRow('PPN', tx.taxAmount),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'TOTAL BAYAR',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    LyFormat.rupiah(tx.totalAmount),
                    style: GoogleFonts.cormorantGaramond(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (tx.isSplitPayment) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: LyColors.warmCanvas,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: LyColors.oakBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'RINCIAN SPLIT PAYMENT',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: LyColors.espressoMuted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...tx.paymentSplits.map(
                        (s) => _receiptRow(s.method, s.amount),
                      ),
                      if (tx.changeAmount > 0)
                        _receiptRow('Kembalian Tunai', tx.changeAmount),
                    ],
                  ),
                ),
              ] else if (tx.paymentMethod == 'Tunai') ...[
                const SizedBox(height: 4),
                _receiptRow('Tunai Diterima', tx.cashReceived),
                _receiptRow('Kembalian', tx.changeAmount),
              ],
              const SizedBox(height: 12),
              // Kontak Toko / Customer Service (Item 9)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: LyColors.warmCanvas,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: LyColors.champagneBrass.withValues(alpha: 0.5),
                  ),
                ),
                child: Column(
                  children: [
                    const Text(
                      'KONTAK TOKO / CUSTOMER SERVICE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                        color: LyColors.espresso,
                      ),
                    ),
                    const SizedBox(height: 3),
                    if (settings.csContact.trim().isNotEmpty)
                      Text(
                        settings.csContact.trim(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: LyColors.espresso,
                        ),
                      ),
                    if (settings.phone.trim().isNotEmpty ||
                        settings.instagram.trim().isNotEmpty)
                      Text(
                        [
                          if (settings.phone.trim().isNotEmpty)
                            'Telp: ${settings.phone.trim()}',
                          if (settings.instagram.trim().isNotEmpty)
                            'IG: ${settings.instagram.trim()}',
                        ].join(' • '),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: LyColors.espressoMuted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: LyColors.alabaster,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: LyColors.oakBorder),
                ),
                child: Text(
                  settings.receiptFooter,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11,
                    color: LyColors.espressoMuted,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    final pos = context.read<PosProvider>();
                    showPrinterActionDialog(
                      context: context,
                      pos: pos,
                      title: 'Print Struk (BT / Wi-Fi)',
                      receiptTx: tx,
                    );
                  },
                  icon: const Icon(Icons.print_outlined, size: 17),
                  label: const Text('Print Struk (BT / Wi-Fi)'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Selesai'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _receiptRow(String label, double val) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: LyColors.espressoMuted),
          ),
        ),
        Text(
          LyFormat.rupiah(val),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class CartPanel extends StatefulWidget {
  final bool isBottomSheet;
  final double panelWidth;
  const CartPanel({
    super.key,
    this.isBottomSheet = false,
    this.panelWidth = 352,
  });

  @override
  State<CartPanel> createState() => _CartPanelState();
}

class _CartPanelState extends State<CartPanel> {
  final TextEditingController voucherCtrl = TextEditingController();

  @override
  void dispose() {
    voucherCtrl.dispose();
    super.dispose();
  }

  void _applyVoucher(PosProvider pos, String code) {
    voucherCtrl.text = code;
    final err = pos.applyVoucherCode(code);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  void _openCheckoutDialog(BuildContext context, PosProvider pos) {
    String method = 'QRIS';
    final totalRounded = pos.grandTotal.ceil();
    final halfRounded = (totalRounded / 2).round();
    final cashCtrl = TextEditingController(text: totalRounded.toString());
    String splitMethod1 = 'Tunai';
    String splitMethod2 = 'QRIS';
    final splitAmt1Ctrl = TextEditingController(text: halfRounded.toString());
    final splitAmt2Ctrl =
        TextEditingController(text: (totalRounded - halfRounded).toString());
    bool processing = false;

    const baseMethods = ['Tunai', 'QRIS', 'Kartu EDC', 'Transfer Bank'];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final cashVal = double.tryParse(
                  cashCtrl.text.replaceAll(RegExp(r'[^0-9.]'), '')) ??
              0;
          final splitVal1 = double.tryParse(
                  splitAmt1Ctrl.text.replaceAll(RegExp(r'[^0-9.]'), '')) ??
              0;
          final splitVal2 = double.tryParse(
                  splitAmt2Ctrl.text.replaceAll(RegExp(r'[^0-9.]'), '')) ??
              0;
          final splitSum = splitVal1 + splitVal2;
          final isSplit = method == 'Split Bayar';
          final isSplitSameMethod = isSplit && splitMethod1 == splitMethod2;
          final isSplitInvalid = isSplit &&
              (isSplitSameMethod ||
                  splitVal1 <= 0 ||
                  splitVal2 <= 0 ||
                  splitSum < pos.grandTotal);
          final isCashShort = method == 'Tunai' && cashVal < pos.grandTotal;
          final change = isSplit
              ? (splitSum - pos.grandTotal).clamp(0, double.infinity)
              : (cashVal - pos.grandTotal).clamp(0, double.infinity);

          return Dialog(
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            backgroundColor: LyColors.alabaster,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 500, maxHeight: 700),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Pembayaran Kasir',
                            style: GoogleFonts.cormorantGaramond(
                              fontSize: 25,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed:
                              processing ? null : () => Navigator.pop(ctx),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    FlutedWoodBox(
                      dark: true,
                      showBrassTrim: true,
                      borderRadius: BorderRadius.circular(16),
                      padding: const EdgeInsets.all(15),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Total Tagihan',
                                style: TextStyle(
                                  color: LyColors.brassLight,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                '${pos.cartItemCount} item • ${pos.activeFloor == 'Semua' ? 'Lantai 1' : pos.activeFloor}',
                                style: TextStyle(
                                  color:
                                      LyColors.alabaster.withValues(alpha: 0.72),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                          Flexible(
                            child: Text(
                              LyFormat.rupiah(pos.grandTotal),
                              style: GoogleFonts.cormorantGaramond(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                color: LyColors.alabaster,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Metode Pembayaran',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        'QRIS',
                        'Tunai',
                        'Kartu EDC',
                        'Transfer Bank',
                        'Split Bayar',
                      ].map((m) {
                        final sel = method == m;
                        return ChoiceChip(
                          label: Text(m),
                          selected: sel,
                          selectedColor: LyColors.espresso,
                          labelStyle: TextStyle(
                            color: sel ? LyColors.alabaster : LyColors.espresso,
                            fontWeight: FontWeight.w600,
                          ),
                          onSelected: (_) => setModalState(() => method = m),
                        );
                      }).toList(),
                    ),
                    if (isSplit) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: LyColors.pureWhite,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: LyColors.champagneBrass.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Split Payment (2 Metode)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                  ),
                                ),
                                _quickCashChip('Bagi 50 / 50', () {
                                  setModalState(() {
                                    splitAmt1Ctrl.text = halfRounded.toString();
                                    splitAmt2Ctrl.text =
                                        (totalRounded - halfRounded).toString();
                                  });
                                }),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: DropdownButtonFormField<String>(
                                    key: ValueKey('sp1-$splitMethod1'),
                                    initialValue: splitMethod1,
                                    isExpanded: true,
                                    isDense: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Metode 1',
                                    ),
                                    items: baseMethods
                                        .map((m) => DropdownMenuItem(
                                            value: m, child: Text(m)))
                                        .toList(),
                                    onChanged: (v) => setModalState(
                                        () => splitMethod1 = v ?? 'Tunai'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 6,
                                  child: TextField(
                                    controller: splitAmt1Ctrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Nominal 1 (Rp)',
                                      isDense: true,
                                    ),
                                    onChanged: (val) {
                                      final v1 = double.tryParse(val.replaceAll(
                                              RegExp(r'[^0-9.]'), '')) ??
                                          0;
                                      final rem = (pos.grandTotal - v1)
                                          .clamp(0, double.infinity)
                                          .ceil();
                                      setModalState(() {
                                        splitAmt2Ctrl.text = rem.toString();
                                      });
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: DropdownButtonFormField<String>(
                                    key: ValueKey('sp2-$splitMethod2'),
                                    initialValue: splitMethod2,
                                    isExpanded: true,
                                    isDense: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Metode 2',
                                    ),
                                    items: baseMethods
                                        .map((m) => DropdownMenuItem(
                                            value: m, child: Text(m)))
                                        .toList(),
                                    onChanged: (v) => setModalState(
                                        () => splitMethod2 = v ?? 'QRIS'),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  flex: 6,
                                  child: TextField(
                                    controller: splitAmt2Ctrl,
                                    keyboardType: TextInputType.number,
                                    decoration: const InputDecoration(
                                      labelText: 'Nominal 2 (Rp)',
                                      isDense: true,
                                    ),
                                    onChanged: (_) => setModalState(() {}),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: isSplitInvalid
                                    ? LyColors.statusRedBg
                                    : LyColors.statusGreenBg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      isSplitSameMethod
                                          ? 'Pilih 2 metode yang berbeda'
                                          : (splitSum < pos.grandTotal
                                              ? 'Kurang Bayar'
                                              : (change > 0
                                                  ? 'Split Sesuai • Kembalian'
                                                  : 'Split Payment Sesuai')),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: isSplitInvalid
                                            ? LyColors.statusRed
                                            : LyColors.statusGreen,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    isSplitSameMethod
                                        ? ''
                                        : LyFormat.rupiah(
                                            splitSum < pos.grandTotal
                                                ? pos.grandTotal - splitSum
                                                : (change > 0
                                                    ? change
                                                    : splitSum),
                                          ),
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w800,
                                      color: isSplitInvalid
                                          ? LyColors.statusRed
                                          : LyColors.statusGreen,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (method == 'Tunai') ...[
                      const SizedBox(height: 14),
                      TextField(
                        controller: cashCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Uang Tunai Diterima (Rp)',
                          prefixText: 'Rp ',
                        ),
                        onChanged: (_) => setModalState(() {}),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _quickCashChip('Uang Pas', () {
                            setModalState(() {
                              cashCtrl.text = totalRounded.toString();
                            });
                          }),
                          _quickCashChip('+50rb', () {
                            setModalState(() {
                              cashCtrl.text =
                                  (cashVal.ceil() + 50000).toString();
                            });
                          }),
                          _quickCashChip('+100rb', () {
                            setModalState(() {
                              cashCtrl.text =
                                  (cashVal.ceil() + 100000).toString();
                            });
                          }),
                          _quickCashChip('500rb', () {
                            setModalState(() => cashCtrl.text = '500000');
                          }),
                          _quickCashChip('1 Juta', () {
                            setModalState(() => cashCtrl.text = '1000000');
                          }),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isCashShort
                              ? LyColors.statusRedBg
                              : LyColors.statusGreenBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              isCashShort ? 'Uang Kurang' : 'Kembalian',
                              style: TextStyle(
                                color: isCashShort
                                    ? LyColors.statusRed
                                    : LyColors.statusGreen,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              LyFormat.rupiah(isCashShort
                                  ? (pos.grandTotal - cashVal)
                                  : change),
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: isCashShort
                                    ? LyColors.statusRed
                                    : LyColors.statusGreen,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed:
                                processing ? null : () => Navigator.pop(ctx),
                            child: const Text('Batal'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed:
                                (processing || isCashShort || isSplitInvalid)
                                    ? null
                                    : () async {
                                        setModalState(() => processing = true);
                                        try {
                                          final tx = await pos.checkout(
                                            paymentMethod: isSplit
                                                ? 'Split ($splitMethod1 + $splitMethod2)'
                                                : method,
                                            cashReceived: isSplit
                                                ? splitSum
                                                : (method == 'Tunai'
                                                    ? cashVal
                                                    : pos.grandTotal),
                                            paymentSplits: isSplit
                                                ? [
                                                    PaymentSplit(
                                                      method: splitMethod1,
                                                      amount: splitVal1,
                                                    ),
                                                    PaymentSplit(
                                                      method: splitMethod2,
                                                      amount: splitVal2,
                                                    ),
                                                  ]
                                                : null,
                                          );
                                          voucherCtrl.clear();
                                          if (ctx.mounted) Navigator.pop(ctx);
                                          if (widget.isBottomSheet &&
                                              context.mounted) {
                                            Navigator.pop(context);
                                          }
                                          if (context.mounted) {
                                            showBoutiqueReceiptDialog(
                                                context, tx, pos.settings);
                                          }
                                        } catch (e) {
                                          setModalState(
                                              () => processing = false);
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              SnackBar(content: Text('$e')),
                                            );
                                          }
                                        }
                                      },
                            child: Text(
                              processing
                                  ? 'Memproses...'
                                  : 'Konfirmasi & Struk',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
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

  Widget _quickCashChip(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: LyColors.pureWhite,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: LyColors.oakBorder),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: LyColors.espresso,
          ),
        ),
      ),
    );
  }

  Widget _sumRow(String label, double val, {bool accent = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: accent ? LyColors.statusGreen : LyColors.espressoMuted,
                fontWeight: accent ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            LyFormat.rupiah(val),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: accent ? LyColors.statusGreen : LyColors.espresso,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();

    return Container(
      width: widget.isBottomSheet ? double.infinity : widget.panelWidth,
      decoration: BoxDecoration(
        color: LyColors.pureWhite,
        border: widget.isBottomSheet
            ? null
            : const Border(left: BorderSide(color: LyColors.oakBorder)),
      ),
      child: Column(
        children: [
          if (widget.isBottomSheet)
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 2),
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: LyColors.oakBorder,
                borderRadius: BorderRadius.circular(4),
              ),
            ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Keranjang Kasir',
                        style: GoogleFonts.cormorantGaramond(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '#${pos.nextInvoicePreview}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: LyColors.champagneBrass,
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: pos.cart.isEmpty
                      ? null
                      : () {
                          pos.holdCurrentCart(
                            'Fitting Room #${pos.heldOrders.length + 1}',
                          );
                          voucherCtrl.clear();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Transaksi ditahan (Hold).')),
                          );
                        },
                  child: const Text('Tahan', style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  onPressed: pos.cart.isEmpty
                      ? null
                      : () {
                          pos.clearCart();
                          voucherCtrl.clear();
                        },
                  child: const Text(
                    'Reset',
                    style: TextStyle(fontSize: 12, color: LyColors.statusRed),
                  ),
                ),
              ],
            ),
          ),

          // Member VIP Selector + Voucher Input
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                DropdownButtonFormField<String?>(
                  key: ValueKey('member-${pos.selectedMember?.id ?? 'none'}'),
                  initialValue: pos.selectedMember?.id,
                  isExpanded: true,
                  isDense: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(
                      Icons.workspace_premium_outlined,
                      size: 18,
                      color: LyColors.champagneBrass,
                    ),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        'Pelanggan Umum (Walk-In)',
                        style: TextStyle(fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    ...pos.members.map(
                      (m) => DropdownMenuItem<String?>(
                        value: m.id,
                        child: Text(
                          '${m.name} (${m.tier} -${m.discountPercent.toInt()}%)',
                          style: const TextStyle(fontSize: 12.5),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (id) {
                    if (id == null) {
                      pos.selectMember(null);
                    } else {
                      final found =
                          pos.members.where((m) => m.id == id).firstOrNull;
                      pos.selectMember(found);
                    }
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: voucherCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: InputDecoration(
                          hintText: 'KODE VOUCHER (LYCO10)',
                          isDense: true,
                          suffixIcon: pos.appliedVoucher != null
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded,
                                      size: 17),
                                  onPressed: () {
                                    voucherCtrl.clear();
                                    pos.removeVoucher();
                                  },
                                )
                              : null,
                        ),
                        onSubmitted: (val) => _applyVoucher(pos, val),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(66, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: () => _applyVoucher(pos, voucherCtrl.text),
                      child: const Text('Pakai'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: pos.vouchers
                        .where((v) => v.isActive)
                        .take(4)
                        .map((v) {
                      final active = pos.appliedVoucher?.code == v.code;
                      return InkWell(
                        onTap: () {
                          if (active) {
                            voucherCtrl.clear();
                            pos.removeVoucher();
                          } else {
                            _applyVoucher(pos, v.code);
                          }
                        },
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: active
                                ? LyColors.espresso
                                : LyColors.alabaster,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: active
                                  ? LyColors.champagneBrass
                                  : LyColors.oakBorder,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                v.code,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: active
                                      ? LyColors.brassGlow
                                      : LyColors.espresso,
                                ),
                              ),
                              if (active) ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.close_rounded,
                                  size: 12,
                                  color: LyColors.brassGlow,
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 10),
          const Divider(height: 1, color: LyColors.oakBorder),

          // Cart Items List
          Expanded(
            child: pos.cart.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: LyColors.warmCanvas,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: LyColors.oakBorder),
                            ),
                            child: const Icon(
                              Icons.shopping_bag_outlined,
                              color: LyColors.champagneBrass,
                              size: 28,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Keranjang Masih Kosong',
                            style: GoogleFonts.cormorantGaramond(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Ketuk kartu produk di katalog untuk memilih Warna & Ukuran pelanggan.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: LyColors.espressoMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(14),
                    itemCount: pos.cart.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final item = pos.cart[idx];
                      return Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: LyColors.alabaster,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: LyColors.oakBorder),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                width: 46,
                                height: 56,
                                color: LyColors.lightOak,
                                child: _itemThumb(item.product),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.product.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  Text(
                                    '${item.variant.colorName} • ${item.variant.sizeLabel}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: LyColors.espressoMuted,
                                    ),
                                  ),
                                  if (item.note != null)
                                    Text(
                                      'Catatan: ${item.note}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: LyColors.champagneBrass,
                                      ),
                                    ),
                                  const SizedBox(height: 4),
                                  if (item.product.hasDiscount)
                                    Wrap(
                                      spacing: 6,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          LyFormat.rupiah(
                                              item.originalLineTotal),
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            color: LyColors.espressoMuted,
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                        ),
                                        Text(
                                          LyFormat.rupiah(item.lineTotal),
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 12.5,
                                            color: LyColors.statusRed,
                                          ),
                                        ),
                                      ],
                                    )
                                  else
                                    Text(
                                      LyFormat.rupiah(item.lineTotal),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () => pos.updateCartQty(idx, -1),
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: LyColors.pureWhite,
                                      borderRadius: BorderRadius.circular(8),
                                      border:
                                          Border.all(color: LyColors.oakBorder),
                                    ),
                                    child: const Icon(Icons.remove, size: 15),
                                  ),
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  child: Text(
                                    '${item.qty}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800),
                                  ),
                                ),
                                InkWell(
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: () {
                                    final err = pos.updateCartQty(idx, 1);
                                    if (err != null && context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(content: Text(err)),
                                      );
                                    }
                                  },
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: LyColors.espresso,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.add,
                                      size: 15,
                                      color: LyColors.alabaster,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),

          // Summary & Checkout Button
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: LyColors.alabaster,
              border: Border(top: BorderSide(color: LyColors.oakBorder)),
            ),
            child: Column(
              children: [
                _sumRow(
                  pos.cartProductDiscount > 0
                      ? 'Subtotal Awal (${pos.cartItemCount} pcs)'
                      : 'Subtotal (${pos.cartItemCount} pcs)',
                  pos.cartProductDiscount > 0
                      ? pos.cartGrossSubtotal
                      : pos.cartSubtotal,
                ),
                if (pos.cartProductDiscount > 0)
                  _sumRow(
                    'Diskon Produk / Hangtag',
                    -pos.cartProductDiscount,
                    accent: true,
                  ),
                if (pos.memberDiscountAmount > 0)
                  _sumRow(
                    'Diskon Member (${pos.selectedMember!.discountPercent.toInt()}%)',
                    -pos.memberDiscountAmount,
                    accent: true,
                  ),
                if (pos.voucherDiscountAmount > 0)
                  _sumRow(
                    'Voucher (${pos.appliedVoucher!.code})',
                    -pos.voucherDiscountAmount,
                    accent: true,
                  ),
                _sumRow(
                    'PPN (${pos.settings.taxRate.toInt()}%)', pos.taxAmount),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Flexible(
                      child: Text(
                        'Total Tagihan',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13.5),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text(
                          LyFormat.rupiah(pos.grandTotal),
                          style: GoogleFonts.cormorantGaramond(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: pos.cart.isEmpty
                        ? null
                        : () => _openCheckoutDialog(context, pos),
                    icon: const Icon(Icons.payments_outlined),
                    label: const Text('Proses Pembayaran'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _itemThumb(Product p) {
    if (p.localImageBytes != null) {
      return Image.memory(p.localImageBytes!, fit: BoxFit.cover);
    }
    if (p.imageUrl != null && p.imageUrl!.isNotEmpty) {
      return Image.network(
        p.imageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.checkroom_rounded, size: 18),
      );
    }
    return const Icon(Icons.checkroom_rounded, size: 18);
  }
}
