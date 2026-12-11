import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/cart_panel.dart';
import '../widgets/fluted_wood_painter.dart';
import '../widgets/sidebar_nav.dart';
import '../widgets/stock_matrix_modal.dart';
import 'cashbook_screen.dart';
import 'catalog_screen.dart';
import 'finance_screen.dart';
import 'login_screen.dart';
import 'members_screen.dart';
import 'pos_screen.dart';
import 'settings_screen.dart';
import 'stock_opname_screen.dart';
import 'stock_screen.dart';
import 'transactions_screen.dart';
import 'vouchers_screen.dart';

class MainShell extends StatelessWidget {
  const MainShell({super.key});

  Widget _buildActiveScreen(AppMenu menu) {
    return switch (menu) {
      AppMenu.pos => const PosScreen(),
      AppMenu.transactions => const TransactionsScreen(),
      AppMenu.catalog => const CatalogScreen(),
      AppMenu.stock => const StockScreen(),
      AppMenu.stockOpname => const StockOpnameScreen(),
      AppMenu.members => const MembersScreen(),
      AppMenu.vouchers => const VouchersScreen(),
      AppMenu.finance => const FinanceScreen(),
      AppMenu.cashbook => const CashbookScreen(),
      AppMenu.settings => const SettingsScreen(),
    };
  }

  String _menuTitle(AppMenu menu) {
    return switch (menu) {
      AppMenu.pos => 'Kasir POS',
      AppMenu.transactions => 'Riwayat & Retur',
      AppMenu.catalog => 'Stock Barang (SKU)',
      AppMenu.stock => 'Penambahan Stock',
      AppMenu.stockOpname => 'Stock Opname',
      AppMenu.members => 'Member VIP',
      AppMenu.vouchers => 'Promo & Voucher',
      AppMenu.finance => 'Keuangan',
      AppMenu.cashbook => 'Buku Kas',
      AppMenu.settings => 'Pengaturan',
    };
  }

