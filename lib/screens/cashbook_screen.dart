import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/daily_closing_widgets.dart';

class CashbookScreen extends StatelessWidget {
  const CashbookScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final df = DateFormat('dd MMM yyyy • HH:mm');
    final isMobile = MediaQuery.of(context).size.width < 600;
    final totalExp = pos.expenses.fold<double>(0, (s, e) => s + e.amount);
    final kasTunaiExp = pos.expenses
        .where((e) => e.isCashDrawer)
        .fold<double>(0, (s, e) => s + e.amount);
    final bankExp = pos.expenses
        .where((e) => !e.isCashDrawer)
        .fold<double>(0, (s, e) => s + e.amount);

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
                  'Buku Kas & Pengeluaran (Petty Cash)',
                  style: GoogleFonts.cormorantGaramond(
                    fontSize: isMobile ? 25 : 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Total Tercatat: ${LyFormat.rupiah(totalExp)} (otomatis terhubung ke Laporan Kasir Harian & Laba Rugi)',
                  style: const TextStyle(
                      fontSize: 12.5, color: LyColors.espressoMuted),
                ),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () => showPettyCashDialog(context, pos),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Catat Pengeluaran'),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Mini Summary Cards (Kas Tunai Laci vs Rekening BCA)
        Row(
          children: [
            Expanded(
              child: _sourceSummaryCard(
                'Kas Tunai / Laci Kasir',
                kasTunaiExp,
                Icons.point_of_sale_rounded,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _sourceSummaryCard(
                'Rekening BCA',
                bankExp,
                Icons.account_balance_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        Card(
          child: pos.expenses.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Belum ada pengeluaran yang dicatat.',
                    style: TextStyle(color: LyColors.espressoMuted),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: pos.expenses.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, idx) {
                    final e = pos.expenses[idx];
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      leading: const CircleAvatar(
                        backgroundColor: LyColors.dustyRoseSoft,
                        child: Icon(
                          Icons.payments_outlined,
                          color: LyColors.statusRed,
                          size: 19,
                        ),
                      ),
                      title: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (e.receiptNo.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: LyColors.warmCanvas,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: LyColors.oakBorder),
                              ),
                              child: Text(
                                e.receiptNo,
                                style: const TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: LyColors.espresso,
                                ),
                              ),
                            ),
                          Text(
                            e.title,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                        ],
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          '${e.category} • ${e.source} • ${df.format(e.createdAt)}${e.note.isNotEmpty ? ' • ${e.note}' : ''}',
                          style: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                      trailing: Text(
                        '-${LyFormat.rupiah(e.amount)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: LyColors.statusRed,
                          fontSize: 13,
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _sourceSummaryCard(String label, double amount, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: LyColors.pureWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: LyColors.oakBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: LyColors.champagneBrass),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: LyColors.espressoMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              LyFormat.rupiah(amount),
              style: GoogleFonts.cormorantGaramond(
                fontSize: 21,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
