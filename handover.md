# Handover Dokumentasi Teknis — Ly & Co. Boutique POS

Dokumen serah terima (*handover*) untuk aplikasi **Ly & Co. Boutique POS** (`FASHION • BAGS • SHOES`), sistem kasir multi-lantai (*Lantai 1 & Lantai 2*) berbasis **Flutter + Supabase** dengan arsitektur **Offline-First (SQLite + Auto-Sync)**.

---

## 1. Ringkasan Proyek & Tech Stack

| Komponen | Detail |
| :--- | :--- |
| **Nama Aplikasi** | Ly & Co. Boutique POS (`ly_and_co_pos`) |
| **Repository GitHub** | `https://github.com/hindihinn/lynco` (branch `main`) |
| **Framework & Bahasa** | Flutter (Dart SDK `>=3.4.0 <4.0.0`) |
| **State Management** | `provider` (`PosProvider`) |
| **Database Lokal (Offline)** | `sqflite` (Android/iOS) + `sqflite_common_ffi` (Windows/Linux/macOS) + `shared_preferences` (lintas platform & Web `localStorage`) |
| **Backend & Cloud Storage** | `supabase_flutter` (PostgreSQL + Bucket `product-images` + RPC `get_database_storage_stats`) |
| **Deteksi Jaringan** | `connectivity_plus` (`ConnectivityService`) |
| **Ekspor Laporan** | `excel` (`.xlsx`), `pdf` + `printing` (`.pdf`), `share_plus` |
| **Cetak Struk & Hangtag** | ESC/POS Raw TCP Socket (Wi-Fi port `9100`) & Thermal/Hangtag PDF 58mm/80mm (Bluetooth / System Print) |
| **Desain UI** | Tema butik *Warm Alabaster*, *Fluted Light Oak*, *Deep Espresso*, *Champagne Brass*, & *Dusty Rose* (responsif Mobile Portrait/Landscape & Tablet Portrait/Landscape) |

---

## 2. Struktur Direktori Utama

