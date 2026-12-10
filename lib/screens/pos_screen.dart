import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/product_card.dart';
import '../widgets/variant_picker_modal.dart';

class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  late final TextEditingController _searchCtrl;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController(
      text: context.read<PosProvider>().searchQuery,
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _syncSearch(PosProvider pos, String val) {
    _searchCtrl.value = TextEditingValue(
      text: val,
      selection: TextSelection.collapsed(offset: val.length),
    );
    pos.setSearch(val);
  }

  void _openScanDialog(BuildContext context, PosProvider pos) {
    final ctrl = TextEditingController();

    void handleSubmit(BuildContext dialogCtx, String raw) {
      final query = raw.trim();
      Navigator.pop(dialogCtx);
      if (query.isEmpty) return;

      final exactProduct = pos.findExactProductBySku(query);
      if (exactProduct != null) {
        showDialog(
          context: context,
          builder: (_) => VariantPickerModal(product: exactProduct),
        );
      } else {
        _syncSearch(pos, query);
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LyColors.alabaster,
        title: const Text('Scan Barcode / Input SKU'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Masukkan SKU produk (misal LY-DRS-001) untuk langsung membuka pilihan varian.',
                style: TextStyle(fontSize: 12, color: LyColors.espressoMuted),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  hintText: 'Contoh: LY-DRS-001',
                  prefixIcon: Icon(Icons.qr_code_scanner_rounded),
                ),
                onSubmitted: (val) => handleSubmit(ctx, val),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
          ElevatedButton(
            onPressed: () => handleSubmit(ctx, ctrl.text),
            child: const Text('Cari SKU'),
          ),
        ],
      ),
    );
  }

  void _openHeldOrdersDialog(BuildContext context, PosProvider pos) {
    final tf = DateFormat('HH:mm');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LyColors.alabaster,
        title: const Text('Transaksi Ditahan (Fitting Room)'),
        content: SizedBox(
          width: 420,
          child: Consumer<PosProvider>(
            builder: (_, livePos, __) {
              if (livePos.heldOrders.isEmpty) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'Belum ada transaksi yang ditahan.',
                    style: TextStyle(color: LyColors.espressoMuted),
                  ),
                );
              }
              return ListView.separated(
                shrinkWrap: true,
                itemCount: livePos.heldOrders.length,
                separatorBuilder: (_, __) => const Divider(height: 12),
                itemBuilder: (_, idx) {
                  final h = livePos.heldOrders[idx];
                  final totalPcs = h.items.fold<int>(0, (s, i) => s + i.qty);
                  final estTotal =
                      h.items.fold<double>(0, (s, i) => s + i.lineTotal);
                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: LyColors.pureWhite,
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
                                h.label,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            Text(
                              tf.format(h.heldAt),
                              style: const TextStyle(
                                fontSize: 11,
                                color: LyColors.espressoMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$totalPcs pcs • Est. ${LyFormat.rupiah(estTotal)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: LyColors.espressoMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => livePos.deleteHeldOrder(h.id),
                              child: const Text(
                                'Hapus',
                                style: TextStyle(color: LyColors.statusRed),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(44, 36),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                              ),
                              onPressed: () {
                                livePos.resumeHeldOrder(h.id);
                                Navigator.pop(ctx);
                              },
                              child: const Text('Lanjutkan'),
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
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final items = pos.filteredProducts;
    final size = MediaQuery.of(context).size;
    final isLandscape = size.width > size.height;
    final isShortLandscape = isLandscape && size.height < 520;
    final isWideTablet = size.width >= 960 && size.height >= 500;

    return Column(
      children: [
        // Top Toolbar: Floor Switcher + Search + Scan + Hold
        Container(
          padding: EdgeInsets.fromLTRB(
            isShortLandscape ? 10 : 14,
            isShortLandscape ? 6 : 10,
            isShortLandscape ? 10 : 14,
            isShortLandscape ? 6 : 10,
          ),
          decoration: const BoxDecoration(
            color: LyColors.alabaster,
            border: Border(bottom: BorderSide(color: LyColors.oakBorder)),
          ),
          child: Column(
            children: [
              LayoutBuilder(
                builder: (ctx, c) {
                  final compact = c.maxWidth < 680;
                  final ultraCompact = c.maxWidth < 430;

                  final floorSwitcher = Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: LyColors.warmCanvas,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: LyColors.oakBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: ['Lantai 1', 'Lantai 2', 'Semua'].map((f) {
                        final active = pos.activeFloor == f;
                        final shortLabel = ultraCompact
                            ? (f == 'Lantai 1'
                                ? 'Lt. 1'
                                : (f == 'Lantai 2' ? 'Lt. 2' : 'Semua'))
                            : f;
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => pos.setFloor(f),
                          child: Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: ultraCompact ? 9 : 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? LyColors.espresso
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              shortLabel,
                              style: TextStyle(
                                fontSize: ultraCompact ? 11.5 : 12,
                                fontWeight: FontWeight.w700,
                                color: active
                                    ? LyColors.brassGlow
                                    : LyColors.espressoMuted,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  );

                  final searchField = TextField(
                    controller: _searchCtrl,
                    onChanged: pos.setSearch,
                    decoration: InputDecoration(
                      hintText: 'Cari baju, tas, sepatu, warna, SKU...',
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: LyColors.espressoMuted,
                      ),
                      suffixIcon: pos.searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () => _syncSearch(pos, ''),
                            )
                          : null,
                      isDense: true,
                    ),
                  );

                  final actionButtons = Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: Size(40, ultraCompact ? 38 : 42),
                          padding: EdgeInsets.symmetric(
                            horizontal: ultraCompact ? 9 : 12,
                          ),
                        ),
                        onPressed: () => _openScanDialog(context, pos),
                        icon: const Icon(Icons.qr_code_scanner_rounded,
                            size: 16),
                        label: Text(
                          'Scan',
                          style: TextStyle(fontSize: ultraCompact ? 11.5 : 13),
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: Size(40, ultraCompact ? 38 : 42),
                          padding: EdgeInsets.symmetric(
                            horizontal: ultraCompact ? 9 : 12,
                          ),
                          backgroundColor: pos.heldOrders.isNotEmpty
                              ? LyColors.dustyRoseSoft
                              : LyColors.pureWhite,
                          side: BorderSide(
                            color: pos.heldOrders.isNotEmpty
                                ? LyColors.dustyRose
                                : LyColors.oakBorder,
                          ),
                        ),
                        onPressed: () => _openHeldOrdersDialog(context, pos),
                        icon: const Icon(Icons.pause_circle_outline_rounded,
                            size: 16),
                        label: Text(
                          'Hold (${pos.heldOrders.length})',
                          style: TextStyle(fontSize: ultraCompact ? 11.5 : 13),
                        ),
                      ),
                    ],
                  );

                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: floorSwitcher,
                              ),
                            ),
                            const SizedBox(width: 8),
                            actionButtons,
                          ],
                        ),
                        const SizedBox(height: 8),
                        searchField,
                      ],
                    );
                  }

                  return Row(
                    children: [
                      floorSwitcher,
                      const SizedBox(width: 10),
                      Expanded(child: searchField),
                      const SizedBox(width: 10),
                      actionButtons,
                    ],
                  );
                },
              ),
              SizedBox(height: isShortLandscape ? 6 : 9),

              // Category Pills
              SizedBox(
                height: isShortLandscape ? 30 : 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    'Semua',
                    'Fashion',
                    'Bags',
                    'Shoes',
                    'New Arrival',
                    'Best Seller',
                  ].map((cat) {
                    final active = pos.selectedCategory == cat;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => pos.setCategory(cat),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: active
                                ? LyColors.espresso
                                : LyColors.pureWhite,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: active
                                  ? LyColors.champagneBrass
                                  : LyColors.oakBorder,
                            ),
                          ),
                          child: Text(
                            cat,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: active
                                  ? LyColors.alabaster
                                  : LyColors.espresso,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),

        // Product Grid (Pixel-responsive across Mobile/Tablet Portrait & Landscape)
        Expanded(
          child: LayoutBuilder(
            builder: (ctx, c) {
              int crossAxisCount = 2;
              double ratio = 0.61;
              if (c.maxWidth >= 920) {
                crossAxisCount = 4;
                ratio = isLandscape ? 0.68 : 0.63;
              } else if (c.maxWidth >= 680) {
                crossAxisCount = isShortLandscape ? 4 : 3;
                ratio = isShortLandscape ? 0.66 : (isLandscape ? 0.66 : 0.63);
              } else if (c.maxWidth >= 560) {
                crossAxisCount = 3;
                ratio = 0.64;
              } else if (c.maxWidth < 330) {
                crossAxisCount = 1;
                ratio = 0.85;
              }

              if (items.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.search_off_rounded,
                          size: 42,
                          color: LyColors.champagneBrass,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Tidak ada produk yang cocok dengan filter.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: LyColors.espressoMuted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton(
                          onPressed: () {
                            pos.setCategory('Semua');
                            _syncSearch(pos, '');
                          },
                          child: const Text('Reset Pencarian & Kategori'),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final spacing = c.maxWidth < 600 ? 10.0 : 14.0;
              return GridView.builder(
                padding: EdgeInsets.fromLTRB(
                  c.maxWidth < 600 ? 12 : 16,
                  isShortLandscape ? 8 : 12,
                  c.maxWidth < 600 ? 12 : 16,
                  isWideTablet ? 24 : (isShortLandscape ? 68 : 96),
                ),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: crossAxisCount,
                  crossAxisSpacing: spacing,
                  mainAxisSpacing: spacing,
                  childAspectRatio: ratio,
                ),
                itemCount: items.length,
                itemBuilder: (_, idx) {
                  final p = items[idx];
                  return ProductCard(
                    product: p,
                    activeFloor: pos.activeFloor,
                    onTap: () => showDialog(
                      context: context,
                      builder: (_) => VariantPickerModal(product: p),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}
