import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/cart_panel.dart';
import '../widgets/date_period_filter_bar.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String statusFilter = 'Semua';
  DatePeriodSelection periodSelection = const DatePeriodSelection();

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
      if (statusFilter == 'Semua') return true;
      return tx.status == statusFilter;
    }).toList();
    final periodRevenue = filtered
        .where((tx) => tx.status == 'Selesai')
        .fold<double>(0, (s, tx) => s + tx.totalAmount);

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
                    'Belum ada transaksi dengan status "$statusFilter".',
                    style: const TextStyle(color: LyColors.espressoMuted),
                  ),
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
