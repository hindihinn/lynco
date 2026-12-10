import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';

/// Modal Matriks Penambahan Stok Varian (Warna x Ukuran) yang User-Friendly
/// Responsif untuk Mobile, Tablet Portrait, dan Tablet Landscape.
class StockMatrixModal extends StatefulWidget {
  final Product? initialProduct;

  const StockMatrixModal({super.key, this.initialProduct});

  @override
  State<StockMatrixModal> createState() => _StockMatrixModalState();
}

class _StockMatrixModalState extends State<StockMatrixModal> {
  Product? selectedProduct;
  String selectedFloor = 'Lantai 1';
  DateTime receiptDate = DateTime.now();
  final Map<String, int> additions = {};
  final TextEditingController supplierCtrl = TextEditingController();
  final TextEditingController trackingCtrl = TextEditingController();
  final TextEditingController noteCtrl = TextEditingController();
  bool isSaving = false;

  @override
  void initState() {
    super.initState();
    final pos = context.read<PosProvider>();
    if (pos.activeFloor == 'Lantai 2') {
      selectedFloor = 'Lantai 2';
    }
    if (widget.initialProduct != null) {
      selectedProduct = widget.initialProduct;
    } else if (pos.products.isNotEmpty) {
      selectedProduct = pos.products.first;
    }
  }