```text
lynco/
├── lib/
│   ├── main.dart                          # Entry point & inisialisasi Supabase
│   ├── config/
│   │   └── supabase_config.dart           # URL proyek, Publishable Key, nama bucket storage
│   ├── models/
│   │   └── models.dart                    # Seluruh model data (Product, Variant, Transaction, Split, Member, Voucher, StaffUser, RestockReceipt, DefectReturn, StockOpnameAudit, FloorTransferRecord, RestockOrderRecord, CatalogSearchMode, PrinterConfig, dll.)
│   ├── providers/
│   │   └── pos_provider.dart              # State utama aplikasi, RBAC, Offline-First write/read, auto-login cache sesi, PO Restock & Transfer Lantai
│   ├── services/
│   │   ├── local_database_service.dart    # SQLite v6 (15 tabel + sync_queue + sync_meta + SharedPreferences mirror)
│   │   ├── connectivity_service.dart      # Pemantau status online/offline real-time
│   │   ├── supabase_service.dart          # Query/Upsert Supabase, upload foto/logo, bootstrap seed, monitoring DB/Storage
│   │   ├── sync_service.dart              # Auto-Sync FIFO Outbox Engine, Smart Delta Pull, & Self-Healing FK (23503)
│   │   ├── report_export_service.dart     # Generator Excel (.xlsx) Keuangan & Inventory Relasional (5 sheet) + PDF (.pdf)
│   │   └── printer_service.dart           # Builder ESC/POS & Thermal PDF + dialog cetak Wi-Fi / Bluetooth
│   ├── theme/
│   │   └── app_theme.dart                 # Palet warna, tipografi (Cormorant Garamond + Plus Jakarta Sans), & formatter
│   ├── screens/
│   │   ├── login_screen.dart              # Halaman Login (Username & Password + Auto-Cache sesi perangkat)
│   │   ├── main_shell.dart                # Shell responsif 3-kolom (Tablet Landscape) & Drawer + Floating Cart (Mobile/Portrait)
│   │   ├── pos_screen.dart                # Kasir POS multi-lantai, filter kategori, scan SKU, & hold fitting room
│   │   ├── transactions_screen.dart       # Riwayat transaksi, filter periode tanggal, Split Payment, Retur/Void + Audit Supervisor & Kasir
│   │   ├── catalog_screen.dart            # Menu Stock Barang (SKU Baru & Katalog): 5 mode search (Nama Depan/Tengah/Akhir & Kode SKU), Hangtag 2-harga + Print BT/Wi-Fi, Excel Inventory (Sup–Own), & History Barang Baru
│   │   ├── stock_screen.dart              # Menu Penambahan Stock (SKU Existing): Restock Supplier/Resi, Tab Historical Transfer Lantai (Pengguna/Item/Qty/Reason), Retur Cacat (4 tahap), & Tab Monitoring PO Restock (khusus Sup–Own)
│   │   ├── stock_opname_screen.dart       # Menu Stock Opname terpisah: Form Opname Fisik + Historical Audit Opname (Search, Filter Tanggal/Lantai/Status, Detail Varian, Verifikasi Owner/Supervisor)
│   │   ├── members_screen.dart            # Member VIP (Tambah, Edit, Naik/Turun Tier Classic/Gold/Platinum, Hapus)
│   │   ├── vouchers_screen.dart           # Promo & Voucher (Tambah, Edit kode/potongan, Toggle aktif, Hapus)
│   │   ├── finance_screen.dart            # Laporan Kasir Harian (rekonsiliasi laci, opname kas) & Review Keuangan P&L periode tanggal
│   │   ├── cashbook_screen.dart           # Buku Kas & Petty Cash
│   │   └── settings_screen.dart           # 3 Tab: User & Role (+ PIN Retur & Matriks RBAC), DB & Storage Monitor + Sync, Identitas Toko (+ Logo, CS & Printer BT/Wi-Fi)
│   └── widgets/
│       ├── cart_panel.dart                # Panel Keranjang, Checkout (termasuk Split Payment), & Struk Pembelian (Kontak CS + Print BT/Wi-Fi)
│       ├── product_card.dart              # Kartu produk responsif dengan tampilan 2 harga saat diskon
│       ├── variant_picker_modal.dart      # Picker warna, ukuran, lantai, & catatan permak/kado
│       ├── add_product_modal.dart         # Tambah produk dengan SKU baru + harga awal/diskon/HPP + matriks varian + upload foto
│       ├── stock_matrix_modal.dart        # Restock matriks varian (SKU existing) + Tanggal, Nama Supplier/Toko, & No. Resi
│       ├── daily_closing_widgets.dart     # Dialog Ekspor Excel/PDF/CSV/WhatsApp Laporan Tutup Kasir
│       ├── date_period_filter_bar.dart    # Komponen filter tanggal (Hari Ini, 7 Hari, Bulan Ini, Rentang Kustom)
│       ├── fluted_wood_painter.dart       # Panel kayu fluted & komponen logo toko backlit
│       └── sidebar_nav.dart               # Navigasi sidebar sesuai hak akses role (3 menu Inventaris terpisah) + indikator sync
├── supabase/
│   └── schema.sql                         # Skema lengkap PostgreSQL (16 tabel), migrasi kolom/tabel, RLS, GRANT, bucket storage, & RPC monitoring
└── test/
    └── widget_test.dart                   # 18 unit & widget test (Offline-First, FK Self-Healing, Revisi Sesi 1 & Sesi 2, & responsifitas 5 viewport)
```

---

## 3. Arsitektur Offline-First & Auto-Sync

1. **Cache-First Read:**
   - Saat aplikasi dibuka, seluruh data langsung dibaca dari database lokal SQLite (`ly_and_co_pos_offline.db`, versi skema `v6`) sehingga tetap berjalan normal tanpa internet.
