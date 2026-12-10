# read.md — Memory Pembahasan & Arsitektur Proyek: Ly & Co. Boutique POS (Flutter + Supabase)

> **Tujuan Dokumen Ini:** Dokumen ini adalah ringkasan memori lengkap dari seluruh pembahasan, keputusan desain UI/UX, struktur bisnis butik, skema database, hingga implementasi kode Flutter agar dapat langsung dilanjutkan oleh AI lain maupun developer tanpa perlu mengulang penjelasan dari awal.

---

## 1. Identitas Brand & Referensi Visual Toko
- **Nama Butik:** **Ly & Co.**
- **Tagline / Lini Produk:** `FASHION • BAGS • SHOES`
- **Struktur Fisik Toko:** 2 Lantai operasional:
  - **Lantai 1:** Display Utama & Meja Kasir (Fluted Light Oak counter dengan lampu ambient warm gold).
  - **Lantai 2:** Area koleksi lanjutan, lounge, dan display sepatu/tas/dress.
- **Nuansa Arsitektur & Tema UI (Wajib Dipertahankan):**
  - Gaya *Quiet Luxury / Warm Minimalist Boutique*.
  - Detail khas: Panel kayu bergaris vertikal (**Fluted Light Oak** untuk header/sidebar dan **Fluted Deep Espresso** untuk Floating Cart Bar di mode Portrait/Mobile).
  - Tipografi:
    - Logo & Judul Elegan: **Cormorant Garamond** (*Bold Italic* untuk `Ly & Co.`).
    - UI & Angka Kasir: **Plus Jakarta Sans** (jelas dibaca di layar sentuh).
  - Palet Warna (`lib/theme/app_theme.dart` -> `LyColors`):
    - Warm Alabaster Cream (Background utama): `#FBF8F3`
    - Warm Canvas (Permukaan sekunder): `#F5EFE6`
    - Fluted Light Oak: `#EDE3D5`
    - Oak Border: `#E3D5C3`
    - Deep Espresso Bronze (Primary / Button / Active): `#3A2A20` & `#281C15`
    - Champagne Brass / Gold (Aksen logo, badge, border): `#C5A46D`
    - Dusty Rose (Aksen lembut / alert stok): `#C89B9B` & `#F6EBEB`

---

## 2. Riwayat Evolusi Pembahasan (Kronologi Keputusan)
1. **Tahap 1 — Prototipe UI Kasir Tablet (HTML):**
   - Dibangun antarmuka kasir sesuai foto fasad, logo *backlit warm gold*, dan interior Lantai 1 & Lantai 2.
2. **Tahap 2 — Katalog Bergambar Nyata:**
   - Kartu produk rasio 4:5 dengan foto katalog, *fallback* ilustrasi otomatis jika gambar gagal dimuat, *thumbnail* di keranjang & modal varian, voucher promo (`LYCO10`, `OPENING50K`), scan barcode, hold transaksi, dan cetak struk.
3. **Tahap 3 — Menu Profesional Lengkap (9 Menu dalam 5 Kelompok) & Review Keuangan Bulanan:**
   - Diperluas menjadi sistem ritel butik lengkap dengan Laporan Laba Rugi (P&L), KPI, HPP/Margin, Member VIP, Buku Kas & Beban, serta Pengaturan Shift/Toko.
4. **Tahap 4 — Responsivitas Tablet & Matriks Stok Varian (Warna × Ukuran):**
   - Penambahan fitur **Matriks Stok Varian (Warna × Ukuran)** yang sangat *user-friendly* untuk layar sentuh (`+`/`-` per sel, status warna Hijau/Kuning/Merah, pratinjau `2 → 5 pcs`, dan toolbar *Isi Cepat*: `+1 Semua`, `+3 Semua`, `+5 Semua`, `Isi Varian Kosong (0) +3`, `Reset`).
   - Penambahan produk baru otomatis membangkitkan kombinasi matriks varian dengan preset ukuran (*XS–XL*, *S–L*, *Sepatu 36–40*, *Tas / All Size*).
   - **Catatan Penting Responsivitas:** Tampilan **Tablet Portrait** (fluted header bar + drawer + 4 kolom / adaptif + floating espresso cart bar) sudah sangat disukai pengguna. Untuk **Tablet Landscape** (>= 1024px), menggunakan layout 3 kolom asli (Sidebar 248px + Katalog + Panel Keranjang 348px) tanpa mengubah tampilan visual UI.
5. **Tahap 5 — Migrasi ke Flutter + Supabase + Supabase Storage (Versi Saat Ini):**
   - Seluruh tampilan, 9 menu, logika POS, dan Matriks Stok Varian diimplementasikan ke proyek Flutter modular dengan backend PostgreSQL **Supabase** dan penyimpanan foto katalog di **Supabase Storage** (`product-images`).

