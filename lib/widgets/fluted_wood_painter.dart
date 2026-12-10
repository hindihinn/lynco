import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';

/// Efek panel kayu garis vertikal (Fluted Light Oak / Fluted Deep Espresso)
/// dengan lis kuningan champagne & warm ambient LED glow,
/// terinspirasi dari meja kasir Lantai 1, island display Lantai 2, dan fasad Ly & Co.
class FlutedWoodBox extends StatelessWidget {
  final Widget child;
  final bool dark;
  final bool showBrassTrim;
  final BorderRadius? borderRadius;
  final EdgeInsetsGeometry? padding;

  const FlutedWoodBox({
    super.key,
    required this.child,
    this.dark = false,
    this.showBrassTrim = false,
    this.borderRadius,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius ?? BorderRadius.zero,
      child: CustomPaint(
        painter: _FlutedPainter(dark: dark, showBrassTrim: showBrassTrim),
        child: Container(
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

class _FlutedPainter extends CustomPainter {
  final bool dark;
  final bool showBrassTrim;

  _FlutedPainter({required this.dark, required this.showBrassTrim});

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()
      ..color = dark ? LyColors.espressoDark : LyColors.lightOak;
    canvas.drawRect(Offset.zero & size, bgPaint);

    // Subtle warm LED cove lighting wash from top
    final glowShader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: dark
          ? [
              LyColors.champagneBrass.withValues(alpha: 0.14),
              Colors.transparent,
              Colors.black.withValues(alpha: 0.16),
            ]
          : [
              LyColors.brassGlow.withValues(alpha: 0.34),
              Colors.transparent,
              LyColors.champagneBrass.withValues(alpha: 0.08),
            ],
      stops: const [0.0, 0.45, 1.0],
    ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..shader = glowShader);

    final stripePaint = Paint()
      ..color = dark
          ? Colors.white.withValues(alpha: 0.04)
          : LyColors.pureWhite.withValues(alpha: 0.42);
    final groovePaint = Paint()
      ..color = dark
          ? Colors.black.withValues(alpha: 0.22)
          : LyColors.champagneBrass.withValues(alpha: 0.15);

    const double step = 11;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 4.5, size.height), stripePaint);
      canvas.drawRect(Rect.fromLTWH(x + 4.5, 0, 1.2, size.height), groovePaint);
    }

    // Brushed champagne-gold plinth hairline (matches Lantai 1 & 2 counter base)
    if (showBrassTrim) {
      final brassGradient = LinearGradient(
        colors: [
          LyColors.champagneBrass.withValues(alpha: 0.65),
          LyColors.brassGlow,
          LyColors.champagneBrass,
          LyColors.brassGlow.withValues(alpha: 0.85),
        ],
      ).createShader(Rect.fromLTWH(0, size.height - 2.5, size.width, 2.5));
      canvas.drawRect(
        Rect.fromLTWH(0, size.height - 2.5, size.width, 2.5),
        Paint()..shader = brassGradient,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FlutedPainter oldDelegate) =>
      oldDelegate.dark != dark || oldDelegate.showBrassTrim != showBrassTrim;
}

/// Logo kaligrafi/serif backlit khas fasad & signage Ly & Co.
/// Jika pengguna mengunggah logo custom di Pengaturan Toko, logo akan tampil berbingkai emas.
class LyBrandLogo extends StatelessWidget {
  final String name;
  final String? tagline;
  final double fontSize;
  final bool darkBackground;
  final bool centered;
  final Uint8List? logoBytes;
  final String? logoUrl;

  const LyBrandLogo({
    super.key,
    required this.name,
    this.tagline,
    this.fontSize = 30,
    this.darkBackground = false,
    this.centered = false,
    this.logoBytes,
    this.logoUrl,
  });

  bool get _hasLogo =>
      (logoBytes != null && logoBytes!.isNotEmpty) ||
      (logoUrl != null && logoUrl!.trim().isNotEmpty);

  Widget _buildLogoThumb(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: LyColors.pureWhite,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: LyColors.champagneBrass,
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: LyColors.brassGlow.withValues(alpha: 0.45),
            blurRadius: 8,
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: logoBytes != null && logoBytes!.isNotEmpty
          ? Image.memory(logoBytes!, fit: BoxFit.cover)
          : Image.network(
              logoUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.storefront_rounded,
                size: 18,
                color: LyColors.champagneBrass,
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textColor = darkBackground ? LyColors.alabaster : LyColors.espresso;
    final logoSize = (fontSize * 1.15).clamp(28.0, 48.0);

    final textColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.cormorantGaramond(
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            fontStyle: FontStyle.italic,
            color: textColor,
            height: 1.0,
            shadows: [
              Shadow(
                color: LyColors.brassGlow.withValues(
                  alpha: darkBackground ? 0.55 : 0.85,
                ),
                blurRadius: 12,
              ),
              Shadow(
                color: LyColors.champagneBrass.withValues(alpha: 0.35),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
        ),
        if (tagline != null && tagline!.trim().isNotEmpty) ...[
          const SizedBox(height: 5),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 14,
                height: 1,
                color: LyColors.champagneBrass.withValues(alpha: 0.75),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  tagline!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: fontSize <= 24 ? 8.5 : 9.5,
                    letterSpacing: 2.0,
                    fontWeight: FontWeight.w600,
                    color: darkBackground
                        ? LyColors.brassLight
                        : LyColors.champagneBrass,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 14,
                height: 1,
                color: LyColors.champagneBrass.withValues(alpha: 0.75),
              ),
            ],
          ),
        ],
      ],
    );

    if (!_hasLogo) return textColumn;

    if (centered) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildLogoThumb(logoSize + 6),
          const SizedBox(height: 8),
          textColumn,
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildLogoThumb(logoSize),
        const SizedBox(width: 9),
        Flexible(child: textColumn),
      ],
    );
  }
}
