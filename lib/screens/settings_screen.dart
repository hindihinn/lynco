import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../config/supabase_config.dart';
import '../models/models.dart';
import '../providers/pos_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/fluted_wood_painter.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int activeTab = 0; // 0 = User & Role, 1 = Database & Storage, 2 = Identitas Toko
  String selectedMatrixRole = StaffRoles.kasir;

  late TextEditingController storeCtrl;
  late TextEditingController taglineCtrl;
  late TextEditingController addressCtrl;
  late TextEditingController igCtrl;
  late TextEditingController phoneCtrl;
  late TextEditingController csContactCtrl;
  late TextEditingController supervisorCtrl;
  late TextEditingController ownerCtrl;
  late TextEditingController floatCtrl;
  late TextEditingController pinCtrl;
  late TextEditingController footerCtrl;
  late TextEditingController wifiIpCtrl;
  late TextEditingController wifiPortCtrl;
  late TextEditingController btNameCtrl;
  late TextEditingController btMacCtrl;
  late String printerMode;
  late int printerPaperMm;
  late double taxRate;
  Uint8List? pickedLogoBytes;
  String? pickedLogoName;
  bool removeLogoFlag = false;

  Future<void> _pickStoreLogo(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final xfile = await picker.pickImage(
        source: source,
        maxWidth: 800,
        imageQuality: 90,
      );
      if (xfile == null) return;
      final bytes = await xfile.readAsBytes();
      setState(() {
        pickedLogoBytes = bytes;
        pickedLogoName = xfile.name;
        removeLogoFlag = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tidak dapat memilih logo: $e')),
        );
      }
    }
  }

  @override
  void initState() {
    super.initState();
    final pos = context.read<PosProvider>();
    final s = pos.settings;
    storeCtrl = TextEditingController(text: s.storeName);
    taglineCtrl = TextEditingController(text: s.tagline);
    addressCtrl = TextEditingController(text: s.address);
    igCtrl = TextEditingController(text: s.instagram);
    phoneCtrl = TextEditingController(text: s.phone);
    csContactCtrl = TextEditingController(text: s.csContact);
    supervisorCtrl = TextEditingController(text: pos.activeSupervisor);
    ownerCtrl = TextEditingController(text: s.ownerName);
    floatCtrl =
        TextEditingController(text: pos.openingCashFloat.round().toString());
    pinCtrl = TextEditingController(text: s.supervisorPin);
    footerCtrl = TextEditingController(text: s.receiptFooter);
    final pc = pos.printerConfig;
    wifiIpCtrl = TextEditingController(text: pc.wifiIp);
    wifiPortCtrl = TextEditingController(text: pc.wifiPort.toString());
    btNameCtrl = TextEditingController(text: pc.bluetoothName);
    btMacCtrl = TextEditingController(text: pc.bluetoothAddress);
    printerMode = pc.connectionType;
    printerPaperMm = pc.paperWidthMm;
    taxRate = s.taxRate;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<PosProvider>().refreshCapacityStats();
      }
    });
  }

  @override
  void dispose() {
    storeCtrl.dispose();
    taglineCtrl.dispose();
    addressCtrl.dispose();
    igCtrl.dispose();
    phoneCtrl.dispose();
    csContactCtrl.dispose();
    supervisorCtrl.dispose();
    ownerCtrl.dispose();
    floatCtrl.dispose();
    pinCtrl.dispose();
    footerCtrl.dispose();
    wifiIpCtrl.dispose();
    wifiPortCtrl.dispose();
    btNameCtrl.dispose();
    btMacCtrl.dispose();
    super.dispose();
  }

  // ===========================================================================
  // DIALOG TAMBAH / EDIT USER STAFF
  // ===========================================================================
  void _openStaffUserDialog(
    BuildContext context,
    PosProvider pos, {
    StaffUser? existing,
  }) {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final userCtrl = TextEditingController(text: existing?.username ?? '');
    final phoneInputCtrl = TextEditingController(text: existing?.phone ?? '');
    final passwordInputCtrl =
        TextEditingController(text: existing?.password ?? '');
    final userPinInputCtrl =
        TextEditingController(text: existing?.pinCode ?? '1234');
    bool obscureUserPassword = true;
    bool obscureUserPin = true;
    final assignableRoles = StaffRoles.all
        .where((r) => pos.canAssignRole(r))
        .toList();
    String role = existing?.normalizedRole ??
        (assignableRoles.contains(StaffRoles.kasir)
            ? StaffRoles.kasir
            : assignableRoles.first);
    if (!assignableRoles.contains(role) && assignableRoles.isNotEmpty) {
      role = assignableRoles.first;
    }
    String floor = existing?.floorAssignment ?? 'Lantai 1';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: LyColors.alabaster,
          title: Text(isEdit ? 'Edit User & Role' : 'Tambah User Staff Baru'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nama Lengkap',
                      hintText: 'Contoh: Nadya Clarissa',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: userCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email / Username Login',
                      hintText: 'Contoh: nadya@lyandco.id',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('user-role-$role'),
                          initialValue: role,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Role'),
                          items: assignableRoles
                              .map((r) => DropdownMenuItem(
                                    value: r,
                                    child: Text(r),
                                  ))
                              .toList(),
                          onChanged: (v) => setModalState(
                              () => role = v ?? StaffRoles.kasir),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('user-floor-$floor'),
                          initialValue: floor,
                          isExpanded: true,
                          decoration:
                              const InputDecoration(labelText: 'Penempatan'),
                          items: const [
                            DropdownMenuItem(
                                value: 'Lantai 1', child: Text('Lantai 1')),
                            DropdownMenuItem(
                                value: 'Lantai 2', child: Text('Lantai 2')),
                            DropdownMenuItem(
                                value: 'Semua Lantai',
                                child: Text('Semua Lantai')),
                          ],
                          onChanged: (v) =>
                              setModalState(() => floor = v ?? 'Lantai 1'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: passwordInputCtrl,
                          obscureText: obscureUserPassword,
                          keyboardType: TextInputType.visiblePassword,
                          decoration: InputDecoration(
                            labelText: 'Password Login',
                            hintText: 'Min. 4 karakter',
                            suffixIcon: IconButton(
                              onPressed: () => setModalState(
                                () =>
                                    obscureUserPassword = !obscureUserPassword,
                              ),
                              icon: Icon(
                                obscureUserPassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: phoneInputCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'No. WhatsApp',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: userPinInputCtrl,
                    obscureText: obscureUserPin,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'PIN Retur / Otorisasi User (4-6 digit)',
                      hintText: 'Dipakai untuk audit otorisasi Retur / Void',
                      suffixIcon: IconButton(
                        onPressed: () => setModalState(
                          () => obscureUserPin = !obscureUserPin,
                        ),
                        icon: Icon(
                          obscureUserPin
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: LyColors.warmCanvas,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: LyColors.oakBorder),
                    ),
                    child: Text(
                      'Hak Akses $role: ${StaffRoles.description(role)}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: LyColors.espressoMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () async {
                String? err;
                if (isEdit) {
                  err = await pos.updateStaffUser(
                    StaffUser(
                      id: existing.id,
                      name: nameCtrl.text.trim(),
                      username: userCtrl.text.trim().toLowerCase(),
                      role: role,
                      floorAssignment: floor,
                      password: passwordInputCtrl.text.trim(),
                      pinCode: userPinInputCtrl.text.trim().isEmpty
                          ? existing.pinCode
                          : userPinInputCtrl.text.trim(),
                      phone: phoneInputCtrl.text.trim(),
                      isActive: existing.isActive,
                      createdAt: existing.createdAt,
                    ),
                  );
                } else {
                  err = await pos.addStaffUser(
                    name: nameCtrl.text.trim(),
                    username: userCtrl.text.trim(),
                    role: role,
                    floorAssignment: floor,
                    password: passwordInputCtrl.text.trim(),
                    pinCode: userPinInputCtrl.text.trim().isEmpty
                        ? '1234'
                        : userPinInputCtrl.text.trim(),
                    phone: phoneInputCtrl.text.trim(),
                  );
                }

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
                          ? 'Data user "${nameCtrl.text.trim()}" diperbarui.'
                          : 'User "${nameCtrl.text.trim()}" ($role) berhasil ditambahkan.'),
                    ),
                  );
                }
              },
              child: Text(isEdit ? 'Simpan Perubahan' : 'Tambah User'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteUser(
    BuildContext context,
    PosProvider pos,
    StaffUser user,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: LyColors.alabaster,
        title: const Text('Hapus Akun User?'),
        content: Text(
          'Hapus user "${user.name}" (${user.role}) dari daftar staff Ly & Co.?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: LyColors.statusRed),
            onPressed: () async {
              final err = await pos.deleteStaffUser(user.id);
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(err ?? 'User "${user.name}" berhasil dihapus.'),
                  ),
                );
              }
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pos = context.watch<PosProvider>();
    final isMobile = MediaQuery.of(context).size.width < 600;

    final visibleTabs = <int>[
      if (pos.canManageUsers) 0,
      if (pos.canViewDbMonitoring) 1,
      if (pos.canManageStoreSettings) 2,
    ];
    final effectiveTab = visibleTabs.contains(activeTab)
        ? activeTab
        : (visibleTabs.isNotEmpty ? visibleTabs.first : 0);

    return ListView(
      padding: EdgeInsets.all(isMobile ? 14 : 20),
      children: [
        Text(
          'Manajemen Role, User & Monitoring Cloud',
          style: GoogleFonts.cormorantGaramond(
            fontSize: isMobile ? 24 : 28,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),

        // Boutique Role-Aware Tab Switcher
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: LyColors.warmCanvas,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: LyColors.oakBorder),
          ),
          child: Row(
            children: [
              if (pos.canManageUsers)
                _tabPill(
                  index: 0,
                  activeIndex: effectiveTab,
                  icon: Icons.admin_panel_settings_outlined,
                  label: isMobile ? 'User & Role' : 'User & Role',
                  onTap: () => setState(() => activeTab = 0),
                ),
              if (pos.canViewDbMonitoring)
                _tabPill(
                  index: 1,
                  activeIndex: effectiveTab,
                  icon: Icons.storage_rounded,
                  label: isMobile ? 'DB & Storage' : 'Database & Storage',
                  onTap: () {
                    setState(() => activeTab = 1);
                    pos.refreshCapacityStats();
                  },
                ),
              if (pos.canManageStoreSettings)
                _tabPill(
                  index: 2,
                  activeIndex: effectiveTab,
                  icon: Icons.storefront_outlined,
                  label: isMobile ? 'Toko' : 'Identitas & Toko',
                  onTap: () => setState(() => activeTab = 2),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (effectiveTab == 0)
          _buildUserManagementTab(context, pos, isMobile)
        else if (effectiveTab == 1)
          _buildDatabaseStorageTab(context, pos, isMobile)
        else
          _buildStoreIdentityTab(context, pos, isMobile),
      ],
    );
  }

  // ===========================================================================
  // TAB 0: MANAJEMEN USER, ROLE (ADMIN / MANAGER / KASIR) & SHIFT OPERASIONAL
  // ===========================================================================
  Widget _buildUserManagementTab(
    BuildContext context,
    PosProvider pos,
    bool isMobile,
  ) {
    final users = pos.staffUsers;
    final activeUsers = users.where((u) => u.isActive).length;
    final admins = users.where((u) => u.isAdmin && u.isActive).length;
    final managers = users.where((u) => u.isManager && u.isActive).length;
    final cashiers = users.where((u) => u.isKasir && u.isActive).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Active Shift Quick Card
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 14 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.schedule_rounded,
                        color: LyColors.champagneBrass, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Shift Aktif • Masuk sebagai ${pos.activeCashier} (${pos.currentRole})',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14.5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: pos.shiftOptions.map((sh) {
                    final active = pos.activeShift == sh;
                    return ChoiceChip(
                      label: Text(sh),
                      selected: active,
                      onSelected: (_) => pos.setShiftConfig(shift: sh),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // MANAJEMEN ROLE & MATRIKS HAK AKSES (ADMIN / MANAGER / KASIR)
        _buildRoleMatrixCard(context, pos, isMobile),
        const SizedBox(height: 16),

        // User Summary Strip + Add Button
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _statusChip('Total: ${users.length} User', LyColors.espresso,
                    LyColors.warmCanvas),
                _statusChip('Aktif: $activeUsers', LyColors.statusGreen,
                    LyColors.statusGreenBg),
                _statusChip('Admin: $admins', LyColors.brassGlow,
                    LyColors.espresso),
                _statusChip('Manager: $managers', LyColors.espresso,
                    LyColors.lightOak),
                _statusChip('Kasir: $cashiers', LyColors.espresso,
                    LyColors.dustyRoseSoft),
              ],
            ),
            if (pos.canManageUsers)
              ElevatedButton.icon(
                onPressed: () => _openStaffUserDialog(context, pos),
                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                label: Text(pos.isCurrentUserAdmin
                    ? 'Tambah User'
                    : 'Tambah Kasir'),
              ),
          ],
        ),
        const SizedBox(height: 14),

        // User Cards List
        ...users.map((u) {
          final isCurrentLogin = pos.currentUser?.id == u.id;
          final isCurrentShift = pos.activeCashier == u.name;
          final isAdmin = u.isAdmin;
          final isManager = u.isManager;
          final canEdit = pos.canEditStaffUser(u);
          final roleBg = isAdmin
              ? LyColors.espresso
              : (isManager ? LyColors.warmCanvas : LyColors.dustyRoseSoft);
          final roleFg = isAdmin ? LyColors.brassGlow : LyColors.espresso;

          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: EdgeInsets.all(isMobile ? 13 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: u.isActive
                              ? (isAdmin
                                  ? LyColors.espressoDark
                                  : LyColors.espresso)
                              : LyColors.lightOak,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isCurrentLogin
                                ? LyColors.statusGreen
                                : LyColors.champagneBrass,
                            width: isCurrentLogin ? 2 : 1.4,
                          ),
                        ),
                        child: Text(
                          LyFormat.initials(u.name),
                          style: TextStyle(
                            color: u.isActive
                                ? LyColors.brassGlow
                                : LyColors.espressoMuted,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  u.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: roleBg,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: LyColors.champagneBrass
                                          .withValues(alpha: 0.6),
                                    ),
                                  ),
                                  child: Text(
                                    u.normalizedRole,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: roleFg,
                                    ),
                                  ),
                                ),
                                if (isCurrentLogin)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2.5),
                                    decoration: BoxDecoration(
                                      color: LyColors.statusGreenBg,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Text(
                                      'Sedang Login',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: LyColors.statusGreen,
                                      ),
                                    ),
                                  )
                                else if (isCurrentShift)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 2.5),
                                    decoration: BoxDecoration(
                                      color: LyColors.warmCanvas,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Text(
                                      'Shift Aktif',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: LyColors.espresso,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${u.username} • ${u.floorAssignment}${u.phone.isNotEmpty ? ' • ${u.phone}' : ''}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: LyColors.espressoMuted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Password: ${'•' * u.password.length} • PIN Retur: ${u.pinCode.isNotEmpty ? '•' * u.pinCode.length : 'Belum diatur'} (${u.canAuthorizeSupervisor ? 'Bisa Otorisasi Retur/Void' : 'Kasir POS & Cek Stok'})',
                              style: const TextStyle(
                                fontSize: 11,
                                color: LyColors.champagneBrass,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: u.isActive,
                        onChanged: canEdit && !isCurrentLogin
                            ? (_) async {
                                final err =
                                    await pos.toggleStaffUserActive(u.id);
                                if (err != null && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(err)));
                                }
                              }
                            : null,
                      ),
                    ],
                  ),
                  const Divider(height: 18),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (u.isActive && !isCurrentShift)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(44, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () {
                            pos.setActiveCashier(u.name);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(
                                      'Shift kasir aktif beralih ke ${u.name}.')),
                            );
                          },
                          icon: const Icon(Icons.login_rounded, size: 15),
                          label: const Text('Pakai Shift',
                              style: TextStyle(fontSize: 12)),
                        ),
                      if (canEdit)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () =>
                              _openStaffUserDialog(context, pos, existing: u),
                          icon: const Icon(Icons.edit_outlined, size: 15),
                          label: const Text('Edit',
                              style: TextStyle(fontSize: 12)),
                        ),
                      if (canEdit && !isCurrentLogin)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () => _confirmDeleteUser(context, pos, u),
                          icon: const Icon(Icons.delete_outline_rounded,
                              size: 15, color: LyColors.statusRed),
                          label: const Text(
                            'Hapus',
                            style: TextStyle(
                                fontSize: 12, color: LyColors.statusRed),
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

  Widget _buildRoleMatrixCard(
    BuildContext context,
    PosProvider pos,
    bool isMobile,
  ) {
    final cfg = pos.permissionsForRole(selectedMatrixRole);
    final isAdminViewer = pos.isCurrentUserAdmin;
    final canEditThisRole =
        isAdminViewer && selectedMatrixRole != StaffRoles.admin;

    final permItems = <({
      String title,
      String subtitle,
      bool value,
      void Function(RolePermissionConfig c, bool v) setter,
    })>[
      (
        title: 'Kasir POS & Riwayat Transaksi',
        subtitle: 'Checkout, hold fitting room & lihat histori struk',
        value: cfg.canPos,
        setter: (c, v) => c.canPos = v,
      ),
      (
        title: 'Cek, Opname & Mutasi Stok Baju/Tas/Sepatu',
        subtitle: 'Memastikan stok fisik rak, restock matriks & transfer lantai',
        value: cfg.canCheckStock,
        setter: (c, v) => c.canCheckStock = v,
      ),
      (
        title: 'Lihat Katalog & Cetak Hangtag',
        subtitle: 'Melihat produk & preview label harga/hangtag butik',
        value: cfg.canViewCatalog,
        setter: (c, v) => c.canViewCatalog = v,
      ),
      (
        title: 'Kelola Master Produk, HPP & Margin',
        subtitle: 'Menambah produk baru & melihat harga modal (HPP)',
        value: cfg.canManageProducts,
        setter: (c, v) => c.canManageProducts = v,
      ),
      (
        title: 'Kelola Member VIP',
        subtitle: 'Mendaftarkan pelanggan baru & lihat poin loyalty',
        value: cfg.canManageMembers,
        setter: (c, v) => c.canManageMembers = v,
      ),
      (
        title: 'Kelola Promo & Voucher',
        subtitle: 'Membuat, mengaktifkan & menonaktifkan kode voucher',
        value: cfg.canManageVouchers,
        setter: (c, v) => c.canManageVouchers = v,
      ),
      (
        title: 'Buku Kas & Pengeluaran Petty Cash',
        subtitle: 'Mencatat kas keluar operasional harian laci kasir',
        value: cfg.canManageCashbook,
        setter: (c, v) => c.canManageCashbook = v,
      ),
      (
        title: 'Laporan Tutup Kasir Harian & Opname Laci',
        subtitle: 'Rekonsiliasi pecahan uang & ekspor laporan harian',
        value: cfg.canDailyClosing,
        setter: (c, v) => c.canDailyClosing = v,
      ),
      (
        title: 'Laporan Laba Rugi (P&L Bulanan)',
        subtitle: 'Melihat HPP, laba kotor & laba bersih butik',
        value: cfg.canViewProfitLoss,
        setter: (c, v) => c.canViewProfitLoss = v,
      ),
      (
        title: 'Otorisasi PIN Retur / Void',
        subtitle: 'Menyetujui pembatalan atau retur barang pelanggan',
        value: cfg.canAuthorizeReturVoid,
        setter: (c, v) => c.canAuthorizeReturVoid = v,
      ),
      (
        title: 'Monitoring Database & Storage Supabase',
        subtitle: 'Melihat kapasitas PostgreSQL, Storage & sinkronisasi',
        value: cfg.canViewDbMonitoring,
        setter: (c, v) => c.canViewDbMonitoring = v,
      ),
      (
        title: 'Manajemen User Staff',
        subtitle: 'Menambah / mengubah akun staff sesuai hirarki role',
        value: cfg.canManageUsers,
        setter: (c, v) => c.canManageUsers = v,
      ),
      (
        title: 'Pengaturan Identitas, Logo & PIN Toko',
        subtitle: 'Mengubah nama toko, logo, PPN & PIN master',
        value: cfg.canManageStoreSettings,
        setter: (c, v) => c.canManageStoreSettings = v,
      ),
    ];

    return Card(
      child: Padding(
        padding: EdgeInsets.all(isMobile ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.shield_outlined,
                    color: LyColors.champagneBrass, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Manajemen Role & Hak Akses',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                    ),
                  ),
                ),
                if (isAdminViewer)
                  TextButton.icon(
                    onPressed: () async {
                      await pos.resetRolePermissionsToDefault();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                                'Hak akses seluruh role dikembalikan ke pengaturan standar.'),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.restart_alt_rounded, size: 16),
                    label: Text(isMobile ? 'Reset' : 'Reset Default'),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              isAdminViewer
                  ? 'Pilih role (Admin, Manager, Kasir) untuk meninjau atau menyesuaikan izin modul secara langsung.'
                  : 'Tampilan hak akses tiap role (hanya Admin yang dapat mengubah matriks izin).',
              style: const TextStyle(
                fontSize: 12,
                color: LyColors.espressoMuted,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: StaffRoles.all.map((r) {
                final active = selectedMatrixRole == r;
                final count = pos.staffUsers
                    .where((u) => u.normalizedRole == r && u.isActive)
                    .length;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                        right: r == StaffRoles.all.last ? 0 : 6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () => setState(() => selectedMatrixRole = r),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 9),
                        decoration: BoxDecoration(
                          color: active
                              ? LyColors.espresso
                              : LyColors.warmCanvas,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: active
                                ? LyColors.champagneBrass
                                : LyColors.oakBorder,
                          ),
                        ),
                        child: Column(
                          children: [
                            Text(
                              r,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: active
                                    ? LyColors.brassGlow
                                    : LyColors.espresso,
                              ),
                            ),
                            Text(
                              '$count aktif',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: active
                                    ? LyColors.lightOak
                                    : LyColors.espressoMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: LyColors.warmCanvas,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: LyColors.oakBorder),
              ),
              child: Text(
                StaffRoles.description(selectedMatrixRole),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: LyColors.espresso,
                ),
              ),
            ),
            const SizedBox(height: 8),
            ...permItems.map((item) => Container(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: LyColors.oakBorder, width: 0.6),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: LyColors.espresso,
                              ),
                            ),
                            Text(
                              item.subtitle,
                              style: const TextStyle(
                                fontSize: 11,
                                color: LyColors.espressoMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: item.value,
                        onChanged: canEditThisRole
                            ? (v) => pos.updateRolePermission(
                                  selectedMatrixRole,
                                  (c) => item.setter(c, v),
                                )
                            : null,
                      ),
                    ],
                  ),
                )),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // TAB 1: MONITORING KAPASITAS DATABASE SUPABASE, STORAGE & OFFLINE SYNC
  // ===========================================================================
  Widget _buildDatabaseStorageTab(
    BuildContext context,
    PosProvider pos,
    bool isMobile,
  ) {
    final dbStats = pos.dbUsageStats;
    final stStats = pos.storageStats;
    final dfSync = DateFormat('dd MMM yyyy, HH:mm:ss');

    // Storage limit default Supabase Free Tier = 1.000 MB (1 GB)
    const double storageLimitMB = 1000.0;
    final storageRatio = (stStats.totalMB / storageLimitMB).clamp(0.0, 1.0);
    final storagePercent = storageRatio * 100;
    final avgPhotoKB = stStats.fileCount > 0
        ? (stStats.totalBytes / stStats.fileCount) / 1024
        : 0.0;
    final remainingStorageMB =
        (storageLimitMB - stStats.totalMB).clamp(0.0, storageLimitMB);
    final estRemainingPhotos =
        (remainingStorageMB * 1024 / (avgPhotoKB > 50 ? avgPhotoKB : 350)).floor();

    Color capacityColor(double pct) {
      if (pct >= 90) return LyColors.statusRed;
      if (pct >= 70) return LyColors.statusAmber;
      return LyColors.statusGreen;
    }

    Color capacityBg(double pct) {
      if (pct >= 90) return LyColors.statusRedBg;
      if (pct >= 70) return LyColors.statusAmberBg;
      return LyColors.statusGreenBg;
    }

    String capacityStatusText(double pct) {
      if (pct >= 90) return 'Kritis (≥90%) — Segera upgrade paket atau arsipkan data';
      if (pct >= 70) return 'Perhatian (≥70%) — Pantau pertumbuhan kapasitas';
      return 'Kapasitas Aman — Ruang penyimpanan masih sangat lega';
    }

    final dbColor = capacityColor(dbStats.usagePercent);
    final stColor = capacityColor(storagePercent);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Header Banner (Fluted Deep Espresso Monitoring Overview)
        FlutedWoodBox(
          dark: true,
          showBrassTrim: true,
          borderRadius: BorderRadius.circular(20),
          padding: EdgeInsets.all(isMobile ? 14 : 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.monitor_heart_outlined,
                      color: LyColors.brassGlow, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Monitoring Kapasitas Supabase Cloud',
                      style: GoogleFonts.cormorantGaramond(
                        fontSize: isMobile ? 21 : 24,
                        fontWeight: FontWeight.w700,
                        color: LyColors.alabaster,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: pos.isRefreshingCapacity
                        ? null
                        : () => pos.refreshCapacityStats(),
                    icon: pos.isRefreshingCapacity
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: LyColors.brassGlow,
                            ),
                          )
                        : const Icon(Icons.refresh_rounded,
                            color: LyColors.brassGlow),
                  ),
                ],
              ),
              Text(
                'Endpoint: ${SupabaseConfig.normalizedUrl}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: LyColors.brassLight,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _darkPill(
                    pos.isOnline ? 'Koneksi: Online' : 'Koneksi: Offline',
                    pos.isOnline ? LyColors.statusGreenBg : LyColors.statusAmberBg,
                    pos.isOnline ? LyColors.statusGreen : LyColors.statusAmber,
                  ),
                  _darkPill(
                    dbStats.isLiveRemoteRpc
                        ? 'Sumber: Live PostgreSQL RPC'
                        : 'Sumber: Estimasi Lokal',
                    LyColors.pureWhite.withValues(alpha: 0.14),
                    LyColors.brassGlow,
                  ),
                  _darkPill(
                    'Antrean Sync: ${pos.pendingSyncCount} data',
                    LyColors.pureWhite.withValues(alpha: 0.14),
                    LyColors.alabaster,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 1. KARTU KAPASITAS DATABASE POSTGRESQL SUPABASE
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.dns_outlined,
                        color: LyColors.espresso, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Penyimpanan Database PostgreSQL',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: capacityBg(dbStats.usagePercent),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${dbStats.usagePercent.toStringAsFixed(2)}%',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: dbColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${dbStats.totalMB.toStringAsFixed(2)} MB',
                      style: GoogleFonts.cormorantGaramond(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        height: 1.0,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Text(
                        'terpakai dari ${dbStats.limitMB.toStringAsFixed(0)} MB (Kuota Free Tier)',
                        style: const TextStyle(
                          fontSize: 12,
                          color: LyColors.espressoMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: dbStats.usageRatio.clamp(0.01, 1.0),
                    minHeight: 12,
                    backgroundColor: LyColors.warmCanvas,
                    color: dbColor,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: capacityBg(dbStats.usagePercent),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    capacityStatusText(dbStats.usagePercent),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: dbColor,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _statusChip('Total Baris: ${dbStats.totalRows} record',
                        LyColors.espresso, LyColors.alabaster),
                    _statusChip('Tabel Aktif: ${dbStats.tables.length}',
                        LyColors.espresso, LyColors.alabaster),
                    _statusChip(
                        'Cache SQLite Lokal: ${dbStats.localMB.toStringAsFixed(2)} MB',
                        LyColors.espressoMuted,
                        LyColors.warmCanvas),
                  ],
                ),
                if (!dbStats.isLiveRemoteRpc) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'Tips: Jalankan fungsi RPC `get_database_storage_stats()` di supabase/schema.sql agar ukuran byte PostgreSQL dibaca langsung dari server Supabase.',
                    style: TextStyle(
                      fontSize: 11,
                      color: LyColors.espressoMuted,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                const Divider(height: 22),
                const Text(
                  'Rincian Kapasitas & Jumlah Baris per Tabel',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const SizedBox(height: 8),
                ...dbStats.tables.map((t) {
                  final maxTableBytes = dbStats.tables
                      .fold<int>(1, (m, x) => x.bytes > m ? x.bytes : m);
                  final relRatio = (t.bytes / maxTableBytes).clamp(0.05, 1.0);
                  final sizeText = t.sizeMB >= 1.0
                      ? '${t.sizeMB.toStringAsFixed(2)} MB'
                      : '${t.sizeKB.toStringAsFixed(1)} KB';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${t.label} (${t.tableName})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${t.rowCount} baris • $sizeText',
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: LyColors.espressoMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: LinearProgressIndicator(
                            value: relRatio,
                            minHeight: 6,
                            backgroundColor: LyColors.warmCanvas,
                            color: LyColors.champagneBrass,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 2. KARTU KAPASITAS SUPABASE STORAGE (BUCKET FOTO PRODUK)
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.photo_library_outlined,
                        color: LyColors.champagneBrass, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Supabase Storage (${SupabaseConfig.productImagesBucket})',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: capacityBg(storagePercent),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${storagePercent.toStringAsFixed(2)}%',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: stColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${stStats.totalMB.toStringAsFixed(2)} MB',
                      style: GoogleFonts.cormorantGaramond(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        height: 1.0,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 3),
                      child: Text(
                        'terpakai dari 1.000 MB (Kuota Free Tier)',
                        style: TextStyle(
                          fontSize: 12,
                          color: LyColors.espressoMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: storageRatio.clamp(0.01, 1.0),
                    minHeight: 12,
                    backgroundColor: LyColors.warmCanvas,
                    color: stColor,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _statusChip('File Tersimpan: ${stStats.fileCount} foto',
                        LyColors.espresso, LyColors.alabaster),
                    _statusChip(
                        'Rata-rata: ${avgPhotoKB.toStringAsFixed(0)} KB / foto',
                        LyColors.espressoMuted,
                        LyColors.warmCanvas),
                    _statusChip(
                        'Estimasi Sisa: ±$estRemainingPhotos foto',
                        LyColors.statusGreen,
                        LyColors.statusGreenBg),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // 3. KARTU KONTROL SINKRONISASI OFFLINE-FIRST
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.sync_rounded, color: LyColors.espresso, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Kontrol Sinkronisasi Offline-First & Auto-Sync',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  pos.lastSyncedAt != null
                      ? 'Terakhir disinkronkan: ${dfSync.format(pos.lastSyncedAt!.toLocal())}'
                      : 'Belum ada sinkronisasi cloud pada sesi ini.',
                  style: const TextStyle(
                      fontSize: 12, color: LyColors.espressoMuted),
                ),
                if (pos.syncError != null && pos.syncError!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: LyColors.statusRedBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Info Sync Terakhir: ${pos.syncError}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: LyColors.statusRed,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: pos.isSyncing
                          ? null
                          : () async {
                              final res =
                                  await pos.manualSync(forcePull: false);
                              if (context.mounted) {
                                final msg = res.error != null
                                    ? res.error!
                                    : (res.skippedPullUpToDate
                                        ? 'Sync selesai: ${res.pushedCount} dikirim, cache lokal sudah up-to-date.'
                                        : 'Sync selesai: ${res.pushedCount} dikirim, ${res.pulledCount} diperbarui.');
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text(msg)));
                              }
                            },
                      icon: const Icon(Icons.sync_rounded, size: 17),
                      label: Text(pos.isSyncing
                          ? 'Menyinkronkan...'
                          : 'Manual Sync (Smart)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: pos.isSyncing
                          ? null
                          : () async {
                              final res = await pos.manualSync(forcePull: true);
                              if (context.mounted) {
                                final msg = res.error ??
                                    'Tarik penuh selesai: ${res.pushedCount} dikirim, ${res.pulledCount} data ditarik.';
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text(msg)));
                              }
                            },
                      icon: const Icon(Icons.cloud_download_outlined, size: 17),
                      label: const Text('Tarik Penuh dari Server'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // TAB 2: IDENTITAS BUTIK, LAPORAN KASIR & STRUK
  // ===========================================================================
  Widget _buildStoreIdentityTab(
    BuildContext context,
    PosProvider pos,
    bool isMobile,
  ) {
    final activeLogoBytes =
        removeLogoFlag ? null : (pickedLogoBytes ?? pos.settings.logoBytes);
    final activeLogoUrl = removeLogoFlag ? null : pos.settings.logoUrl;
    final hasAnyLogo = (activeLogoBytes != null && activeLogoBytes.isNotEmpty) ||
        (activeLogoUrl != null && activeLogoUrl.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Identitas Butik, Laporan Kasir & Struk',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
            const SizedBox(height: 12),

            // Upload Logo Toko Section
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: LyColors.alabaster,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: LyColors.champagneBrass.withValues(alpha: 0.55),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: isMobile ? 72 : 84,
                    height: isMobile ? 72 : 84,
                    decoration: BoxDecoration(
                      color: LyColors.pureWhite,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: LyColors.champagneBrass,
                        width: 1.5,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: activeLogoBytes != null && activeLogoBytes.isNotEmpty
                        ? Image.memory(activeLogoBytes, fit: BoxFit.cover)
                        : (activeLogoUrl != null && activeLogoUrl.isNotEmpty
                            ? Image.network(
                                activeLogoUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => const Icon(
                                  Icons.storefront_rounded,
                                  color: LyColors.champagneBrass,
                                  size: 32,
                                ),
                              )
                            : const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.add_photo_alternate_outlined,
                                      color: LyColors.champagneBrass, size: 26),
                                  SizedBox(height: 3),
                                  Text(
                                    'Logo Toko',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: LyColors.espressoMuted,
                                    ),
                                  ),
                                ],
                              )),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Logo Butik (Struk, Hangtag & Laporan PDF)',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          pickedLogoName ??
                              (hasAnyLogo
                                  ? 'Logo aktif tersimpan & siap tampil di laporan PDF.'
                                  : 'Unggah logo format PNG/JPG untuk kop laporan & struk.'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: LyColors.espressoMuted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(40, 34),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              onPressed: () =>
                                  _pickStoreLogo(ImageSource.gallery),
                              icon: const Icon(Icons.photo_library_outlined,
                                  size: 15),
                              label: const Text('Galeri',
                                  style: TextStyle(fontSize: 12)),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(40, 34),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                              ),
                              onPressed: () =>
                                  _pickStoreLogo(ImageSource.camera),
                              icon:
                                  const Icon(Icons.camera_alt_outlined, size: 15),
                              label: const Text('Kamera',
                                  style: TextStyle(fontSize: 12)),
                            ),
                            if (hasAnyLogo)
                              TextButton(
                                onPressed: () => setState(() {
                                  pickedLogoBytes = null;
                                  pickedLogoName = null;
                                  removeLogoFlag = true;
                                }),
                                child: const Text(
                                  'Hapus',
                                  style: TextStyle(
                                      fontSize: 12, color: LyColors.statusRed),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: storeCtrl,
              decoration: const InputDecoration(labelText: 'Nama Butik'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: taglineCtrl,
              decoration: const InputDecoration(labelText: 'Tagline Butik'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: addressCtrl,
              decoration: const InputDecoration(labelText: 'Alamat Toko'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: igCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Instagram Toko'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration:
                        const InputDecoration(labelText: 'Telepon Toko'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: csContactCtrl,
              decoration: const InputDecoration(
                labelText: 'Kontak Toko / CS pada Struk Pembelian',
                hintText: 'Contoh: WA CS: 0812-8800-2026',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: supervisorCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Supervisor Default'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: ownerCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Nama Owner / Finance'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: floatCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Modal Awal Kas Default / Float Laci (Rp)',
                prefixText: 'Rp ',
              ),
            ),
            const SizedBox(height: 10),
            if (isMobile) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Aktifkan PPN 11%'),
                value: taxRate > 0,
                onChanged: (v) => setState(() => taxRate = v ? 11.0 : 0.0),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'PIN Master Supervisor'),
              ),
            ] else
              Row(
                children: [
                  Expanded(
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Aktifkan PPN 11%'),
                      value: taxRate > 0,
                      onChanged: (v) =>
                          setState(() => taxRate = v ? 11.0 : 0.0),
                    ),
                  ),
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 180,
                    child: TextField(
                      controller: pinCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'PIN Master Supervisor'),
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 10),
            TextField(
              controller: footerCtrl,
              maxLines: 2,
              decoration:
                  const InputDecoration(labelText: 'Catatan Kaki Struk'),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: isMobile ? double.infinity : null,
              child: ElevatedButton.icon(
                onPressed: () async {
                  final floatVal = double.tryParse(
                        floatCtrl.text.replaceAll(RegExp(r'[^0-9.]'), ''),
                      ) ??
                      1000000;
                  await pos.updateSettings(
                    StoreSettings(
                      storeName: storeCtrl.text.trim().isEmpty
                          ? 'Ly & Co.'
                          : storeCtrl.text.trim(),
                      tagline: taglineCtrl.text.trim().isEmpty
                          ? 'FASHION • BAGS • SHOES'
                          : taglineCtrl.text.trim(),
                      address: addressCtrl.text.trim(),
                      instagram: igCtrl.text.trim().isEmpty
                          ? '@lyandco.official'
                          : igCtrl.text.trim(),
                      phone: phoneCtrl.text.trim(),
                      csContact: csContactCtrl.text.trim().isEmpty
                          ? 'WA CS: ${phoneCtrl.text.trim()}'
                          : csContactCtrl.text.trim(),
                      taxRate: taxRate,
                      supervisorPin: pinCtrl.text.trim().isEmpty
                          ? '1234'
                          : pinCtrl.text.trim(),
                      defaultSupervisor: supervisorCtrl.text.trim().isEmpty
                          ? 'Dewi Lestari'
                          : supervisorCtrl.text.trim(),
                      ownerName: ownerCtrl.text.trim().isEmpty
                          ? 'Owner Ly & Co. Boutique'
                          : ownerCtrl.text.trim(),
                      defaultOpeningFloat: floatVal,
                      receiptFooter: footerCtrl.text.trim(),
                      logoUrl: removeLogoFlag ? null : pos.settings.logoUrl,
                      logoBytes: removeLogoFlag
                          ? null
                          : (pickedLogoBytes ?? pos.settings.logoBytes),
                    ),
                    newLogoBytes: pickedLogoBytes,
                    newLogoFileName: pickedLogoName,
                    removeLogo: removeLogoFlag,
                  );
                  setState(() {
                    pickedLogoBytes = null;
                    pickedLogoName = null;
                    removeLogoFlag = false;
                  });
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Pengaturan & logo toko tersimpan.')),
                    );
                  }
                },
                icon: const Icon(Icons.save_outlined, size: 18),
                label: const Text('Simpan Pengaturan'),
              ),
            ),
          ],
        ),
      ),
    ),
        const SizedBox(height: 14),
        // Default Printer Configuration Card (BT & Wi-Fi)
        Card(
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 14 : 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.print_rounded,
                        size: 20, color: LyColors.champagneBrass),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Konfigurasi Printer Struk & Hangtag (BT / Wi-Fi)',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Dipakai sebagai koneksi default saat mencetak Struk Pembelian & Hangtag Produk.',
                  style:
                      TextStyle(fontSize: 12, color: LyColors.espressoMuted),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Wi-Fi Thermal (IP)'),
                      selected: printerMode == 'wifi',
                      onSelected: (_) =>
                          setState(() => printerMode = 'wifi'),
                    ),
                    ChoiceChip(
                      label: const Text('Bluetooth (BT)'),
                      selected: printerMode == 'bluetooth',
                      onSelected: (_) =>
                          setState(() => printerMode = 'bluetooth'),
                    ),
                    ChoiceChip(
                      label: const Text('Kertas 58mm'),
                      selected: printerPaperMm == 58,
                      onSelected: (_) => setState(() => printerPaperMm = 58),
                    ),
                    ChoiceChip(
                      label: const Text('Kertas 80mm'),
                      selected: printerPaperMm == 80,
                      onSelected: (_) => setState(() => printerPaperMm = 80),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: wifiIpCtrl,
                        decoration: const InputDecoration(
                          labelText: 'IP Printer Wi-Fi',
                          hintText: '192.168.1.100',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: wifiPortCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Port TCP',
                          hintText: '9100',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: btNameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nama Printer Bluetooth',
                          hintText: 'LyCo-Thermal-BT',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: btMacCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Alamat MAC BT (Opsional)',
                          hintText: '00:11:22:33:44:55',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: isMobile ? double.infinity : null,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      await pos.updatePrinterConfig(
                        PrinterConfig(
                          connectionType: printerMode,
                          wifiIp: wifiIpCtrl.text.trim().isEmpty
                              ? '192.168.1.100'
                              : wifiIpCtrl.text.trim(),
                          wifiPort:
                              int.tryParse(wifiPortCtrl.text.trim()) ?? 9100,
                          bluetoothName: btNameCtrl.text.trim().isEmpty
                              ? 'LyCo-Thermal-BT'
                              : btNameCtrl.text.trim(),
                          bluetoothAddress: btMacCtrl.text.trim(),
                          paperWidthMm: printerPaperMm,
                        ),
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Konfigurasi Printer ($printerMode • ${printerPaperMm}mm) disimpan.',
                            ),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.print_rounded, size: 17),
                    label: const Text('Simpan Konfigurasi Printer'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _tabPill({
    required int index,
    required int activeIndex,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final active = activeIndex == index;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            color: active ? LyColors.espresso : Colors.transparent,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: active ? LyColors.brassGlow : LyColors.espressoMuted,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: active ? LyColors.alabaster : LyColors.espressoMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statusChip(String label, Color fg, Color bg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  Widget _darkPill(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