2. **Write-Local + Outbox Queue (`sync_queue`):**
   - Setiap transaksi, restock, transfer lantai, pemesanan PO restock, mutasi stok, retur cacat, audit opname, member, voucher, pengeluaran, user, dan pengaturan toko langsung disimpan ke SQLite (`is_synced = 0`) dan dimasukkan ke tabel `sync_queue` secara FIFO dengan UUID idempoten.
   - Jika online, `SyncService` segera mendorong antrean ke Supabase di background. Jika offline/timeout, data tetap aman di perangkat dan otomatis terkirim begitu koneksi kembali online.
3. **Auto Self-Healing Foreign Key (`PostgreSQL 23503`):**
   - Jika push tabel anak (`product_variants`, `stock_mutations`, `transactions`, `restock_receipts`, `defect_returns`, `floor_transfers`, `restock_orders`) gagal dengan error `23503` karena parent (`products` atau `members`) belum ada di Supabase, `SyncService._healMissingParentsForQueueItem()` otomatis mendorong data induk dari SQLite lokal ke Supabase lalu mengulang pengiriman antrean tersebut.
4. **Smart Delta Pull:**
   - Pull pembaruan dari server menggunakan `last_synced_at` dengan *cooldown* 30 detik (kecuali pengguna menekan *Tarik Penuh dari Server*).
5. **Auto-Login Cache Sesi Perangkat:**
   - Setiap login berhasil otomatis menyimpan `active_session_json` dan `last_login_cache_json` melalui SQLite + `SharedPreferences` (bekerja di Android, iOS, Desktop, maupun Web).
   - Aplikasi langsung masuk ke sesi terakhir tanpa login ulang hingga user menekan **Keluar / Logout**.

---

## 4. Ringkasan Modul & Fitur Terimplementasi

- **Autentikasi & Role Management (RBAC):** 3 role utama (`Admin`, `Manager`, `Kasir`) dengan matriks hak akses yang dapat dikustomisasi Admin, PIN Retur personal per user, dan auto-login cache perangkat.
- **Kasir POS Multi-Lantai:** Switcher *Lantai 1 / Lantai 2 / Semua*, pencarian/scan SKU, Hold *Fitting Room*, Member VIP, Voucher, **Split Payment** (misal Tunai + QRIS dengan tombol cepat *Bagi 50/50*), Struk Digital dilengkapi **Kontak Toko/CS**, dan **Print Struk (Wi-Fi / Bluetooth / PDF)**.
- **Pemisahan 3 Menu Inventaris (+ History, Search & Filter Masing-Masing — Sesi 2):**
  1. **Stock Barang (SKU)** (`catalog_screen.dart`): Tambah barang dengan **SKU baru**, atur harga awal/diskon/HPP & Hangtag 2-harga (`Harga Awal` dicoret + `-XX%` + `Harga Diskon` tebal + **Print Hangtag BT/Wi-Fi**), **5 mode pencarian Katalog** (*Semua*, *Nama Depan*, *Nama Tengah*, *Nama Akhir*, & *Kode SKU/Stock Code*), filter kategori & diskon, serta **History Barang Baru & Masuk**.
  2. **Penambahan Stock** (`stock_screen.dart`): Tambah stok untuk **SKU yang sudah ada** (restock matriks + Tanggal, Supplier/Toko, & No. Resi), **Tab Historical Transfer Lantai** (**Nama Pengguna & Role**, **Item & SKU**, **Arah Lantai**, **Qty**, **Alasan / Reason**, search & filter tanggal/arah), **Retur Produk Cacat** (pengawasan 4 tahap + auto-restock saat *Diterima Kembali*), serta **Tab Monitoring Pemesanan / Restock PO khusus Supervisor (Manager) & Owner (Admin)** (rekomendasi otomatis dari relasional stok menipis, 4 tahap `Dipesan` → `Diproses Supplier` → `Dikirim` → `Diterima` dengan auto-restock & pencatatan resi).
  3. **Stock Opname** (`stock_opname_screen.dart`): Menu terpisah khusus **Stock Opname Fisik** (dengan search di form opname) + **Historical Audit Stock Opname** lengkap dengan search, filter tanggal/lantai/status verifikasi, modal **Detail Varian**, serta **Verifikasi / Approval** oleh Owner/Supervisor.
