import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/cart_panel.dart';
import '../widgets/date_period_filter_bar.dart';

/// Mode pencarian pada menu Riwayat Transaksi & Retur
enum TransactionSearchMode {
  all('Semua', 'Cari No. INV, nama barang, atau nominal transaksi...'),
  invoice('No. INV', 'Cari nomor invoice (mis. INV-261214 atau 001)...'),
  itemName('Nama Barang', 'Cari nama produk, warna, ukuran, atau SKU...'),
  amount('Nominal', 'Cari nominal (mis. 650000, 650.000, atau 500000-1000000)...');

  final String label;
  final String hintText;
  const TransactionSearchMode(this.label, this.hintText);

  static String _digitsOnly(String input) =>
      input.replaceAll(RegExp(r'[^0-9]'), '');

  static bool _matchesAmount(TransactionRecord tx, String rawQuery) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return true;

    final totalInt = tx.totalAmount.round();
    final subInt = tx.subtotal.round();

    // Dukungan rentang nominal, mis. "500000-1000000" atau "500.000 - 1.000.000"
    if (q.contains('-')) {
      final parts = q.split('-');
      if (parts.length == 2) {
        final minVal = int.tryParse(_digitsOnly(parts[0]));
        final maxVal = int.tryParse(_digitsOnly(parts[1]));
        if (minVal != null && maxVal != null && maxVal >= minVal) {
          return totalInt >= minVal && totalInt <= maxVal;
        }
      }
    }

    // Dukungan operator perbandingan (> / >= / < / <=)
    if (q.startsWith('>=') || q.startsWith('<=')) {
      final val = int.tryParse(_digitsOnly(q));
      if (val != null) {
        return q.startsWith('>=') ? totalInt >= val : totalInt <= val;
      }
    } else if (q.startsWith('>') || q.startsWith('<')) {
      final val = int.tryParse(_digitsOnly(q));
      if (val != null) {
        return q.startsWith('>') ? totalInt > val : totalInt < val;
      }
    }