  @override
  void dispose() {
    supplierCtrl.dispose();
    trackingCtrl.dispose();
    noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickReceiptDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: receiptDate,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
    );
    if (picked != null) {
      setState(() => receiptDate = picked);
    }
  }

  int get totalAdded => additions.values.fold(0, (s, v) => s + v);

  void _quickFillAll(int delta) {
    final prod = selectedProduct;
    if (prod == null) return;
    setState(() {
      for (final v in prod.variants) {
        additions[v.id] = (additions[v.id] ?? 0) + delta;
      }
    });
  }

  void _fillEmptyOnly(int qty) {
    final prod = selectedProduct;
    if (prod == null) return;
    setState(() {
      for (final v in prod.variants) {
        if (v.stockForFloor(selectedFloor) == 0) {
          additions[v.id] = (additions[v.id] ?? 0) + qty;
        }
      }
    });
  }

  void _resetAll() {
    setState(() => additions.clear());
  }

  ProductVariant? _findVariant(String color, String size) {
    final prod = selectedProduct;
    if (prod == null) return null;
    for (final v in prod.variants) {
      if (v.colorName == color && v.sizeLabel == size) return v;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final prod = selectedProduct;
    final screenW = MediaQuery.of(context).size.width;
    final isMobile = screenW < 600;

    if (prod == null || pos.products.isEmpty) {
      return AlertDialog(
        title: const Text('Belum Ada Produk'),
        content: const Text(
            'Tambahkan produk terlebih dahulu di menu Katalog sebelum mengisi stok varian.'),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      );
    }

    final colors = prod.uniqueColors;
    final sizes = prod.uniqueSizes;

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 10 : 24,
        vertical: isMobile ? 16 : 24,
      ),
      backgroundColor: LyColors.alabaster,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840, maxHeight: 740),
        child: Column(
          children: [
            // Header
            Padding(
              padding: EdgeInsets.fromLTRB(isMobile ? 14 : 20, 14, 8, 10),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: LyColors.espresso,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.grid_view_rounded,
                      color: LyColors.brassGlow,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Matriks Stok Varian (Warna × Ukuran)',
                          style: GoogleFonts.cormorantGaramond(
                            fontSize: isMobile ? 19 : 22,
                            fontWeight: FontWeight.w700,
                            color: LyColors.espresso,
                          ),
                        ),
                        const Text(
                          'Ketuk + / − di setiap sel, atau gunakan tombol Isi Cepat.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: LyColors.espressoMuted,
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

            // Product & Floor Selector + Quick Fill Toolbar
            Padding(
              padding: EdgeInsets.fromLTRB(
                  isMobile ? 14 : 20, 12, isMobile ? 14 : 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (isMobile) ...[
                    _productDropdown(pos, prod),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: _floorSegment(),
                    ),
                  ] else
                    Row(
                      children: [
                        Expanded(child: _productDropdown(pos, prod)),
                        const SizedBox(width: 12),
                        _floorSegment(),
                      ],
                    ),
                  const SizedBox(height: 10),
                  // Form Info Penerimaan / Supplier (Tanggal, Supplier/Toko, No. Resi)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 42),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          backgroundColor: LyColors.pureWhite,
                        ),
                        onPressed: _pickReceiptDate,
                        icon: const Icon(Icons.calendar_today_rounded,
                            size: 14, color: LyColors.champagneBrass),
                        label: Text(
                          DateFormat('dd MMM yyyy').format(receiptDate),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      SizedBox(
                        width: isMobile ? double.infinity : 220,
                        child: TextField(
                          controller: supplierCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nama Supplier / Toko',
                            hintText: 'Contoh: Konveksi Bandung',
                            isDense: true,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: isMobile ? double.infinity : 220,
                        child: TextField(
                          controller: trackingCtrl,
                          decoration: const InputDecoration(
                            labelText: 'No. Resi / Surat Pengiriman',
                            hintText: 'Contoh: JNE-889120 / SJ-01',
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Quick-fill toolbar
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _quickChip('+1 Semua', () => _quickFillAll(1)),
                        const SizedBox(width: 6),
                        _quickChip('+3 Semua', () => _quickFillAll(3)),
                        const SizedBox(width: 6),
                        _quickChip('+5 Semua', () => _quickFillAll(5)),
                        const SizedBox(width: 6),
                        _quickChip(
                          'Isi Kosong (0) +3',
                          () => _fillEmptyOnly(3),
                          accent: true,
                        ),
                        const SizedBox(width: 6),
                        _quickChip('Reset (0)', _resetAll, muted: true),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Interactive Color x Size Matrix Table
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                    horizontal: isMobile ? 12 : 20, vertical: 6),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    columnSpacing: isMobile ? 16 : 24,
                    horizontalMargin: isMobile ? 10 : 16,
                    headingRowColor:
                        const WidgetStatePropertyAll(LyColors.warmCanvas),
                    dataRowMinHeight: 74,
                    dataRowMaxHeight: 84,
                    border: TableBorder.all(
                      color: LyColors.oakBorder,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    columns: [
                      const DataColumn(
                        label: Text(
                          'WARNA',
                          style: TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                      ),
                      ...sizes.map(
                        (s) => DataColumn(
                          label: Center(
                            child: Text(
                              'UKURAN $s',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 12),
                            ),
                          ),
                        ),
                      ),
                    ],
                    rows: colors.map((c) {
                      return DataRow(
                        cells: [
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: LyFormat.hexToColor(c['hex']!),
                                    shape: BoxShape.circle,
                                    border:
                                        Border.all(color: LyColors.oakBorder),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  c['name']!,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12.5),
                                ),
                              ],
                            ),
                          ),
                          ...sizes.map((s) {
                            final v = _findVariant(c['name']!, s);
                            if (v == null) {
                              return const DataCell(Center(child: Text('—')));
                            }
                            final current = v.stockForFloor(selectedFloor);
                            final add = additions[v.id] ?? 0;
                            final next = current + add;
                            final statusColor = current == 0
                                ? LyColors.statusRed
                                : (current <= 2
                                    ? LyColors.statusAmber
                                    : LyColors.statusGreen);
                            final statusBg = current == 0
                                ? LyColors.statusRedBg
                                : (current <= 2
                                    ? LyColors.statusAmberBg
                                    : LyColors.statusGreenBg);

                            return DataCell(
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 6),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: statusBg,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        add > 0
                                            ? '$current → $next pcs'
                                            : 'Stok: $current',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: statusColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _stepBtn(
                                          Icons.remove,
                                          add > 0
                                              ? () => setState(() =>
                                                  additions[v.id] = add - 1)
                                              : null,
                                        ),
                                        Container(
                                          width: 30,
                                          alignment: Alignment.center,
                                          child: Text(
                                            '+$add',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 12.5,
                                              color: add > 0
                                                  ? LyColors.espresso
                                                  : LyColors.espressoMuted,
                                            ),
                                          ),
                                        ),
                                        _stepBtn(
                                          Icons.add,
                                          () => setState(() =>
                                              additions[v.id] = add + 1),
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
                    }).toList(),
                  ),
                ),
              ),
            ),

            // Footer: Note + Save Button (stacks cleanly on mobile)
            Container(
              padding: EdgeInsets.all(isMobile ? 12 : 16),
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
                        TextField(
                          controller: noteCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Catatan restock (opsional)...',
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _saveButton(pos, prod),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: noteCtrl,
                            decoration: const InputDecoration(
                              hintText:
                                  'Catatan restock (mis: Kiriman Supplier Batch #12)...',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        _saveButton(pos, prod),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _productDropdown(PosProvider pos, Product prod) {
    return DropdownButtonFormField<String>(
      key: ValueKey('stock-prod-${prod.id}'),
      initialValue: prod.id,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Pilih Produk',
        isDense: true,
      ),
      items: pos.products.map((p) {
        return DropdownMenuItem(
          value: p.id,
          child: Text(
            '${p.sku} — ${p.name}',
            overflow: TextOverflow.ellipsis,
          ),
        );
      }).toList(),
      onChanged: (val) {
        if (val == null) return;
        setState(() {
          selectedProduct = pos.products.firstWhere((p) => p.id == val);
          additions.clear();
        });
      },
    );
  }

  Widget _floorSegment() {
    return SegmentedButton<String>(
      segments: const [
        ButtonSegment(value: 'Lantai 1', label: Text('Lantai 1')),
        ButtonSegment(value: 'Lantai 2', label: Text('Lantai 2')),
      ],
      selected: {selectedFloor},
      onSelectionChanged: (s) => setState(() => selectedFloor = s.first),
    );
  }

  Widget _saveButton(PosProvider pos, Product prod) {
    return ElevatedButton.icon(
      onPressed: (totalAdded <= 0 || isSaving)
          ? null
          : () async {
              setState(() => isSaving = true);
              try {
                final added = await pos.applyVariantStockMatrix(
                  product: prod,
                  floor: selectedFloor,
                  additionsByVariantId: additions,
                  note: noteCtrl.text.trim(),
                  receiptDate: receiptDate,
                  supplierName: supplierCtrl.text.trim(),
                  trackingNo: trackingCtrl.text.trim(),
                );
                if (mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Berhasil menambah +$added pcs ke $selectedFloor (${prod.name}).',
                      ),
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  setState(() => isSaving = false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Gagal menyimpan stok: $e')),
                  );
                }
              }
            },
      icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
      label: Text(
        isSaving ? 'Menyimpan...' : 'Simpan Restock (+$totalAdded pcs)',
      ),
    );
  }

  Widget _quickChip(String label, VoidCallback onTap,
      {bool accent = false, bool muted = false}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: accent
              ? LyColors.dustyRoseSoft
              : (muted ? LyColors.warmCanvas : LyColors.pureWhite),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: accent ? LyColors.dustyRose : LyColors.oakBorder,
          ),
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

  Widget _stepBtn(IconData icon, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: onTap == null ? LyColors.warmCanvas : LyColors.pureWhite,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: LyColors.oakBorder),
        ),
        child: Icon(
          icon,
          size: 15,
          color: onTap == null
              ? LyColors.espressoMuted.withValues(alpha: 0.4)
              : LyColors.espresso,
        ),
      ),
    );
  }
}
