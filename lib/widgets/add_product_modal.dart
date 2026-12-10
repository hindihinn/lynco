import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';

class AddProductModal extends StatefulWidget {
  const AddProductModal({super.key});

  @override
  State<AddProductModal> createState() => _AddProductModalState();
}

class _AddProductModalState extends State<AddProductModal> {
  late final TextEditingController skuCtrl;
  final nameCtrl = TextEditingController();
  final priceCtrl = TextEditingController(text: '750000');
  final discountPriceCtrl = TextEditingController();
  final costCtrl = TextEditingController(text: '390000');
  final customColorCtrl = TextEditingController();
  final floor1Ctrl = TextEditingController(text: '3');
  final floor2Ctrl = TextEditingController(text: '2');

  String category = 'Fashion';
  String? badge = 'New Arrival';
  Uint8List? pickedImageBytes;
  String? pickedImageName;
  bool isSaving = false;
  bool skuEditedManually = false;

  final List<Map<String, String>> palette = [
    {'name': 'Dusty Rose', 'hex': '#C58E8A'},
    {'name': 'Champagne', 'hex': '#E6D5BE'},
    {'name': 'Espresso', 'hex': '#3A2A20'},
    {'name': 'Ivory Cream', 'hex': '#F5EFE6'},
    {'name': 'Warm Oat', 'hex': '#D8C7B2'},
    {'name': 'Noir', 'hex': '#231F20'},
  ];

  final List<Map<String, String>> selectedColors = [
    {'name': 'Dusty Rose', 'hex': '#C58E8A'},
    {'name': 'Champagne', 'hex': '#E6D5BE'},
  ];

  List<String> selectedSizes = ['S', 'M', 'L'];