---

## 3. Daftar Lengkap 9 Menu dalam 5 Kelompok Operasional
1. **Operasional Kasir**
   - `Kasir POS` (`pos_screen.dart`): Switcher Lantai 1 / Lantai 2 / Semua, cari SKU/nama/warna, Scan Barcode, Hold transaksi (*Fitting Room*), filter kategori (*Semua, Fashion, Bags, Shoes, New Arrival, Best Seller*), kartu produk 4:5, modal pilih varian (Warna + Ukuran + stok real-time per lantai + catatan permak/kado), keranjang kasir, Member VIP, Voucher, pembayaran (QRIS, Tunai + kembalian otomatis, Kartu EDC, Transfer Bank), dan Struk Digital.
   - `Riwayat & Retur` (`transactions_screen.dart`): Daftar transaksi, fitur **Retur** & **Void** dengan otorisasi PIN Supervisor (default: `1234`) yang otomatis mengembalikan stok ke lantai asal.
2. **Inventaris & Katalog**
   - `Katalog & Hangtag` (`catalog_screen.dart`): Master SKU, HPP, Harga Jual, Margin %, tambah produk baru + upload foto ke Supabase Storage, tombol cepat `+ Stok`, dan pratinjau **Label Hangtag** berbingkai emas.
   - `Stok & Mutasi Varian` (`stock_screen.dart`): Peringatan varian menipis/habis (≤ 2 pcs), modal **Matriks Stok Warna × Ukuran**, fitur **Transfer Display Antar Lantai (Lantai 1 ↔ Lantai 2)**, dan Kartu Stok kronologis.
3. **Pelanggan & Promo**
   - `Member VIP` (`members_screen.dart`): Tier *Classic (5%)*, *Gold VIP (10%)*, *Platinum VIP (15%)*, catatan preferensi gaya/ukuran, tombol langsung `Pakai di Kasir`.
   - `Promo & Voucher` (`vouchers_screen.dart`): Kelola voucher aktif (`LYCO10`, `OPENING50K`, `VIP15`), toggle aktif/nonaktif, dan buat voucher baru.
4. **Keuangan & Akuntansi**
   - `Review Keuangan` (`finance_screen.dart`): Filter semua lantai / Lantai 1 / Lantai 2, 4 KPI eksekutif (Omzet Net, Laba Kotor, Beban Operasional, Laba Bersih), komposisi penjualan per kategori, dan tabel **Laporan Laba Rugi (P&L)** real-time.
   - `Buku Kas & Beban` (`cashbook_screen.dart`): Pencatatan pengeluaran operasional (`Kas Laci` / `Rekening BCA`) yang langsung memotong Laba Bersih di Review Keuangan.
5. **Manajemen & Sistem**
   - `Shift, Staff & Toko` (`settings_screen.dart`): Status koneksi Supabase & monitoring kuota **Supabase Storage** (`product-images`), pengaturan nama toko, alamat, toggle PPN 11%/0%, PIN Supervisor, dan footer struk.

---

## 4. Arsitektur Folder Proyek Flutter
```text
ly_and_co_pos/
├── read.md                              # Dokumen memori ini (untuk handover ke AI lain / tim)
├── pubspec.yaml                         # Dependencies: supabase_flutter, provider, google_fonts, intl, image_picker, uuid
├── analysis_options.yaml
├── supabase/
│   └── schema.sql                       # Skema 9 tabel PostgreSQL + Bucket Storage 'product-images' + RLS + Seed Data
└── lib/
    ├── main.dart                        # Entry point & inisialisasi Supabase (otomatis fallback ke Mode Demo jika belum dikonfigurasi)
    ├── config/
    │   └── supabase_config.dart         # Isi SUPABASE_URL & SUPABASE_ANON_KEY di sini
    ├── theme/
    │   └── app_theme.dart               # Palet LyColors, LyFormat (Rupiah/Hex), LyTheme
    ├── models/
    │   └── models.dart                  # Product, ProductVariant, CartItem, Member, Voucher, TransactionRecord, StockMutation, CashExpense, StoreSettings
    ├── services/
    │   └── supabase_service.dart        # CRUD Supabase + uploadProductImage() ke Supabase Storage + fetchStorageStats() + Seed Demo
    ├── providers/
    │   └── pos_provider.dart            # State management pusat (POS, Cart, Variant Matrix Stock, Retur/Void, Keuangan)
    ├── widgets/
    │   ├── fluted_wood_painter.dart     # CustomPainter motif kayu fluted (Light Oak & Deep Espresso)
    │   ├── sidebar_nav.dart             # Navigasi 5 kelompok / 9 menu
    │   ├── product_card.dart            # Kartu produk butik 4:5
    │   ├── variant_picker_modal.dart    # Modal pilih warna, ukuran & catatan (cek stok nyata per lantai)
    │   ├── cart_panel.dart              # Panel keranjang, pembayaran & struk digital
    │   ├── stock_matrix_modal.dart      # Modal matriks tambah stok (Warna × Ukuran + Isi Cepat)
    │   └── add_product_modal.dart       # Modal tambah produk baru + picker foto galeri/kamera -> Supabase Storage
    └── screens/
        ├── main_shell.dart              # Responsive shell (Tablet Landscape >=1024px vs Tablet Portrait/Mobile <1024px)
        ├── pos_screen.dart
        ├── transactions_screen.dart
        ├── catalog_screen.dart
        ├── stock_screen.dart
        ├── members_screen.dart
        ├── vouchers_screen.dart
        ├── finance_screen.dart
        ├── cashbook_screen.dart
        └── settings_screen.dart
```

