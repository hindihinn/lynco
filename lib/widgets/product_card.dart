import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';

class ProductCard extends StatelessWidget {
  final Product product;
  final String activeFloor;
  final VoidCallback onTap;

  const ProductCard({
    super.key,
    required this.product,
    required this.activeFloor,
    required this.onTap,
  });

  Color _badgeBg(String badge) {
    return switch (badge) {
      'New Arrival' => LyColors.dustyRose,
      'Limited' => LyColors.champagneBrass,
      _ => LyColors.espresso.withValues(alpha: 0.92),
    };
  }

  Color _badgeFg(String badge) {
    return switch (badge) {
      'Limited' => LyColors.espressoDark,
      _ => LyColors.alabaster,
    };
  }

  IconData _categoryIcon(String category) {
    return switch (category) {
      'Bags' => Icons.shopping_bag_outlined,
      'Shoes' => Icons.hiking_rounded,
      _ => Icons.checkroom_rounded,
    };
  }

  @override
  Widget build(BuildContext context) {
    final stock = product.totalStockForFloor(activeFloor);
    final colors = product.uniqueColors;
    final sizes = product.uniqueSizes;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isCompactCard =
            constraints.maxWidth < 185 || constraints.maxHeight < 275;
        final isTightHeight = constraints.maxHeight < 255;

        return Material(
          color: LyColors.pureWhite,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: LyColors.oakBorder),
                boxShadow: [
                  BoxShadow(
                    color: LyColors.espresso.withValues(alpha: 0.045),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 4:5 Boutique Editorial Photo Area
                  Expanded(
                    flex: isTightHeight ? 10 : (isCompactCard ? 11 : 12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(
                          color: LyColors.warmCanvas,
                          child: _buildProductImage(),
                        ),
                        // Subtle bottom gradient for polish
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 36,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  LyColors.espressoDark.withValues(alpha: 0.22),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Top Badges
                        Positioned(
                          top: 7,
                          left: 7,
                          right: 7,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              if (product.hasDiscount)
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: isCompactCard ? 6 : 8,
                                    vertical: 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: LyColors.statusRed,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    '-${product.discountPercent.toStringAsFixed(0)}%',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: isCompactCard ? 9 : 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                )
                              else if (product.badge != null &&
                                  product.badge!.isNotEmpty)
                                Flexible(
                                  child: Container(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: isCompactCard ? 6 : 8,
                                      vertical: 3.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _badgeBg(product.badge!),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      product.badge!,
                                      style: TextStyle(
                                        color: _badgeFg(product.badge!),
                                        fontSize: isCompactCard ? 9 : 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                )
                              else
                                const SizedBox.shrink(),
                              const SizedBox(width: 4),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isCompactCard ? 6 : 8,
                                  vertical: 3.5,
                                ),
                                decoration: BoxDecoration(
                                  color: stock == 0
                                      ? LyColors.statusRedBg
                                      : LyColors.pureWhite.withValues(alpha: 0.94),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: stock == 0
                                        ? LyColors.statusRed.withValues(alpha: 0.3)
                                        : LyColors.oakBorder.withValues(alpha: 0.6),
                                  ),
                                ),
                                child: Text(
                                  stock == 0 ? 'Habis' : 'Stok $stock',
                                  style: TextStyle(
                                    fontSize: isCompactCard ? 9.5 : 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: stock == 0
                                        ? LyColors.statusRed
                                        : (stock <= 3
                                            ? LyColors.statusAmber
                                            : LyColors.espresso),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Bottom Color Swatches Pill
                        if (colors.isNotEmpty)
                          Positioned(
                            bottom: 7,
                            left: 7,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 3.5),
                              decoration: BoxDecoration(
                                color: LyColors.pureWhite.withValues(alpha: 0.93),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: colors.take(4).map((c) {
                                  return Container(
                                    width: 10,
                                    height: 10,
                                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                    decoration: BoxDecoration(
                                      color: LyFormat.hexToColor(c['hex']!),
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: LyColors.oakBorder, width: 1),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  // Product Info Section
                  Expanded(
                    flex: isTightHeight ? 11 : (isCompactCard ? 10 : 9),
                    child: Padding(
                      padding: EdgeInsets.all(
                          isTightHeight ? 7 : (isCompactCard ? 8.5 : 10)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.category.toUpperCase(),
                            style: TextStyle(
                              fontSize: isCompactCard ? 8.5 : 9.5,
                              letterSpacing: 1.2,
                              fontWeight: FontWeight.w700,
                              color: LyColors.champagneBrass,
                            ),
                          ),
                          const SizedBox(height: 1.5),
                          Text(
                            product.name,
                            maxLines: isTightHeight ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.cormorantGaramond(
                              fontSize: isCompactCard ? 14 : 16,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                              color: LyColors.espresso,
                            ),
                          ),
                          if (!isTightHeight) const SizedBox(height: 3),
                          // Size chips (single-line wrap capped nicely)
                          if (sizes.isNotEmpty && !isTightHeight)
                            Wrap(
                              spacing: 3,
                              runSpacing: 3,
                              children: sizes
                                  .take(isCompactCard ? 4 : 5)
                                  .map((s) {
                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4.5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: LyColors.alabaster,
                                    borderRadius: BorderRadius.circular(5),
                                    border:
                                        Border.all(color: LyColors.oakBorder),
                                  ),
                                  child: Text(
                                    s,
                                    style: TextStyle(
                                      fontSize: isCompactCard ? 8.5 : 9.5,
                                      fontWeight: FontWeight.w600,
                                      color: LyColors.espressoMuted,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          const Spacer(),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: product.hasDiscount
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            LyFormat.rupiah(product.price),
                                            style: TextStyle(
                                              fontSize:
                                                  isCompactCard ? 9.5 : 10.5,
                                              color: LyColors.espressoMuted,
                                              decoration:
                                                  TextDecoration.lineThrough,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          Text(
                                            LyFormat.rupiah(
                                                product.effectivePrice),
                                            style: TextStyle(
                                              fontSize:
                                                  isCompactCard ? 12 : 13,
                                              fontWeight: FontWeight.w800,
                                              color: LyColors.statusRed,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      )
                                    : Text(
                                        LyFormat.rupiah(product.price),
                                        style: TextStyle(
                                          fontSize: isCompactCard ? 12 : 13,
                                          fontWeight: FontWeight.w800,
                                          color: LyColors.espresso,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                              ),
                              const SizedBox(width: 4),
                              Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isCompactCard ? 7 : 9,
                                  vertical: 4.5,
                                ),
                                decoration: BoxDecoration(
                                  color: LyColors.espresso,
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Text(
                                  isCompactCard ? 'Pilih' : 'Pilih Varian',
                                  style: TextStyle(
                                    fontSize: isCompactCard ? 9.5 : 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: LyColors.brassGlow,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildProductImage() {
    if (product.localImageBytes != null) {
      return Image.memory(
        product.localImageBytes!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _fallbackArt(),
      );
    }
    if (product.imageUrl != null && product.imageUrl!.isNotEmpty) {
      return Image.network(
        product.imageUrl!,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            color: LyColors.warmCanvas,
            alignment: Alignment.center,
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: LyColors.champagneBrass.withValues(alpha: 0.7),
              ),
            ),
          );
        },
        errorBuilder: (_, __, ___) => _fallbackArt(),
      );
    }
    return _fallbackArt();
  }

  Widget _fallbackArt() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [LyColors.warmCanvas, LyColors.lightOak],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _categoryIcon(product.category),
              size: 32,
              color: LyColors.champagneBrass,
            ),
            const SizedBox(height: 4),
            Text(
              'Ly & Co.',
              style: GoogleFonts.cormorantGaramond(
                fontStyle: FontStyle.italic,
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: LyColors.espressoMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
