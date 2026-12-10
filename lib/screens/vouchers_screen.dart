import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';

class VouchersScreen extends StatelessWidget {
  const VouchersScreen({super.key});

  void _openVoucherFormDialog(
    BuildContext context,
    PosProvider pos, {
    Voucher? existing,
  }) {
    final isEdit = existing != null;
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final valCtrl = TextEditingController(
      text: existing != null
          ? existing.discountValue.toStringAsFixed(0)
          : '10',
    );
    final minCtrl = TextEditingController(
      text: existing != null
          ? existing.minPurchase.toStringAsFixed(0)
          : '300000',
    );
    String type = existing?.discountType ?? 'percent';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: LyColors.alabaster,
          title: Text(
            isEdit ? 'Edit Promo & Kode Voucher' : 'Buat Voucher Promo Baru',
          ),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: codeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration:
                        const InputDecoration(labelText: 'Kode Diskon / Voucher'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: titleCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Nama Kampanye'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    key: ValueKey('vch-type-$type'),
                    initialValue: type,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Jenis Potongan'),
                    items: const [
                      DropdownMenuItem(
                          value: 'percent', child: Text('Persentase (%)')),
                      DropdownMenuItem(
                          value: 'fixed', child: Text('Nominal Tetap (Rp)')),
                    ],
                    onChanged: (v) =>
                        setModalState(() => type = v ?? 'percent'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: valCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: type == 'percent'
                          ? 'Nilai Potongan (%)'
                          : 'Harga Potongan (Rp)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: minCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Minimal Belanja (Rp)'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Batal')),
            ElevatedButton(
              onPressed: () async {
                final err = isEdit
                    ? await pos.updateVoucher(
                        id: existing.id,
                        code: codeCtrl.text.trim(),
                        title: titleCtrl.text.trim(),
                        discountType: type,
                        discountValue: double.tryParse(valCtrl.text) ?? 0,
                        minPurchase: double.tryParse(minCtrl.text) ?? 0,
                      )
                    : await pos.addVoucher(
                        code: codeCtrl.text.trim(),
                        title: titleCtrl.text.trim(),
                        discountType: type,
                        discountValue: double.tryParse(valCtrl.text) ?? 0,
                        minPurchase: double.tryParse(minCtrl.text) ?? 0,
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
                    SnackBar(
                      content: Text(
                        isEdit
                            ? 'Voucher "${codeCtrl.text.trim().toUpperCase()}" berhasil diperbarui.'
                            : 'Voucher "${codeCtrl.text.trim().toUpperCase()}" berhasil dibuat.',
                      ),
                    ),
                  );
                }
              },
              child: Text(isEdit ? 'Simpan Perubahan' : 'Simpan Voucher'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteVoucher(BuildContext context, PosProvider pos, Voucher v) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LyColors.alabaster,
        title: const Text('Hapus Voucher Promo?'),
        content: Text('Hapus kode diskon "${v.code}" (${v.title})?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: LyColors.statusRed),
            onPressed: () async {
              final err = await pos.deleteVoucher(v.id);
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(err ?? 'Voucher "${v.code}" dihapus.'),
                  ),
                );
              }
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final isMobile = MediaQuery.of(context).size.width < 600;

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
                  'Promo, Voucher & Loyalty',
                  style: GoogleFonts.cormorantGaramond(
                    fontSize: isMobile ? 25 : 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text(
                  'Kode promo aktif otomatis tersedia di panel Keranjang Kasir.',
                  style:
                      TextStyle(fontSize: 12.5, color: LyColors.espressoMuted),
                ),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () => _openVoucherFormDialog(context, pos),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Buat Voucher'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth >= 900 ? 3 : (c.maxWidth >= 560 ? 2 : 1);
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                mainAxisExtent: 186,
              ),
              itemCount: pos.vouchers.length,
              itemBuilder: (_, idx) {
                final v = pos.vouchers[idx];
                final desc = v.discountType == 'percent'
                    ? 'Diskon ${v.discountValue.toInt()}%'
                    : 'Potongan ${LyFormat.rupiah(v.discountValue)}';
                return Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: v.isActive
                        ? LyColors.pureWhite
                        : LyColors.warmCanvas.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: v.isActive
                          ? LyColors.champagneBrass.withValues(alpha: 0.7)
                          : LyColors.oakBorder,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: v.isActive
                                  ? LyColors.espresso
                                  : LyColors.espressoMuted,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              v.code,
                              style: const TextStyle(
                                color: LyColors.brassGlow,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                          Switch(
                            value: v.isActive,
                            onChanged: (_) => pos.toggleVoucher(v.id),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        v.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$desc • Min. ${LyFormat.rupiah(v.minPurchase)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: LyColors.espressoMuted,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton.icon(
                            onPressed: () => _openVoucherFormDialog(
                                context, pos,
                                existing: v),
                            icon: const Icon(Icons.edit_outlined, size: 15),
                            label: const Text('Edit',
                                style: TextStyle(fontSize: 12)),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                _confirmDeleteVoucher(context, pos, v),
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 15, color: LyColors.statusRed),
                            label: const Text(
                              'Hapus',
                              style: TextStyle(
                                fontSize: 12,
                                color: LyColors.statusRed,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }
}