    final digits = _digitsOnly(q);
    if (digits.isEmpty) return false;
    final totalStr = totalInt.toString();
    final subStr = subInt.toString();
    if (totalStr.contains(digits) || subStr.contains(digits)) return true;
    // Cocokkan juga terhadap nominal item satuan atau split payment
    if (tx.items.any((i) => i.lineTotal.round().toString().contains(digits))) {
      return true;
    }
    if (tx.paymentSplits.any((s) => s.amount.round().toString().contains(digits))) {
      return true;
    }
    return false;
  }

  static bool _matchesInvoice(TransactionRecord tx, String rawQuery) {
    final clean = rawQuery.trim().toLowerCase().replaceFirst('#', '');
    if (clean.isEmpty) return true;
    return tx.invoiceNo.toLowerCase().contains(clean);
  }

  static bool _matchesItemName(TransactionRecord tx, String rawQuery) {
    final clean = rawQuery.trim().toLowerCase();
    if (clean.isEmpty) return true;
    return tx.items.any((i) {
      final combined =
          '${i.productName} ${i.sku} ${i.colorName} ${i.sizeLabel}'.toLowerCase();
      return combined.contains(clean);
    });
  }

  bool matches(TransactionRecord tx, String rawQuery) {
    final q = rawQuery.trim();
    if (q.isEmpty) return true;
    return switch (this) {
      TransactionSearchMode.invoice => _matchesInvoice(tx, q),
      TransactionSearchMode.itemName => _matchesItemName(tx, q),
      TransactionSearchMode.amount => _matchesAmount(tx, q),
      TransactionSearchMode.all => _matchesInvoice(tx, q) ||
          _matchesItemName(tx, q) ||
          _matchesAmount(tx, q) ||
          tx.memberName.toLowerCase().contains(q.toLowerCase()) ||
          tx.cashierName.toLowerCase().contains(q.toLowerCase()),
    };
  }
}

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String statusFilter = 'Semua';
  DatePeriodSelection periodSelection = const DatePeriodSelection();
  TransactionSearchMode searchMode = TransactionSearchMode.all;
  String searchQuery = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _confirmSupervisorAction(
    BuildContext context,
    PosProvider pos,
    TransactionRecord tx,
    String actionType,
  ) {
    final pinCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LyColors.alabaster,
        title: Text('Otorisasi Supervisor ($actionType)'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Stok untuk #${tx.invoiceNo} (Kasir: ${tx.cashierName}) akan otomatis dikembalikan ke ${tx.floor}.',
                style: const TextStyle(
                    fontSize: 12.5, color: LyColors.espressoMuted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'PIN Supervisor / Admin / Manager',
                  hintText: 'Masukkan PIN user otorisasi retur',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Alasan Retur / Void (Audit)',
                  hintText: 'Misal: Salah ukuran / tukar warna / batal beli',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () async {
              final pinVal = pinCtrl.text.trim();
              final supervisor = pos.resolveSupervisorNameForPin(pinVal);
              final ok = await pos.returnOrVoidTransaction(
                tx.id,
                actionType,
                pinVal,
                reason: reasonCtrl.text.trim(),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(ok
                        ? '#${tx.invoiceNo} berhasil di-$actionType oleh ${supervisor ?? 'Supervisor'} (Kasir: ${tx.cashierName}).'
                        : 'PIN Supervisor / Manager tidak valid!'),
                  ),
                );
              }
            },
            child: Text('Konfirmasi $actionType'),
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

    final filtered = pos.transactions.where((tx) {
      if (!periodSelection.matches(tx.createdAt)) return false;
      if (statusFilter != 'Semua' && tx.status != statusFilter) return false;
      if (!searchMode.matches(tx, searchQuery)) return false;
      return true;
    }).toList();
    final periodRevenue = filtered
        .where((tx) => tx.status == 'Selesai')
        .fold<double>(0, (s, tx) => s + tx.totalAmount);
    final hasActiveSearchOrFilter = searchQuery.trim().isNotEmpty ||
        statusFilter != 'Semua' ||
        periodSelection.preset != DatePeriodPreset.all;

    return ListView(
      padding: EdgeInsets.all(isMobile ? 14 : 20),
      children: [
        Text(
          'Riwayat Transaksi & Retur',
          style: GoogleFonts.cormorantGaramond(
            fontSize: isMobile ? 25 : 28,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          '${periodSelection.label()} • ${filtered.length} transaksi • Omzet selesai: ${LyFormat.rupiah(periodRevenue)}',
          style: const TextStyle(fontSize: 12.5, color: LyColors.espressoMuted),
        ),
        const SizedBox(height: 12),

        // Search card: No. INV, Nama Barang, & Nominal Transaksi
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _searchCtrl,
                  keyboardType: searchMode == TransactionSearchMode.amount
                      ? TextInputType.text
                      : TextInputType.text,
                  onChanged: (val) => setState(() => searchQuery = val),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    hintText: searchMode.hintText,
                    isDense: true,
                    suffixIcon: searchQuery.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Hapus pencarian',
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => searchQuery = '');
                            },
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      const Text(
                        'Cari Berdasarkan: ',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: LyColors.espressoMuted,
                        ),
                      ),
                      const SizedBox(width: 4),
                      ...TransactionSearchMode.values.map((m) {
                        final selected = searchMode == m;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(
                              m.label,
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: selected,
                            onSelected: (_) => setState(() => searchMode = m),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Date period filter bar
        DatePeriodFilterBar(
          selection: periodSelection,
          compact: true,
          onChanged: (next) => setState(() => periodSelection = next),
        ),
        const SizedBox(height: 10),

        // Status filter chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: ['Semua', 'Selesai', 'Retur', 'Void'].map((s) {
              final active = statusFilter == s;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(s),
                  selected: active,
                  onSelected: (_) => setState(() => statusFilter = s),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 14),

        if (filtered.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                children: [
                  const Icon(Icons.receipt_long_rounded,
                      size: 36, color: LyColors.champagneBrass),
                  const SizedBox(height: 8),
                  Text(
                    searchQuery.trim().isNotEmpty
                        ? 'Tidak ada transaksi cocok dengan "${searchQuery.trim()}" (mode: ${searchMode.label}).'
                        : 'Belum ada transaksi dengan status "$statusFilter".',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: LyColors.espressoMuted),
                  ),
                  if (hasActiveSearchOrFilter) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() {
                          searchQuery = '';
                          searchMode = TransactionSearchMode.all;
                          statusFilter = 'Semua';
                          periodSelection = const DatePeriodSelection();
                        });
                      },
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Reset Pencarian & Filter'),
                    ),
                  ],
                ],
              ),
            ),
          )
        else
          ...filtered.map((tx) {
            final isDone = tx.status == 'Selesai';
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: EdgeInsets.all(isMobile ? 14 : 16),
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
                              Text(
                                '#${tx.invoiceNo} • ${tx.memberName}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${df.format(tx.createdAt)} • ${tx.floor} • ${tx.paymentMethod} • Kasir: ${tx.cashierName}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: LyColors.espressoMuted,
                                ),
                              ),
                              if (tx.isSplitPayment) ...[
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: tx.paymentSplits
                                      .map(
                                        (s) => Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: LyColors.warmCanvas,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                                color: LyColors.oakBorder),
                                          ),
                                          child: Text(
                                            '${s.method}: ${LyFormat.rupiah(s.amount)}',
                                            style: const TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              color: LyColors.espresso,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isDone
                                ? LyColors.statusGreenBg
                                : LyColors.statusRedBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            tx.status,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDone
                                  ? LyColors.statusGreen
                                  : LyColors.statusRed,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 18, color: LyColors.oakBorder),
                    ...tx.items.map(
                      (i) => Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                '${i.qty}x ${i.productName} (${i.colorName} • ${i.sizeLabel})',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              LyFormat.rupiah(i.lineTotal),
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!isDone) ...[
                      const SizedBox(height: 8),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: LyColors.statusRedBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: LyColors.statusRed.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'AUDIT PERTANGGUNGJAWABAN ${tx.status.toUpperCase()}',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: LyColors.statusRed,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Kasir: ${tx.cashierName}  •  Supervisor Otorisasi: ${tx.returnSupervisorName ?? pos.activeSupervisor}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: LyColors.espresso,
                              ),
                            ),
                            if (tx.returnedAt != null ||
                                (tx.returnReason != null &&
                                    tx.returnReason!.isNotEmpty))
                              Text(
                                [
                                  if (tx.returnedAt != null)
                                    'Waktu: ${df.format(tx.returnedAt!)}',
                                  if (tx.returnReason != null &&
                                      tx.returnReason!.isNotEmpty)
                                    'Alasan: ${tx.returnReason}',
                                ].join(' • '),
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: LyColors.espressoMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        Text(
                          'Total: ${LyFormat.rupiah(tx.totalAmount)}',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(44, 38),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 12),
                              ),
                              onPressed: () => showBoutiqueReceiptDialog(
                                  context, tx, pos.settings),
                              icon: const Icon(Icons.receipt_outlined, size: 16),
                              label: const Text('Struk'),
                            ),
                            if (isDone) ...[
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(44, 38),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                ),
                                onPressed: () => _confirmSupervisorAction(
                                    context, pos, tx, 'Retur'),
                                child: const Text('Retur'),
                              ),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(44, 38),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12),
                                ),
                                onPressed: () => _confirmSupervisorAction(
                                    context, pos, tx, 'Void'),
                                child: const Text(
                                  'Void',
                                  style: TextStyle(color: LyColors.statusRed),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
