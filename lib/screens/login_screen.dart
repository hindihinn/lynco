import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/fluted_wood_painter.dart';

/// Halaman Login Butik Ly & Co. (Offline-First)
/// Login langsung menggunakan Username / Email dan Password untuk role Admin, Manager, & Kasir.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String selectedShift = 'Full Day (10.00 - 21.00)';
  final TextEditingController usernameCtrl = TextEditingController();
  final TextEditingController passwordCtrl = TextEditingController();
  bool obscurePassword = true;
  bool submitting = false;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    final pos = context.read<PosProvider>();
    selectedShift = pos.cachedLastLoginShift ?? pos.activeShift;
    if (pos.cachedLastLoginUsername != null &&
        pos.cachedLastLoginUsername!.isNotEmpty) {
      usernameCtrl.text = pos.cachedLastLoginUsername!;
    }
  }

  @override
  void dispose() {
    usernameCtrl.dispose();
    passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitLogin(PosProvider pos) async {
    if (submitting) return;
    setState(() {
      submitting = true;
      errorMessage = null;
    });

    final err = await pos.loginWithCredentials(
      usernameOrName: usernameCtrl.text,
      password: passwordCtrl.text,
      shift: selectedShift,
      saveToDeviceCache: true,
    );

    if (!mounted) return;
    if (err != null) {
      setState(() {
        errorMessage = err;
        submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final size = MediaQuery.of(context).size;
    final width = size.width;
    final height = size.height;
    final isWide = width >= 880 && height >= 460;
    final isMobile = width < 600 || height < 480;

    return Scaffold(
      body: FlutedWoodBox(
        showBrassTrim: true,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 16 : 28,
                vertical: isMobile ? 18 : 28,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: isWide ? 960 : 460),
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            flex: 5,
                            child: _buildShowcasePanel(pos),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            flex: 5,
                            child: _buildLoginCard(pos, isMobile),
                          ),
                        ],
                      )
                    : _buildLoginCard(
                        pos,
                        isMobile,
                        showCompactHeader: true,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildShowcasePanel(PosProvider pos) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: LyColors.espresso,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: LyColors.champagneBrass.withValues(alpha: 0.65),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: LyColors.espressoDark.withValues(alpha: 0.22),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: LyColors.espressoDark,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: LyColors.champagneBrass.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  pos.isOnline
                      ? Icons.cloud_done_outlined
                      : Icons.cloud_off_rounded,
                  size: 14,
                  color: LyColors.brassGlow,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    pos.isOnline
                        ? 'Online • Auto-Sync Supabase Aktif'
                        : 'Mode Offline-First • Login Lokal Siap',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: LyColors.brassGlow,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          LyBrandLogo(
            name: pos.settings.storeName,
            tagline: pos.settings.tagline,
            fontSize: 36,
            darkBackground: true,
            logoBytes: pos.settings.logoBytes,
            logoUrl: pos.settings.logoUrl,
          ),
          const SizedBox(height: 16),
          Text(
            'Sistem Kasir, Stok Multi-Lantai & Keuangan Butik',
            style: GoogleFonts.cormorantGaramond(
              fontSize: 23,
              fontWeight: FontWeight.w700,
              color: LyColors.alabaster,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            pos.settings.address,
            style: TextStyle(
              fontSize: 12.5,
              color: LyColors.lightOak.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(height: 22),
          Divider(
            color: LyColors.champagneBrass.withValues(alpha: 0.3),
            height: 1,
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Icon(Icons.auto_awesome_rounded,
                  size: 14, color: LyColors.brassGlow),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'KOLEKSI BEST SELLER',
                  style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 1.3,
                    fontWeight: FontWeight.w700,
                    color: LyColors.brassGlow,
                  ),
                ),
              ),
              Text(
                '${pos.settings.storeName} Highlight',
                style: TextStyle(
                  fontSize: 10.5,
                  color: LyColors.lightOak.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildBestSellerGallery(pos),
        ],
      ),
    );
  }

  Widget _buildBestSellerGallery(PosProvider pos) {
    final bestSellers =
        pos.products.where((p) => p.badge == 'Best Seller').toList();
    final showcaseItems =
        (bestSellers.isNotEmpty ? bestSellers : pos.products).take(3).toList();

    if (showcaseItems.isEmpty) {
      return Container(
        height: 156,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: LyColors.espressoDark,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: LyColors.champagneBrass.withValues(alpha: 0.35),
          ),
        ),
        child: Text(
          'Koleksi Best Seller ${pos.settings.storeName}',
          style: TextStyle(
            fontSize: 12,
            color: LyColors.lightOak.withValues(alpha: 0.8),
          ),
        ),
      );
    }

    return SizedBox(
      height: 182,
      child: Row(
        children: showcaseItems.asMap().entries.map((entry) {
          final idx = entry.key;
          final product = entry.value;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                  right: idx == showcaseItems.length - 1 ? 0 : 10),
              child: _bestSellerPhotoCard(product),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _bestSellerPhotoCard(Product p) {
    return Container(
      decoration: BoxDecoration(
        color: LyColors.espressoDark,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: LyColors.champagneBrass.withValues(alpha: 0.55),
          width: 1.1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (p.localImageBytes != null && p.localImageBytes!.isNotEmpty)
            Image.memory(p.localImageBytes!, fit: BoxFit.cover)
          else if (p.imageUrl != null && p.imageUrl!.trim().isNotEmpty)
            Image.network(
              p.imageUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _photoFallback(p),
            )
          else
            _photoFallback(p),

          // Subtle gradient scrim for legible boutique label
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    LyColors.espressoDark.withValues(alpha: 0.25),
                    LyColors.espressoDark.withValues(alpha: 0.92),
                  ],
                  stops: const [0.35, 0.65, 1.0],
                ),
              ),
            ),
          ),

          // Best Seller pill
          Positioned(
            top: 7,
            left: 7,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: LyColors.espressoDark.withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: LyColors.champagneBrass.withValues(alpha: 0.7),
                  width: 0.8,
                ),
              ),
              child: Text(
                p.category.toUpperCase(),
                style: const TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: LyColors.brassGlow,
                ),
              ),
            ),
          ),

          // Product name & price
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  p.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                    color: LyColors.alabaster,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  LyFormat.rupiah(p.price),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: LyColors.brassGlow,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _photoFallback(Product p) {
    final icon = switch (p.category) {
      'Bags' => Icons.shopping_bag_outlined,
      'Shoes' => Icons.hiking_rounded,
      _ => Icons.checkroom_rounded,
    };
    return Container(
      color: LyColors.espressoDark,
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: 32,
        color: LyColors.champagneBrass.withValues(alpha: 0.65),
      ),
    );
  }

  Widget _buildLoginCard(
    PosProvider pos,
    bool isMobile, {
    bool showCompactHeader = false,
  }) {
    return Container(
      padding: EdgeInsets.all(isMobile ? 20 : 28),
      decoration: BoxDecoration(
        color: LyColors.alabaster.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: LyColors.champagneBrass.withValues(alpha: 0.6),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: LyColors.espresso.withValues(alpha: 0.12),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showCompactHeader) ...[
            Center(
              child: LyBrandLogo(
                name: pos.settings.storeName,
                tagline: pos.settings.tagline,
                fontSize: isMobile ? 32 : 36,
                centered: true,
                logoBytes: pos.settings.logoBytes,
                logoUrl: pos.settings.logoUrl,
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: LyColors.warmCanvas,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: LyColors.oakBorder),
                ),
                child: Text(
                  pos.isOnline
                      ? 'Online • Supabase Tersinkron'
                      : 'Mode Offline-First • Siap Login Lokal',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: LyColors.espressoMuted,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
          ],

          Text(
            'Silahkan Login',
            style: GoogleFonts.cormorantGaramond(
              fontSize: isMobile ? 26 : 30,
              fontWeight: FontWeight.w700,
              color: LyColors.espresso,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Masukkan username dan password akun Anda untuk melanjutkan.',
            style: TextStyle(fontSize: 12.5, color: LyColors.espressoMuted),
          ),
          if (pos.cachedLastLoginUsername != null &&
              pos.cachedLastLoginUsername!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: LyColors.warmCanvas,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: LyColors.champagneBrass.withValues(alpha: 0.55),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.history_toggle_off_rounded,
                      size: 16, color: LyColors.champagneBrass),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Cache Terakhir: ${pos.cachedLastLoginName ?? pos.cachedLastLoginUsername} (${pos.cachedLastLoginRole ?? 'Staff'})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: LyColors.espresso,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () async {
                      await pos.clearLoginCache();
                      usernameCtrl.clear();
                      setState(() {});
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Text(
                        'Ganti',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: LyColors.statusRed,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),

          // Username Field
          TextField(
            key: const Key('login-username-field'),
            controller: usernameCtrl,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Username / Email',
              hintText: 'Contoh: username',
              prefixIcon: Icon(Icons.person_outline_rounded, size: 19),
            ),
          ),
          const SizedBox(height: 12),

          // Password Field
          TextField(
            key: const Key('login-password-field'),
            controller: passwordCtrl,
            obscureText: obscurePassword,
            keyboardType: TextInputType.visiblePassword,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submitLogin(pos),
            decoration: InputDecoration(
              labelText: 'Password',
              hintText: 'Masukkan password Anda',
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => obscurePassword = !obscurePassword),
                icon: Icon(
                  obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 19,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Shift Selector
          DropdownButtonFormField<String>(
            key: ValueKey('login-shift-$selectedShift'),
            initialValue: pos.shiftOptions.contains(selectedShift)
                ? selectedShift
                : pos.shiftOptions.first,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Shift Operasional',
              prefixIcon: Icon(Icons.schedule_rounded, size: 18),
            ),
            items: pos.shiftOptions
                .map((s) => DropdownMenuItem(
                      value: s,
                      child: Text(s, overflow: TextOverflow.ellipsis),
                    ))
                .toList(),
            onChanged: (v) {
              if (v != null) setState(() => selectedShift = v);
            },
          ),
          if (errorMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: LyColors.statusRedBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: LyColors.statusRed.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded,
                      size: 16, color: LyColors.statusRed),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      errorMessage!,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: LyColors.statusRed,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 18),

          ElevatedButton.icon(
            key: const Key('login-submit-btn'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: submitting ? null : () => _submitLogin(pos),
            icon: submitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: LyColors.alabaster,
                    ),
                  )
                : const Icon(Icons.login_rounded, size: 19),
            label: Text(submitting ? 'Memverifikasi...' : 'Masuk ke Sistem'),
          ),

          const SizedBox(height: 14),

          // Default credentials hint strip
        ],
      ),
    );
  }
}