- **Ekspor Excel Relasional Stok & Katalog Inventory (Khusus Supervisor – Owner — Sesi 2):**
  - Menghasilkan file `.xlsx` **5 sheet relasional**: `Katalog_Produk`, `Stok_Varian_Relasional`, `Restock_Pemesanan`, `Transfer_Lantai`, dan `Audit_Stock_Opname` (hanya tampil bagi Manager/Supervisor & Admin/Owner).
- **Riwayat Transaksi & Audit Retur:** Retur/Void dilindungi PIN Supervisor/Admin/Manager + alasan retur, menampilkan **Nama Kasir** dan **Nama Supervisor Otorisasi** untuk audit pertanggungjawaban.
- **Member VIP & Voucher:** CRUD penuh termasuk **Naikkan/Turunkan Tier Member** (`Classic 5%` ↔ `Gold VIP 10%` ↔ `Platinum VIP 15%`), hapus member, serta **Edit kode/jenis/potongan & hapus Voucher**.
- **Laporan Keuangan, P&L & Ekspor:** Laporan Penutupan Kasir Harian (rekonsiliasi kas laci, opname pecahan uang, breakdown Split Payment akurat per metode), Review Keuangan & Laba Rugi (P&L) per periode tanggal (termasuk baris *Diskon Produk / Hangtag*), serta ekspor **Excel (`.xlsx`)**, **PDF (`.pdf`)** dengan logo butik, CSV, dan ringkasan WhatsApp.
- **Monitoring Cloud & Pengaturan Toko:** Monitoring pemakaian kapasitas PostgreSQL (kuota 500 MB) per tabel & Storage `product-images` (kuota 1 GB), upload logo toko, pengaturan Kontak CS, serta konfigurasi default **Printer Wi-Fi / Bluetooth (58mm / 80mm)**.

---

## 5. Setup Supabase & Migrasi Database

1. Konfigurasi koneksi berada di `lib/config/supabase_config.dart`:
   - `supabaseUrl`: base URL proyek Supabase (tanpa `/rest/v1`).
   - `supabaseAnonKey`: Publishable / Anon Key proyek.
   - `productImagesBucket`: `product-images`.
2. Jalankan seluruh isi file **`supabase/schema.sql`** pada **Supabase Dashboard → SQL Editor** (bersifat idempoten menggunakan `IF NOT EXISTS`).
3. Pastikan hasil eksekusi membentuk:
   - 16 tabel publik: `products`, `product_variants`, `members`, `vouchers`, `transactions`, `transaction_items`, `stock_mutations`, `cash_expenses`, `daily_closings`, `store_settings`, `staff_users`, `restock_receipts`, `defect_returns`, `stock_opname_audits`, `floor_transfers`, `restock_orders`.
   - Bucket publik `product-images` beserta policy read/insert/update/delete.
   - Fungsi RPC `public.get_database_storage_stats()` beserta `GRANT EXECUTE` ke `anon` & `authenticated`.

---

## 6. Akun Seed Default (Mode Awal / Lokal)

> **Penting:** Segera ubah password & PIN default melalui menu **Pengaturan → User & Role** sebelum digunakan di operasional toko.

| Nama | Username | Password Default | PIN Retur | Role | Penempatan |
| :--- | :--- | :---: | :---: | :--- | :--- |
| Admin Ly & Co. | `admin@lyandco.id` | `admin123` | `1234` | **Admin** | Semua Lantai |
| Dewi Lestari | `manager@lyandco.id` | `manager123` | `2345` | **Manager** | Semua Lantai |
| Alya Putri | `alya@lyandco.id` | `alya123` | `1111` | **Kasir** | Lantai 1 |
| Rina Kusuma | `rina@lyandco.id` | `rina123` | `2222` | **Kasir** | Lantai 2 |

---

## 7. Panduan Menjalankan, Build, & Pengujian

