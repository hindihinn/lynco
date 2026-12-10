import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';

class VariantPickerModal extends StatefulWidget {
  final Product product;

  const VariantPickerModal({super.key, required this.product});

  @override
  State<VariantPickerModal> createState() => _VariantPickerModalState();
}

class _VariantPickerModalState extends State<VariantPickerModal> {
  String selectedColor = '';
  String selectedSize = '';
  String selectedFloor = 'Lantai 1';
  int qty = 1;
  final TextEditingController noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    final pos = context.read<PosProvider>();
    selectedFloor =
        pos.activeFloor == 'Lantai 2' ? 'Lantai 2' : 'Lantai 1';
    _selectBestInitialVariant();
  }

  void _selectBestInitialVariant() {
    if (widget.product.variants.isEmpty) return;
    // Prefer first variant with stock on selectedFloor
    final inStock = widget.product.variants
        .where((v) => v.stockForFloor(selectedFloor) > 0)
        .toList();
    final chosen = inStock.isNotEmpty
        ? inStock.first
        : widget.product.variants.first;
    selectedColor = chosen.colorName;
    selectedSize = chosen.sizeLabel;
  }

  @override
  void dispose() {
    noteCtrl.dispose();
    super.dispose();
  }

  ProductVariant? _findVariant(String color, String size) {
    for (final v in widget.product.variants) {
      if (v.colorName == color && v.sizeLabel == size) return v;
    }
    return null;
  }

  void _onColorSelected(String colorName) {
    setState(() {
      selectedColor = colorName;
      qty = 1;
      // If current size is out of stock for this color, switch to first in-stock size
      final currentVar = _findVariant(selectedColor, selectedSize);
      if ((currentVar?.stockForFloor(selectedFloor) ?? 0) <= 0) {
        final alt = widget.product.variants
            .where((v) =>
                v.colorName == selectedColor &&
                v.stockForFloor(selectedFloor) > 0)
            .toList();
        if (alt.isNotEmpty) {
          selectedSize = alt.first.sizeLabel;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final showFloorPicker = pos.activeFloor == 'Semua';
    final floor = showFloorPicker ? selectedFloor : pos.activeFloor;
    final otherFloor = floor == 'Lantai 1' ? 'Lantai 2' : 'Lantai 1';

    if (widget.product.variants.isEmpty) {
      return AlertDialog(
        title: Text(widget.product.name),
        content: const Text('Produk ini belum memiliki varian warna & ukuran.'),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      );
    }

    final activeVariant = _findVariant(selectedColor, selectedSize);
    final availableStock = activeVariant?.stockForFloor(floor) ?? 0;
    final otherFloorStock = activeVariant?.stockForFloor(otherFloor) ?? 0;
    final screenW = MediaQuery.of(context).size.width;
    final isMobile = screenW < 520;

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 14 : 28,
        vertical: 20,
      ),
      backgroundColor: LyColors.alabaster,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 10, 12),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 58,
                      height: 72,
                      color: LyColors.lightOak,
                      child: _buildThumb(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${widget.product.sku} • ${widget.product.category}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: LyColors.champagneBrass,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          widget.product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.cormorantGaramond(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                            height: 1.1,
                            color: LyColors.espresso,
                          ),
                        ),
                        const SizedBox(height: 2),
                        if (widget.product.hasDiscount)
                          Wrap(
                            spacing: 6,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                LyFormat.rupiah(widget.product.price),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: LyColors.espressoMuted,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                              Text(
                                LyFormat.rupiah(widget.product.effectivePrice),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: LyColors.statusRed,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: LyColors.statusRedBg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '-${widget.product.discountPercent.toStringAsFixed(0)}%',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: LyColors.statusRed,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          Text(
                            LyFormat.rupiah(widget.product.price),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: LyColors.espresso,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: LyColors.oakBorder),

            // Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (showFloorPicker) ...[
                      const Text(
                        'Ambil Stok dari Lantai',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                                value: 'Lantai 1', label: Text('Lantai 1')),
                            ButtonSegment(
                                value: 'Lantai 2', label: Text('Lantai 2')),
                          ],
                          selected: {selectedFloor},
                          onSelectionChanged: (s) => setState(() {
                            selectedFloor = s.first;
                            qty = 1;
                          }),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    const Text(
                      '1. Pilih Warna',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: widget.product.uniqueColors.map((c) {
                        final isSel = c['name'] == selectedColor;
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _onColorSelected(c['name']!),
                          child: Container(
                            height: 42,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? LyColors.espresso
                                  : LyColors.pureWhite,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSel
                                    ? LyColors.champagneBrass
                                    : LyColors.oakBorder,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 15,
                                  height: 15,
                                  decoration: BoxDecoration(
                                    color: LyFormat.hexToColor(c['hex']!),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  c['name']!,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: isSel
                                        ? LyColors.alabaster
                                        : LyColors.espresso,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          '2. Pilih Ukuran ($floor)',
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 13),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: availableStock > 0
                                ? LyColors.statusGreenBg
                                : LyColors.statusRedBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            availableStock > 0
                                ? 'Tersedia: $availableStock pcs'
                                : 'Habis di $floor',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: availableStock > 0
                                  ? LyColors.statusGreen
                                  : LyColors.statusRed,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (otherFloorStock > 0 && availableStock == 0) ...[
                      const SizedBox(height: 6),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        decoration: BoxDecoration(
                          color: LyColors.dustyRoseSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: LyColors.dustyRose.withValues(alpha: 0.6),
                          ),
                        ),
                        child: Text(
                          'Info Display: Tersedia $otherFloorStock pcs di $otherFloor.',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: LyColors.espresso,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: widget.product.uniqueSizes.map((s) {
                        final v = _findVariant(selectedColor, s);
                        final st = v?.stockForFloor(floor) ?? 0;
                        final isSel = s == selectedSize;
                        final disabled = st <= 0;
                        return InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => setState(() {
                            selectedSize = s;
                            qty = 1;
                          }),
                          child: Container(
                            constraints: const BoxConstraints(
                                minWidth: 64, minHeight: 46),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 11, vertical: 6),
                            decoration: BoxDecoration(
                              color: disabled
                                  ? LyColors.warmCanvas
                                  : (isSel
                                      ? LyColors.espresso
                                      : LyColors.pureWhite),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isSel
                                    ? (disabled
                                        ? LyColors.statusRed
                                        : LyColors.champagneBrass)
                                    : LyColors.oakBorder,
                                width: isSel ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  s,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: disabled
                                        ? LyColors.espressoMuted
                                            .withValues(alpha: 0.55)
                                        : (isSel
                                            ? LyColors.alabaster
                                            : LyColors.espresso),
                                  ),
                                ),
                                Text(
                                  disabled ? 'Habis' : 'Stok $st',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: disabled
                                        ? LyColors.statusRed
                                        : (isSel
                                            ? LyColors.brassGlow
                                            : LyColors.espressoMuted),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      '3. Catatan Permak / Bungkus Kado (Opsional)',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                        hintText:
                            'Contoh: Bungkus pita dusty rose / potong 2 cm...',
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Bottom Action Bar (responsive for mobile & tablet)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: LyColors.warmCanvas,
                border: Border(top: BorderSide(color: LyColors.oakBorder)),
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(22)),
              ),
              child: isMobile
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Jumlah (pcs)',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            _qtyStepper(availableStock),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _addButton(pos, activeVariant, availableStock, floor),
                      ],
                    )
                  : Row(
                      children: [
                        _qtyStepper(availableStock),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _addButton(
                              pos, activeVariant, availableStock, floor),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _qtyStepper(int availableStock) {
    return Container(
      decoration: BoxDecoration(
        color: LyColors.pureWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: LyColors.oakBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
            onPressed: qty > 1 ? () => setState(() => qty--) : null,
            icon: const Icon(Icons.remove_rounded, size: 18),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '$qty',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
            onPressed:
                qty < availableStock ? () => setState(() => qty++) : null,
            icon: const Icon(Icons.add_rounded, size: 18),
          ),
        ],
      ),
    );
  }

  Widget _addButton(
    PosProvider pos,
    ProductVariant? activeVariant,
    int availableStock,
    String floor,
  ) {
    return ElevatedButton.icon(
      onPressed: (activeVariant == null || availableStock <= 0)
          ? null
          : () {
              final err = pos.addToCart(
                widget.product,
                activeVariant,
                qty: qty,
                note: noteCtrl.text.trim().isEmpty
                    ? null
                    : noteCtrl.text.trim(),
                floorOverride: floor,
              );
              if (err != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(err)),
                );
              } else {
                Navigator.pop(context);
              }
            },
      icon: const Icon(Icons.shopping_bag_outlined, size: 18),
      label: Text(
        'Tambah • ${LyFormat.rupiah(widget.product.effectivePrice * qty)}',
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildThumb() {
    if (widget.product.localImageBytes != null) {
      return Image.memory(widget.product.localImageBytes!, fit: BoxFit.cover);
    }
    if (widget.product.imageUrl != null &&
        widget.product.imageUrl!.isNotEmpty) {
      return Image.network(
        widget.product.imageUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.checkroom_rounded, color: LyColors.champagneBrass),
      );
    }
    return const Icon(Icons.checkroom_rounded, color: LyColors.champagneBrass);
  }
}
