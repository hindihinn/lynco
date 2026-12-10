import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';

class MembersScreen extends StatelessWidget {
  const MembersScreen({super.key});

  static const List<String> _tiers = ['Classic', 'Gold VIP', 'Platinum VIP'];

  void _openMemberFormDialog(
    BuildContext context,
    PosProvider pos, {
    Member? existing,
  }) {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final emailCtrl = TextEditingController(text: existing?.email ?? '');
    final prefCtrl = TextEditingController(text: existing?.preferences ?? '');
    String tier = existing?.tier ?? 'Classic';
    if (!_tiers.contains(tier)) tier = 'Classic';
    final discCtrl = TextEditingController(
      text: (existing?.discountPercent ??
              PosProvider.defaultDiscountForTier(tier))
          .toStringAsFixed(0),
    );

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: LyColors.alabaster,
          title: Text(
              isEdit ? 'Edit Member & Ubah Status Tier' : 'Daftar Member VIP Baru'),
          content: SizedBox(
            width: 430,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Nama Lengkap'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration:
                        const InputDecoration(labelText: 'Nomor WhatsApp'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration:
                        const InputDecoration(labelText: 'Email (Opsional)'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('mem-tier-$tier'),
                          initialValue: tier,
                          isExpanded: true,
                          decoration: const InputDecoration(
                              labelText: 'Status Tier Member'),
                          items: _tiers
                              .map((t) =>
                                  DropdownMenuItem(value: t, child: Text(t)))
                              .toList(),
                          onChanged: (v) {
                            final nextTier = v ?? 'Classic';
                            setModalState(() {
                              tier = nextTier;
                              discCtrl.text =
                                  PosProvider.defaultDiscountForTier(nextTier)
                                      .toStringAsFixed(0);
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: TextField(
                          controller: discCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Diskon (%)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: prefCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Preferensi Ukuran / Gaya',
                      hintText: 'Contoh: Dress S, warna Dusty Rose & Cream',
                    ),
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
                if (nameCtrl.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Nama lengkap wajib diisi.')),
                  );
                  return;
                }
                final discVal = double.tryParse(discCtrl.text.trim()) ??
                    PosProvider.defaultDiscountForTier(tier);
                final err = isEdit
                    ? await pos.updateMember(
                        id: existing.id,
                        name: nameCtrl.text.trim(),
                        phone: phoneCtrl.text.trim(),
                        email: emailCtrl.text.trim(),
                        tier: tier,
                        discountPercent: discVal.clamp(0, 100).toDouble(),
                        preferences: prefCtrl.text.trim(),
                      )
                    : await pos.addMember(
                        name: nameCtrl.text.trim(),
                        phone: phoneCtrl.text.trim(),
                        email: emailCtrl.text.trim(),
                        tier: tier,
                        preferences: prefCtrl.text.trim(),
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
                      content: Text(isEdit
                          ? 'Member "${nameCtrl.text.trim()}" diperbarui ($tier -${discVal.toInt()}%).'
                          : 'Member "${nameCtrl.text.trim()}" ($tier) berhasil ditambahkan.'),
                    ),
                  );
                }
              },
              child: Text(isEdit ? 'Simpan Perubahan' : 'Simpan Member'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteMember(BuildContext context, PosProvider pos, Member m) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LyColors.alabaster,
        title: const Text('Hapus Member VIP?'),
        content: Text(
          'Yakin menghapus "${m.name}" (${m.tier}) dari daftar member Ly & Co.?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: LyColors.statusRed),
            onPressed: () async {
              final err = await pos.deleteMember(m.id);
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(err ?? 'Member "${m.name}" berhasil dihapus.'),
                  ),
                );
              }
            },
            child: const Text('Hapus Member'),
          ),
        ],
      ),
    );
  }

  Future<void> _stepMemberTier(
    BuildContext context,
    PosProvider pos,
    Member m,
    int delta,
  ) async {
    final idx = _tiers.indexOf(m.tier);
    final cur = idx < 0 ? 0 : idx;
    final nextIdx = (cur + delta).clamp(0, _tiers.length - 1);
    if (nextIdx == cur) return;
    final nextTier = _tiers[nextIdx];
    final err = await pos.updateMember(
      id: m.id,
      name: m.name,
      phone: m.phone,
      email: m.email,
      tier: nextTier,
      discountPercent: PosProvider.defaultDiscountForTier(nextTier),
      preferences: m.preferences,
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err ??
                'Status ${m.name} ${delta > 0 ? 'ditingkatkan' : 'diturunkan'} ke $nextTier (-${PosProvider.defaultDiscountForTier(nextTier).toInt()}%).',
          ),
        ),
      );
    }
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
                  'Member VIP & Clienteling',
                  style: GoogleFonts.cormorantGaramond(
                    fontSize: isMobile ? 25 : 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text(
                  'Classic (5%) • Gold VIP (10%) • Platinum VIP (15%)',
                  style:
                      TextStyle(fontSize: 12.5, color: LyColors.espressoMuted),
                ),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () => _openMemberFormDialog(context, pos),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Tambah Member'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        ...pos.members.map((m) {
          final isPlatinum = m.tier == 'Platinum VIP';
          final isGold = m.tier == 'Gold VIP';
          final isSelectedInCart = pos.selectedMember?.id == m.id;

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
                      Container(
                        width: 46,
                        height: 46,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isPlatinum
                              ? LyColors.espressoDark
                              : (isGold
                                  ? LyColors.champagneBrass
                                  : LyColors.lightOak),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: LyColors.champagneBrass,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          LyFormat.initials(m.name),
                          style: TextStyle(
                            color: isPlatinum
                                ? LyColors.brassGlow
                                : LyColors.espressoDark,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  m.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: isPlatinum
                                        ? LyColors.espresso
                                        : LyColors.warmCanvas,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                        color: LyColors.champagneBrass),
                                  ),
                                  child: Text(
                                    '${m.tier} (-${m.discountPercent.toInt()}%)',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: isPlatinum
                                          ? LyColors.brassGlow
                                          : LyColors.espresso,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${m.phone} • Poin: ${m.points} • Total: ${LyFormat.rupiah(m.totalSpent)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: LyColors.espressoMuted,
                              ),
                            ),
                            if (m.preferences != null &&
                                m.preferences!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 9, vertical: 5),
                                decoration: BoxDecoration(
                                  color: LyColors.dustyRoseSoft,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Preferensi: ${m.preferences}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: LyColors.espresso,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (_tiers.indexOf(m.tier) < _tiers.length - 1)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(40, 36),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              onPressed: () =>
                                  _stepMemberTier(context, pos, m, 1),
                              icon: const Icon(Icons.arrow_upward_rounded,
                                  size: 14, color: LyColors.statusGreen),
                              label: const Text('Naikkan Tier',
                                  style: TextStyle(fontSize: 11.5)),
                            ),
                          if (_tiers.indexOf(m.tier) > 0)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(40, 36),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              onPressed: () =>
                                  _stepMemberTier(context, pos, m, -1),
                              icon: const Icon(Icons.arrow_downward_rounded,
                                  size: 14, color: LyColors.statusAmber),
                              label: const Text('Turunkan Tier',
                                  style: TextStyle(fontSize: 11.5)),
                            ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(40, 36),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                            ),
                            onPressed: () => _openMemberFormDialog(
                                context, pos,
                                existing: m),
                            icon: const Icon(Icons.edit_outlined, size: 14),
                            label: const Text('Edit',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(40, 36),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                            ),
                            onPressed: () =>
                                _confirmDeleteMember(context, pos, m),
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 14, color: LyColors.statusRed),
                            label: const Text(
                              'Hapus',
                              style: TextStyle(
                                  fontSize: 11.5, color: LyColors.statusRed),
                            ),
                          ),
                        ],
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(44, 38),
                          backgroundColor: isSelectedInCart
                              ? LyColors.statusGreen
                              : LyColors.espresso,
                        ),
                        onPressed: () {
                          pos.selectMember(m);
                          pos.setMenu(AppMenu.pos);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Member ${m.name} (-${m.discountPercent.toInt()}%) aktif di Kasir.',
                              ),
                            ),
                          );
                        },
                        icon: Icon(
                          isSelectedInCart
                              ? Icons.check_circle_rounded
                              : Icons.point_of_sale_rounded,
                          size: 16,
                        ),
                        label: Text(
                          isSelectedInCart ? 'Aktif di Kasir' : 'Pakai di Kasir',
                        ),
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