### Instalasi Dependensi
```bash
flutter pub get
```

### Menjalankan Aplikasi
```bash
# Android / Emulator / Device terhubung
flutter run

# Windows Desktop
flutter run -d windows

# Web (Chrome)
flutter run -d chrome
```

### Build Rilis
```bash
# Android APK
flutter build apk --release

# Android App Bundle (Play Store)
flutter build appbundle --release

# Windows Desktop
flutter build windows --release
```

### Analisis Statis & Pengujian Otomatis
```bash
flutter analyze
flutter test
```
Status verifikasi terakhir:
- `flutter analyze`: **0 error** *(catatan info deprecasi `package:flutter/material.dart` merupakan pesan bawaan channel Flutter 3.47+ dan aman dibiarkan).*
- `flutter test`: **18/18 test lulus** mencakup POS core, Offline-First FIFO & Smart Pull, Self-Healing FK `23503`, RBAC & Auto-Login cache, Ekspor Excel Keuangan & Excel Inventory 5-sheet, PDF, Revisi Sesi 1 (12 fitur), Revisi Sesi 2 (5 fitur: Historical Transfer Lantai, Monitoring PO Sup–Own, Excel Inventory, 5 Mode Search Katalog, & Pemisahan 3 Menu Inventaris), serta uji responsif pada 5 resolusi layar (`390×844`, `844×390`, `768×1024`, `1024×600`, `1200×800`).

---

## 8. Status Git & Catatan Tindak Lanjut (Handover Checklist)

- **Commit terakhir di GitHub (`main`):** `5f9c152` (*Fix Supabase FK 23503 auto self-healing sync and add handover.md*).
- **Perubahan Sesi 2 lokal yang belum di-commit & push ke GitHub:**
  - `lib/models/models.dart` (`FloorTransferRecord`, `RestockOrderRecord`, `CatalogSearchMode`)
  - `lib/services/local_database_service.dart` (SQLite v6: `floor_transfers`, `restock_orders`)
  - `lib/services/supabase_service.dart` & `lib/services/sync_service.dart` (sync `floor_transfers` & `restock_orders`)
  - `lib/services/report_export_service.dart` (Ekspor Excel Inventory Relasional 5 sheet)
  - `lib/providers/pos_provider.dart` (transfer history, PO monitoring, RBAC Sup–Own, `AppMenu.stockOpname`)
  - `lib/screens/catalog_screen.dart` (Stock Barang SKU Baru + 5 mode pencarian + Excel Inventory)
  - `lib/screens/stock_screen.dart` (Penambahan Stock + Historical Transfer Lantai + Monitoring PO Sup–Own)
  - `lib/screens/stock_opname_screen.dart` (Menu terpisah Stock Opname + Audit + Search/Filter)
  - `lib/screens/main_shell.dart` & `lib/widgets/sidebar_nav.dart` (Pemisahan 3 menu Inventaris)
  - `supabase/schema.sql` (Tabel `floor_transfers` & `restock_orders`)
  - `test/widget_test.dart` (Test suite Sesi 2 — 18/18 lulus) & `handover.md` ini.
- **Rekomendasi Sebelum Go-Live Produksi:**
  1. Jalankan ulang `supabase/schema.sql` di **Supabase SQL Editor** agar tabel `floor_transfers` & `restock_orders` aktif di database cloud.
  2. Commit & push perubahan Sesi 2 ke repository GitHub (`git add . && git commit && git push`).
  3. Ganti seluruh password & PIN default pada menu **Pengaturan → User & Role**.
  4. Unggah logo resmi butik & isi alamat, Instagram, telepon, serta **Kontak CS** pada **Pengaturan → Identitas & Toko**.
  5. Uji cetak langsung ke printer thermal Wi-Fi (IP + port `9100`) atau Bluetooth toko untuk Struk & Hangtag.
  6. Untuk keamanan produksi jangka panjang, pertimbangkan migrasi autentikasi staf ke **Supabase Auth (JWT)** dan pengetatan RLS policy berdasarkan user terautentikasi.