  @override
  void initState() {
    super.initState();
    final pos = context.read<PosProvider>();
    skuCtrl = TextEditingController(text: pos.suggestNextSku(category));
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final xfile = await picker.pickImage(
        source: source,
        maxWidth: 1200,
        imageQuality: 85,
      );
      if (xfile == null) return;
      final bytes = await xfile.readAsBytes();
      setState(() {
        pickedImageBytes = bytes;
        pickedImageName = xfile.name;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tidak dapat mengakses foto: $e')),
        );
      }
    }
  }

  void _addCustomColor() {
    final name = customColorCtrl.text.trim();
    if (name.isEmpty) return;
    if (palette.any((c) => c['name']!.toLowerCase() == name.toLowerCase())) {
      customColorCtrl.clear();
      return;
    }
    final entry = {'name': name, 'hex': '#C4A062'};
    setState(() {
      palette.add(entry);
      selectedColors.add(entry);
      customColorCtrl.clear();
    });
  }

  @override
  void dispose() {
    skuCtrl.dispose();
    nameCtrl.dispose();
    priceCtrl.dispose();
    discountPriceCtrl.dispose();
    costCtrl.dispose();
    customColorCtrl.dispose();
    floor1Ctrl.dispose();
    floor2Ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final totalCombos = selectedColors.length * selectedSizes.length;
    final screenW = MediaQuery.of(context).size.width;
    final isMobile = screenW < 560;

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 24,
        vertical: isMobile ? 16 : 24,
      ),
      backgroundColor: LyColors.alabaster,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 760),
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(isMobile ? 16 : 22, 16, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Tambah Produk & Matriks Varian Baru',
                          style: GoogleFonts.cormorantGaramond(
                            fontSize: isMobile ? 20 : 23,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          pos.isSupabaseLive
                              ? 'Foto otomatis diunggah ke Supabase Storage (product-images).'
                              : 'Mode Lokal: Foto langsung tampil di katalog & kartu produk.',
                          style: const TextStyle(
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
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(isMobile ? 14 : 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Photo Upload Section
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: isMobile ? 84 : 96,
                          height: isMobile ? 105 : 118,
                          decoration: BoxDecoration(
                            color: LyColors.lightOak,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: LyColors.oakBorder),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: pickedImageBytes != null
                              ? Image.memory(pickedImageBytes!,
                                  fit: BoxFit.cover)
                              : const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add_a_photo_outlined,
                                        color: LyColors.espressoMuted),
                                    SizedBox(height: 4),
                                    Text(
                                      'Foto 4:5',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: LyColors.espressoMuted,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Foto Katalog Produk',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                pickedImageName ??
                                    'Pilih foto produk dari galeri atau kamera.',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: LyColors.espressoMuted,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        _pickPhoto(ImageSource.gallery),
                                    icon: const Icon(
                                        Icons.photo_library_outlined,
                                        size: 16),
                                    label: const Text('Galeri'),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () =>
                                        _pickPhoto(ImageSource.camera),
                                    icon: const Icon(Icons.camera_alt_outlined,
                                        size: 16),
                                    label: const Text('Kamera'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Basic Info
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: skuCtrl,
                            onChanged: (_) => skuEditedManually = true,
                            decoration: const InputDecoration(labelText: 'SKU'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: DropdownButtonFormField<String>(
                            key: ValueKey('add-cat-$category'),
                            initialValue: category,
                            isExpanded: true,
                            decoration:
                                const InputDecoration(labelText: 'Kategori'),
                            items: ['Fashion', 'Bags', 'Shoes']
                                .map((c) => DropdownMenuItem(
                                      value: c,
                                      child: Text(c),
                                    ))
                                .toList(),
                            onChanged: (v) => setState(() {
                              category = v ?? 'Fashion';
                              if (!skuEditedManually) {
                                skuCtrl.text = pos.suggestNextSku(category);
                              }
                              if (category == 'Shoes') {
                                selectedSizes = ['36', '37', '38', '39', '40'];
                              } else if (category == 'Bags') {
                                selectedSizes = ['Mini', 'Medium'];
                              } else {
                                selectedSizes = ['S', 'M', 'L'];
                              }
                            }),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nama Produk Butik',
                        hintText: 'Contoh: Celine Satin Wrap Dress',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: priceCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                                labelText: 'Harga Awal (Rp)'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: costCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            decoration:
                                const InputDecoration(labelText: 'HPP (Rp)'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Builder(builder: (_) {
                      final rawPrice = double.tryParse(priceCtrl.text) ?? 0;
                      final rawDisc =
                          double.tryParse(discountPriceCtrl.text.trim());
                      final hasValidDisc = rawDisc != null &&
                          rawDisc > 0 &&
                          rawPrice > 0 &&
                          rawDisc < rawPrice;
                      final discPct = hasValidDisc
                          ? ((rawPrice - rawDisc) / rawPrice) * 100
                          : 0.0;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: discountPriceCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'Harga Diskon / Hangtag (Rp) — Opsional',
                              hintText: 'Kosongkan jika tidak sedang diskon',
                              helperText: hasValidDisc
                                  ? 'Hemat ${discPct.toStringAsFixed(0)}% (${LyFormat.rupiah(rawPrice - rawDisc)}) — Hangtag tampil 2 harga (coret & bold).'
                                  : 'Jika diisi lebih rendah dari Harga Awal, Hangtag otomatis tampil 2 harga & terhubung ke P&L.',
                              helperMaxLines: 2,
                            ),
                          ),
                        ],
                      );
                    }),
                    const SizedBox(height: 14),

                    // Badge Selector
                    const Text(
                      'Label / Badge Display',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        null,
                        'New Arrival',
                        'Best Seller',
                        'Limited',
                      ].map((b) {
                        final sel = badge == b;
                        return ChoiceChip(
                          label: Text(b ?? 'Tanpa Badge'),
                          selected: sel,
                          onSelected: (_) => setState(() => badge = b),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),

                    // Color Palette Picker + Custom Color
                    Text(
                      'Pilihan Warna (${selectedColors.length})',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: palette.map((c) {
                        final isSelected =
                            selectedColors.any((x) => x['name'] == c['name']);
                        return FilterChip(
                          selected: isSelected,
                          avatar: CircleAvatar(
                            backgroundColor: LyFormat.hexToColor(c['hex']!),
                          ),
                          label: Text(c['name']!),
                          onSelected: (sel) {
                            setState(() {
                              if (sel) {
                                selectedColors.add(c);
                              } else if (selectedColors.length > 1) {
                                selectedColors.removeWhere(
                                    (x) => x['name'] == c['name']);
                              }
                            });
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: customColorCtrl,
                            decoration: const InputDecoration(
                              hintText: 'Tambah warna custom (mis: Sage Mist)',
                              isDense: true,
                            ),
                            onSubmitted: (_) => _addCustomColor(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: _addCustomColor,
                          child: const Text('+ Warna'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Size Presets
                    Text(
                      'Preset Ukuran (${selectedSizes.join(", ")})',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _presetBtn('Pakaian XS–XL', ['XS', 'S', 'M', 'L', 'XL']),
                        _presetBtn('Pakaian S–L', ['S', 'M', 'L']),
                        _presetBtn('Sepatu 36–40', ['36', '37', '38', '39', '40']),
                        _presetBtn('Tas Mini/Med', ['Mini', 'Medium']),
                        _presetBtn('All Size', ['All Size']),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Initial Stock per Variant
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: floor1Ctrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Stok Awal Lt. 1 / Var'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: floor2Ctrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Stok Awal Lt. 2 / Var'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: LyColors.warmCanvas,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: LyColors.oakBorder),
                      ),
                      child: Text(
                        'Otomatis membuat $totalCombos kombinasi varian (Warna × Ukuran).',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: LyColors.espresso,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: LyColors.warmCanvas,
                border: Border(top: BorderSide(color: LyColors.oakBorder)),
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(22)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: isSaving ? null : () => Navigator.pop(context),
                    child: const Text('Batal'),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: isSaving
                        ? null
                        : () async {
                            final sku = skuCtrl.text.trim().toUpperCase();
                            final name = nameCtrl.text.trim();
                            final price = double.tryParse(priceCtrl.text) ?? 0;
                            final rawDiscText = discountPriceCtrl.text.trim();
                            final parsedDisc = rawDiscText.isEmpty
                                ? null
                                : double.tryParse(rawDiscText);
                            final cost = double.tryParse(costCtrl.text) ?? 0;

                            if (sku.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('SKU produk wajib diisi.')),
                              );
                              return;
                            }
                            if (pos.products
                                .any((p) => p.sku.toUpperCase() == sku)) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text('SKU "$sku" sudah digunakan.')),
                              );
                              return;
                            }
                            if (name.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Nama produk wajib diisi.')),
                              );
                              return;
                            }
                            if (price <= 0) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text(
                                        'Harga jual harus lebih dari Rp 0.')),
                              );
                              return;
                            }
                            if (parsedDisc != null &&
                                (parsedDisc <= 0 || parsedDisc >= price)) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                      'Harga diskon harus > Rp 0 dan lebih rendah dari Harga Awal.'),
                                ),
                              );
                              return;
                            }

                            setState(() => isSaving = true);
                            try {
                              await pos.createProductWithMatrix(
                                sku: sku,
                                name: name,
                                category: category,
                                price: price,
                                discountPrice: parsedDisc,
                                costPrice: cost < 0 ? 0 : cost,
                                badge: badge,
                                imageBytes: pickedImageBytes,
                                imageFileName: pickedImageName,
                                colors: selectedColors,
                                sizes: selectedSizes,
                                initialFloor1:
                                    int.tryParse(floor1Ctrl.text) ?? 0,
                                initialFloor2:
                                    int.tryParse(floor2Ctrl.text) ?? 0,
                              );
                              if (context.mounted) {
                                Navigator.pop(context);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Produk "$name" berhasil disimpan dengan $totalCombos varian.',
                                    ),
                                  ),
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                setState(() => isSaving = false);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content:
                                          Text('Gagal menyimpan produk: $e')),
                                );
                              }
                            }
                          },
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: Text(isSaving ? 'Menyimpan...' : 'Simpan Produk'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _presetBtn(String label, List<String> sizes) {
    final active = selectedSizes.join(',') == sizes.join(',');
    return ChoiceChip(
      label: Text(label),
      selected: active,
      onSelected: (_) => setState(() => selectedSizes = List.from(sizes)),
    );
  }
}