---

## 5. Cara Menjalankan & Menghubungkan ke Supabase

### Langkah 1 — Siapkan Proyek Flutter (Windows / Android / Tablet)
1. Ekstrak arsip ini.
2. Buka folder `ly_and_co_pos` di terminal / VS Code.
3. Jalankan perintah berikut agar folder platform (`android/`, `windows/`, `ios/`, `web/`) dibuat sesuai SDK Flutter di perangkat Anda:
   ```bash
   flutter create .
   flutter pub get
   ```
   *(Catatan: `flutter create .` tidak akan menimpa file yang sudah ada di `lib/` dan `pubspec.yaml`, hanya membuat folder platform native).*
4. **Uji cepat (Mode Demo Lokal):** Langsung jalankan `flutter run` — aplikasi sudah bisa berjalan penuh dengan data contoh tanpa error meskipun kredensial Supabase belum diisi.

### Langkah 2 — Setup Database & Storage di Supabase
1. Buat project baru di [Supabase Dashboard](https://supabase.com/).
2. Buka **SQL Editor**, salin seluruh isi file `supabase/schema.sql`, lalu klik **Run**.
   - Script otomatis membuat 9 tabel (`products`, `product_variants`, `members`, `vouchers`, `transactions`, `transaction_items`, `stock_mutations`, `cash_expenses`, `store_settings`).
   - Script otomatis membuat bucket Storage publik bernama **`product-images`** (limit 5 MB, mime: jpeg/png/webp) beserta Storage Policies.
3. Buka **Project Settings → API**, salin **Project URL** dan **anon public key**.
4. Tempelkan ke file `lib/config/supabase_config.dart`:
   ```dart
   static const String supabaseUrl = 'https://xxxx.supabase.co';
   static const String supabaseAnonKey = 'eyJhbGciOi...';
   ```
5. Jalankan ulang `flutter run`. Indikator di sidebar kiri akan berubah menjadi hijau (**Supabase Cloud Live**), dan setiap foto produk baru otomatis terunggah ke bucket `product-images`.

---

## 6. Instruksi / Konteks untuk AI Berikutnya (Next Steps / Roadmap)
Jika pengguna melanjutkan proyek ini di chat atau AI lain, fitur lanjutan yang paling relevan untuk dikembangkan berikutnya adalah:
1. **Supabase Auth & Manajemen Role User:** Login kasir/admin menggunakan Supabase Auth + pembatasan RLS berdasarkan role (`Owner`, `Supervisor`, `Cashier`).
2. **Real-Time Sync Multi-Tablet:** Menggunakan `Supabase.instance.client.from('product_variants').stream(...)` agar stok di Tablet Lantai 1 dan Lantai 2 tersinkronisasi instan saat terjadi transaksi.
3. **Cetak Struk Thermal Bluetooth & Barcode Scanner Kamera:** Integrasi package `blue_thermal_printer` / `esc_pos_utils_plus` untuk printer struk 58mm/80mm dan `mobile_scanner` untuk scan barcode kamera tablet.
4. **Export Laporan Bulanan ke PDF / Excel (.xlsx):** Menggunakan package `pdf` + `printing` atau `excel` pada halaman `Review Keuangan`.
5. **Kompresi & Hapus Foto Lama di Supabase Storage:** Menghapus file gambar lama di bucket `product-images` saat produk dihapus atau fotonya diganti agar hemat kuota storage.

**Aturan Penting Saat Melanjutkan:**
- Jangan ubah identitas visual (*Warm Alabaster*, *Fluted Light Oak*, *Deep Espresso*, *Champagne Brass*, *Dusty Rose*, font *Cormorant Garamond* + *Plus Jakarta Sans*) kecuali diminta eksplisit.
- Pertahankan UX **Tablet Portrait** (Fluted Top Bar + Drawer + Floating Espresso Cart Bar) dan **Matriks Stok Varian Warna × Ukuran**.