  void _openCartBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.9,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          child: const CartPanel(isBottomSheet: true),
        ),
      ),
    );
  }

  /// Strip indikator sinkronisasi halus yang hanya muncul saat Offline, Syncing, atau ada antrean
  Widget _buildSubtleSyncBanner(BuildContext context, PosProvider pos) {
    final shouldShow =
        !pos.isOnline || pos.isSyncing || pos.pendingSyncCount > 0;
    if (!shouldShow) return const SizedBox.shrink();

    final bgColor = pos.isSyncing
        ? LyColors.warmCanvas
        : (!pos.isOnline ? LyColors.statusAmberBg : LyColors.dustyRoseSoft);
    final fgColor = pos.isSyncing
        ? LyColors.espresso
        : (!pos.isOnline ? LyColors.statusAmber : LyColors.espresso);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        border: const Border(bottom: BorderSide(color: LyColors.oakBorder)),
      ),
      child: Row(
        children: [
          if (pos.isSyncing)
            const SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: LyColors.champagneBrass,
              ),
            )
          else
            Icon(
              pos.isOnline
                  ? Icons.cloud_upload_outlined
                  : Icons.cloud_off_rounded,
              size: 15,
              color: fgColor,
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              pos.syncStatusLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: fgColor,
              ),
            ),
          ),
          if (!pos.isSyncing && pos.isOnline && pos.pendingSyncCount > 0)
            InkWell(
              onTap: () => pos.manualSync(forcePull: false),
              child: const Text(
                'Sinkronkan',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: LyColors.espresso,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final size = MediaQuery.of(context).size;
    final width = size.width;
    final height = size.height;
    final isLandscape = width > height;
    final isShortLandscape = isLandscape && height < 520;
    final isWideTablet = width >= 960 && height >= 500;
    final isMobile = width < 600 || isShortLandscape;
    final isNarrowPhone = width < 430;
    final sidebarWidth = width >= 1180 ? 252.0 : 224.0;
    final cartWidth = width >= 1180 ? 352.0 : 304.0;

    if (pos.isLoading) {
      return Scaffold(
        body: FlutedWoodBox(
          showBrassTrim: true,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 30),
              decoration: BoxDecoration(
                color: LyColors.alabaster.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: LyColors.champagneBrass.withValues(alpha: 0.6),
                ),
                boxShadow: [
                  BoxShadow(
                    color: LyColors.espresso.withValues(alpha: 0.08),
                    blurRadius: 24,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LyBrandLogo(
                    name: pos.settings.storeName,
                    tagline: pos.settings.tagline,
                    fontSize: 40,
                    centered: true,
                  ),
                  const SizedBox(height: 20),
                  const SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: LyColors.champagneBrass,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Memuat Data Lokal Butik...',
                    style: TextStyle(
                      fontSize: 12,
                      color: LyColors.espressoMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // AUTH GATE: Tampilkan Halaman Login bila belum ada sesi aktif
    if (!pos.isLoggedIn) {
      return const LoginScreen();
    }

    // TABLET LANDSCAPE & DESKTOP (>= 960px & >= 500px height): 3-Column POS / 2-Column Backoffice
    if (isWideTablet) {
      return Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              SidebarNav(width: sidebarWidth),
              Expanded(
                child: Column(
                  children: [
                    _buildSubtleSyncBanner(context, pos),
                    Expanded(child: _buildActiveScreen(pos.activeMenu)),
                  ],
                ),
              ),
              if (pos.activeMenu == AppMenu.pos) CartPanel(panelWidth: cartWidth),
            ],
          ),
        ),
      );
    }

    // TABLET PORTRAIT (600–1023px) & MOBILE (< 600px)
    return Scaffold(
      drawer: Drawer(
        width: isMobile ? 268 : 280,
        child: SafeArea(
          child: SidebarNav(
            onItemSelected: () => Navigator.of(context).pop(),
          ),
        ),
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // Fluted Light Oak Boutique Header Bar with Brushed Brass Plinth
                FlutedWoodBox(
                  showBrassTrim: true,
                  padding: EdgeInsets.symmetric(
                    horizontal: isMobile ? 10 : 16,
                    vertical: isShortLandscape ? 5 : (isMobile ? 9 : 11),
                  ),
                  child: Row(
                    children: [
                      Builder(
                        builder: (ctx) => Material(
                          color: LyColors.pureWhite.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(11),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(11),
                            onTap: () => Scaffold.of(ctx).openDrawer(),
                            child: Container(
                              width: isShortLandscape ? 34 : (isMobile ? 40 : 44),
                              height: isShortLandscape ? 34 : (isMobile ? 40 : 44),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: LyColors.champagneBrass
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Icon(
                                Icons.menu_rounded,
                                size: isShortLandscape ? 19 : 22,
                                color: LyColors.espresso,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            LyBrandLogo(
                              name: pos.settings.storeName,
                              fontSize: isShortLandscape
                                  ? 19
                                  : (isMobile ? 23 : 27),
                              logoBytes: pos.settings.logoBytes,
                              logoUrl: pos.settings.logoUrl,
                            ),
                            Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: pos.isOnline
                                        ? (pos.isSupabaseLive
                                            ? LyColors.statusGreen
                                            : LyColors.champagneBrass)
                                        : LyColors.statusAmber,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    pos.activeMenu == AppMenu.pos
                                        ? pos.floorSubtitle
                                        : _menuTitle(pos.activeMenu),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: LyColors.espressoMuted,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (isNarrowPhone && pos.canCheckAndUpdateStock)
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(40, 40),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => showDialog(
                            context: context,
                            builder: (_) => const StockMatrixModal(),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.grid_view_rounded,
                                  size: 15, color: LyColors.brassGlow),
                              SizedBox(width: 4),
                              Text('Stok', style: TextStyle(fontSize: 12)),
                            ],
                          ),
                        )
                      else if (!isNarrowPhone) ...[
                        if (pos.canCheckAndUpdateStock) ...[
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size(44, 42),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onPressed: () => showDialog(
                              context: context,
                              builder: (_) => const StockMatrixModal(),
                            ),
                            child: const Text('+ Stok'),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: LyColors.pureWhite.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: LyColors.champagneBrass
                                  .withValues(alpha: 0.55),
                            ),
                          ),
                          child: Text(
                            _menuTitle(pos.activeMenu),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                              color: LyColors.espresso,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                _buildSubtleSyncBanner(context, pos),

                Expanded(child: _buildActiveScreen(pos.activeMenu)),
              ],
            ),

            // Floating Deep Espresso Fluted Cart Bar (Portrait & Phone Landscape on POS Screen)
            if (pos.activeMenu == AppMenu.pos)
              Positioned(
                left: isMobile ? 12 : 18,
                right: isMobile ? 12 : 18,
                bottom: isShortLandscape ? 6 : (isMobile ? 10 : 14),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius:
                        BorderRadius.circular(isShortLandscape ? 16 : 20),
                    border: Border.all(
                      color: LyColors.champagneBrass.withValues(alpha: 0.65),
                      width: 1.2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: LyColors.espressoDark.withValues(alpha: 0.28),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    borderRadius:
                        BorderRadius.circular(isShortLandscape ? 15 : 19),
                    child: InkWell(
                      borderRadius:
                          BorderRadius.circular(isShortLandscape ? 15 : 19),
                      onTap: () => _openCartBottomSheet(context),
                      child: FlutedWoodBox(
                        dark: true,
                        borderRadius:
                            BorderRadius.circular(isShortLandscape ? 15 : 19),
                        padding: EdgeInsets.symmetric(
                          horizontal: isMobile ? 12 : 16,
                          vertical: isShortLandscape ? 7 : (isMobile ? 11 : 13),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: isShortLandscape ? 28 : (isMobile ? 34 : 38),
                              height: isShortLandscape ? 28 : (isMobile ? 34 : 38),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    LyColors.brassGlow,
                                    LyColors.champagneBrass,
                                  ],
                                ),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: LyColors.brassGlow
                                        .withValues(alpha: 0.35),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              child: Text(
                                '${pos.cartItemCount}',
                                style: const TextStyle(
                                  color: LyColors.espressoDark,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    pos.cartItemCount == 0
                                        ? 'Keranjang Kasir'
                                        : 'Lihat Keranjang (${pos.cartItemCount} pcs)',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: LyColors.alabaster,
                                      fontWeight: FontWeight.w700,
                                      fontSize: isMobile ? 13 : 14,
                                    ),
                                  ),
                                  Text(
                                    pos.selectedMember != null
                                        ? 'VIP: ${pos.selectedMember!.name}'
                                        : 'Ketuk untuk pilih member & bayar',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: LyColors.brassLight,
                                      fontSize: isMobile ? 10.5 : 11.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              LyFormat.rupiah(pos.grandTotal),
                              style: GoogleFonts.cormorantGaramond(
                                fontSize: isMobile ? 20 : 23,
                                fontWeight: FontWeight.w700,
                                color: LyColors.alabaster,
                                shadows: [
                                  Shadow(
                                    color: LyColors.brassGlow
                                        .withValues(alpha: 0.35),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.keyboard_arrow_up_rounded,
                              color: LyColors.brassGlow,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
