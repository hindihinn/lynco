import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../services/sync_service.dart';
import '../theme/app_theme.dart';
import 'fluted_wood_painter.dart';

class SidebarNav extends StatelessWidget {
  final VoidCallback? onItemSelected;
  final double width;

  const SidebarNav({
    super.key,
    this.onItemSelected,
    this.width = 252,
  });

  Color _dotColor(PosProvider pos) {
    if (pos.isSyncing) return LyColors.champagneBrass;
    if (!pos.isOnline) return LyColors.statusAmber;
    if (pos.syncStatus == SyncStatus.error) return LyColors.statusRed;
    return pos.isSupabaseLive ? LyColors.statusGreen : LyColors.champagneBrass;
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final dotColor = _dotColor(pos);
    final screenH = MediaQuery.of(context).size.height;
    final compactHeight = screenH < 640;

    return Container(
      width: width,
      decoration: const BoxDecoration(
        color: LyColors.alabaster,
        border: Border(right: BorderSide(color: LyColors.oakBorder)),
      ),
      child: Column(
        children: [
          // Brand Header with Fluted Light Oak & Brushed Brass Plinth
          FlutedWoodBox(
            showBrassTrim: true,
            padding: EdgeInsets.fromLTRB(
              16,
              compactHeight ? 12 : 20,
              16,
              compactHeight ? 10 : 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LyBrandLogo(
                  name: pos.settings.storeName,
                  tagline: pos.settings.tagline,
                  fontSize: compactHeight ? 26 : 32,
                  logoBytes: pos.settings.logoBytes,
                  logoUrl: pos.settings.logoUrl,
                ),
                SizedBox(height: compactHeight ? 8 : 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: LyColors.pureWhite.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: LyColors.champagneBrass.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      if (pos.isSyncing)
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: LyColors.champagneBrass,
                          ),
                        )
                      else
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: dotColor.withValues(alpha: 0.45),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              pos.floorSubtitle,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: LyColors.espresso,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              pos.syncStatusLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                color: LyColors.espressoMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      InkWell(
                        onTap: pos.isSyncing
                            ? null
                            : () => pos.manualSync(forcePull: false),
                        borderRadius: BorderRadius.circular(8),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.sync_rounded,
                            size: 16,
                            color: LyColors.espressoMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 5 Operational Groups / Role-Filtered Menus
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              children: [
                if (pos.canAccessMenu(AppMenu.pos) ||
                    pos.canAccessMenu(AppMenu.transactions)) ...[
                  _groupLabel('1. OPERASIONAL KASIR'),
                  if (pos.canAccessMenu(AppMenu.pos))
                    _navItem(
                      context,
                      pos,
                      menu: AppMenu.pos,
                      icon: Icons.point_of_sale_rounded,
                      label: 'Kasir POS',
                      badge:
                          pos.cartItemCount > 0 ? '${pos.cartItemCount}' : null,
                    ),
                  if (pos.canAccessMenu(AppMenu.transactions))
                    _navItem(
                      context,
                      pos,
                      menu: AppMenu.transactions,
                      icon: Icons.receipt_long_rounded,
                      label: 'Riwayat & Retur',
                    ),
                ],
                if (pos.canAccessMenu(AppMenu.catalog) ||
                    pos.canAccessMenu(AppMenu.stock) ||
                    pos.canAccessMenu(AppMenu.stockOpname)) ...[
                  _groupLabel('2. INVENTARIS & STOK'),
                  if (pos.canAccessMenu(AppMenu.catalog))
                    _navItem(
                      context,
                      pos,
                      menu: AppMenu.catalog,
                      icon: Icons.style_outlined,
                      label: 'Stock Barang (SKU)',
                    ),
                  if (pos.canAccessMenu(AppMenu.stock))
                    _navItem(
                      context,
                      pos,
                      menu: AppMenu.stock,
                      icon: Icons.add_box_outlined,
                      label: 'Penambahan Stock',
                      badge: pos.lowStockVariantCount > 0
                          ? '${pos.lowStockVariantCount}'
                          : null,
                      badgeAlert: true,
                    ),
                  if (pos.canAccessMenu(AppMenu.stockOpname))
                    _navItem(
                      context,
                      pos,
                      menu: AppMenu.stockOpname,
                      icon: Icons.fact_check_outlined,
                      label: 'Stock Opname',
                      badge: pos.stockOpnameAudits
                              .where((a) => !a.isApproved)
                              .isNotEmpty
                          ? '${pos.stockOpnameAudits.where((a) => !a.isApproved).length}'
                          : null,
                    ),
                ],
                if (pos.canAccessMenu(AppMenu.members) ||
                    pos.canAccessMenu(AppMenu.vouchers)) ...[
                  _groupLabel('3. PELANGGAN & PROMO'),
                  if (pos.canAccessMenu(AppMenu.members))
                    _navItem(
                      context,
                      pos,
                      menu: AppMenu.members,
                      icon: Icons.workspace_premium_outlined,
                      label: 'Member VIP',
                    ),
                  if (pos.canAccessMenu(AppMenu.vouchers))
                    _navItem(
                      context,
                      pos,
                      menu: AppMenu.vouchers,
                      icon: Icons.confirmation_num_outlined,
                      label: 'Promo & Voucher',
                    ),
                ],
                if (pos.canAccessMenu(AppMenu.finance) ||
                    pos.canAccessMenu(AppMenu.cashbook)) ...[
                  _groupLabel('4. KEUANGAN & TUTUP KASIR'),
                  if (pos.canAccessMenu(AppMenu.finance))
                    _navItem(
                      context,
                      pos,
                      menu: AppMenu.finance,
                      icon: Icons.analytics_outlined,
                      label: pos.canViewProfitLoss
                          ? 'Review Keuangan'
                          : 'Tutup Kasir Harian',
                    ),
                  if (pos.canAccessMenu(AppMenu.cashbook))
                    _navItem(
                      context,
                      pos,
                      menu: AppMenu.cashbook,
                      icon: Icons.account_balance_wallet_outlined,
                      label: 'Buku Kas & Beban',
                    ),
                ],
                if (pos.canAccessMenu(AppMenu.settings)) ...[
                  _groupLabel('5. MANAJEMEN & SISTEM'),
                  _navItem(
                    context,
                    pos,
                    menu: AppMenu.settings,
                    icon: Icons.tune_rounded,
                    label: 'Role, User & Toko',
                    badge: pos.pendingSyncCount > 0
                        ? '${pos.pendingSyncCount}'
                        : null,
                  ),
                ],
              ],
            ),
          ),

          // Active Logged-in Staff Footer + Role Badge + Logout
          Container(
            padding: const EdgeInsets.all(13),
            decoration: const BoxDecoration(
              color: LyColors.warmCanvas,
              border: Border(top: BorderSide(color: LyColors.oakBorder)),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: LyColors.espresso,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: LyColors.champagneBrass,
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    LyFormat.initials(pos.activeCashier),
                    style: const TextStyle(
                      color: LyColors.brassGlow,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              pos.activeCashier,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                                color: LyColors.espresso,
                              ),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: pos.currentRole == StaffRoles.admin
                                  ? LyColors.espresso
                                  : (pos.currentRole == StaffRoles.manager
                                      ? LyColors.lightOak
                                      : LyColors.dustyRoseSoft),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              pos.currentRole,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: pos.currentRole == StaffRoles.admin
                                    ? LyColors.brassGlow
                                    : LyColors.espresso,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 1),
                      Text(
                        '${pos.activeShift.split('(').first.trim()} • Aktif',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: LyColors.espressoMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Tooltip(
                  message: 'Keluar / Ganti Akun',
                  child: InkWell(
                    key: const Key('sidebar-logout-btn'),
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _confirmLogout(context, pos),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: LyColors.pureWhite,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: LyColors.oakBorder),
                      ),
                      child: const Icon(
                        Icons.logout_rounded,
                        size: 16,
                        color: LyColors.statusRed,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _groupLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 14, 8, 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          letterSpacing: 1.15,
          fontWeight: FontWeight.w700,
          color: LyColors.espressoMuted.withValues(alpha: 0.78),
        ),
      ),
    );
  }

  Widget _navItem(
    BuildContext context,
    PosProvider pos, {
    required AppMenu menu,
    required IconData icon,
    required String label,
    String? badge,
    bool badgeAlert = false,
  }) {
    final active = pos.activeMenu == menu;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: active ? LyColors.espresso : Colors.transparent,
        borderRadius: BorderRadius.circular(13),
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: () {
            pos.setMenu(menu);
            onItemSelected?.call();
          },
          child: Container(
            height: MediaQuery.of(context).size.height < 640 ? 39 : 44,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            decoration: active
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: LyColors.champagneBrass.withValues(alpha: 0.45),
                    ),
                  )
                : null,
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: active ? LyColors.brassGlow : LyColors.espressoMuted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active ? LyColors.alabaster : LyColors.espresso,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (badge != null)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: active
                          ? LyColors.champagneBrass
                          : (badgeAlert
                              ? LyColors.dustyRoseSoft
                              : LyColors.lightOak),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      badge,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: active
                            ? LyColors.espressoDark
                            : (badgeAlert
                                ? LyColors.statusRed
                                : LyColors.espresso),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _confirmLogout(BuildContext context, PosProvider pos) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LyColors.alabaster,
        title: const Text('Keluar / Ganti Akun?'),
        content: Text(
          'Anda sedang masuk sebagai ${pos.activeCashier} (${pos.currentRole}). Kembali ke halaman login untuk berganti shift atau akun?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: LyColors.statusRed),
            onPressed: () async {
              Navigator.pop(ctx);
              onItemSelected?.call();
              await pos.logout();
            },
            icon: const Icon(Icons.logout_rounded, size: 17),
            label: const Text('Keluar'),
          ),
        ],
      ),
    );
  }
}
