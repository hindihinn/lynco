-- ============================================================================
-- LY & CO. BOUTIQUE POS - SUPABASE DATABASE & STORAGE SCHEMA
-- Fashion • Bags • Shoes | Multi-Floor (Lantai 1 & Lantai 2)
-- + Laporan Keuangan & Penutupan Kasir Harian (Daily Closing Report)
-- Jalankan script ini di Supabase Dashboard -> SQL Editor
-- ============================================================================

create extension if not exists "pgcrypto";

-- 1. TABEL PRODUK MASTER
create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  sku text unique not null,
  name text not null,
  category text not null check (category in ('Fashion', 'Bags', 'Shoes', 'Atasan', 'Bawahan', 'Dress', 'Outerwear', 'Aksesoris')),
  price numeric(12, 0) not null default 0,
  discount_price numeric(12, 0),
  cost_price numeric(12, 0) not null default 0,
  image_url text,
  badge text, -- 'Best Seller', 'New Arrival', 'Limited', null
  description text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.products add column if not exists discount_price numeric(12, 0);

-- 2. TABEL VARIAN PRODUK (MATRIKS WARNA x UKURAN x LANTAI)
create table if not exists public.product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  color_name text not null,
  color_hex text not null default '#3A2A20',
  size_label text not null,
  stock_floor1 integer not null default 0 check (stock_floor1 >= 0),
  stock_floor2 integer not null default 0 check (stock_floor2 >= 0),
  sku_variant text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_id, color_name, size_label)
);

-- 3. TABEL MEMBER VIP & CLIENTELING
create table if not exists public.members (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  phone text unique not null,
  email text,
  tier text not null default 'Classic' check (tier in ('Classic', 'Gold VIP', 'Platinum VIP')),
  discount_percent numeric(5, 2) not null default 5,
  points integer not null default 0,
  total_spent numeric(14, 0) not null default 0,
  preferences text,
  created_at timestamptz not null default now()
);

-- 4. TABEL PROMO & VOUCHER
create table if not exists public.vouchers (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,
  title text not null,
  discount_type text not null check (discount_type in ('percent', 'fixed')),
  discount_value numeric(12, 0) not null,
  min_purchase numeric(12, 0) not null default 0,
  is_active boolean not null default true,
  expires_at timestamptz,
  created_at timestamptz not null default now()
);

-- 5. TABEL TRANSAKSI PENJUALAN
create table if not exists public.transactions (
  id uuid primary key default gen_random_uuid(),
  invoice_no text unique not null,
  floor text not null default 'Lantai 1',
  cashier_name text not null default 'Alya Putri',
  member_id uuid references public.members(id) on delete set null,
  member_name text not null default 'Pelanggan Umum (Walk-In)',
  subtotal numeric(14, 0) not null default 0,
  product_discount numeric(14, 0) not null default 0,
  member_discount numeric(14, 0) not null default 0,
  voucher_code text,
  voucher_discount numeric(14, 0) not null default 0,
  tax_amount numeric(14, 0) not null default 0,
  total_amount numeric(14, 0) not null default 0,
  payment_method text not null,
  payment_splits jsonb not null default '[]'::jsonb,
  cash_received numeric(14, 0) not null default 0,
  change_amount numeric(14, 0) not null default 0,
  status text not null default 'Selesai' check (status in ('Selesai', 'Retur', 'Void')),
  return_supervisor_name text,
  return_reason text,
  returned_at timestamptz,
  created_at timestamptz not null default now()
);

alter table public.transactions drop constraint if exists transactions_payment_method_check;
alter table public.transactions add column if not exists product_discount numeric(14, 0) not null default 0;
alter table public.transactions add column if not exists payment_splits jsonb not null default '[]'::jsonb;
alter table public.transactions add column if not exists return_supervisor_name text;
alter table public.transactions add column if not exists return_reason text;
alter table public.transactions add column if not exists returned_at timestamptz;

-- 6. TABEL DETAIL ITEM TRANSAKSI
create table if not exists public.transaction_items (
  id uuid primary key default gen_random_uuid(),
  transaction_id uuid not null references public.transactions(id) on delete cascade,
  product_id uuid references public.products(id) on delete set null,
  variant_id uuid references public.product_variants(id) on delete set null,
  sku text default '',
  product_name text not null,
  category text default 'Fashion',
  color_name text not null,
  size_label text not null,
  qty integer not null check (qty > 0),
  unit_price numeric(12, 0) not null,
  cost_price numeric(12, 0) not null default 0,
  discount_amount numeric(12, 0) not null default 0,
  note text
);

-- Migrasi aman jika tabel sudah pernah dibuat sebelumnya
alter table public.transaction_items add column if not exists sku text default '';
alter table public.transaction_items add column if not exists category text default 'Fashion';
alter table public.transaction_items add column if not exists discount_amount numeric(12, 0) not null default 0;

-- 7. TABEL KARTU STOK / MUTASI STOK VARIAN
create table if not exists public.stock_mutations (
  id uuid primary key default gen_random_uuid(),
  product_id uuid references public.products(id) on delete set null,
  variant_id uuid references public.product_variants(id) on delete set null,
  product_name text not null,
  variant_label text not null,
  floor text not null,
  mutation_type text not null check (mutation_type in ('Produk Baru', 'Stok Masuk', 'Penjualan', 'Retur', 'Transfer Keluar', 'Transfer Masuk', 'Opname', 'Stok Opname')),
  qty_change integer not null,
  stock_before integer not null default 0,
  stock_after integer not null default 0,
  note text,
  actor_name text not null default 'Alya Putri',
  created_at timestamptz not null default now()
);

alter table public.stock_mutations drop constraint if exists stock_mutations_mutation_type_check;
alter table public.stock_mutations
  add constraint stock_mutations_mutation_type_check
  check (mutation_type in ('Produk Baru', 'Stok Masuk', 'Penjualan', 'Retur', 'Transfer Keluar', 'Transfer Masuk', 'Opname', 'Stok Opname'));

-- 8. TABEL BUKU KAS & PENGELUARAN OPERASIONAL (PETTY CASH)
create table if not exists public.cash_expenses (
  id uuid primary key default gen_random_uuid(),
  receipt_no text default '',
  title text not null,
  category text not null,
  amount numeric(14, 0) not null,
  source text not null default 'Kas Tunai',
  note text,
  created_at timestamptz not null default now()
);

alter table public.cash_expenses add column if not exists receipt_no text default '';

-- 9. TABEL PENGATURAN TOKO
create table if not exists public.store_settings (
  id integer primary key default 1 check (id = 1),
  store_name text not null default 'Ly & Co.',
  tagline text not null default 'FASHION • BAGS • SHOES',
  address text not null default 'Jl. A. Yani KM 4.5, Banjarmasin',
  instagram text not null default '@lyandco.official',
  phone text not null default '(0511) 325-8890',
  cs_contact text not null default '0811-5000-2026 (WhatsApp CS)',
  tax_rate numeric(5, 2) not null default 11,
  supervisor_pin text not null default '1234',
  default_supervisor text not null default 'Dewi Lestari',
  owner_name text not null default 'Owner Ly & Co. Boutique',
  default_opening_float numeric(14, 0) not null default 1000000,
  receipt_footer text not null default 'Terima kasih telah berbelanja di Ly & Co. Penukaran ukuran maks. 3 hari dengan hangtag utuh.',
  logo_url text,
  updated_at timestamptz not null default now()
);

alter table public.store_settings add column if not exists instagram text not null default '@lyandco.official';
alter table public.store_settings add column if not exists default_supervisor text not null default 'Dewi Lestari';
alter table public.store_settings add column if not exists owner_name text not null default 'Owner Ly & Co. Boutique';
alter table public.store_settings add column if not exists default_opening_float numeric(14, 0) not null default 1000000;
alter table public.store_settings add column if not exists logo_url text;
alter table public.store_settings add column if not exists cs_contact text not null default '0811-5000-2026 (WhatsApp CS)';

insert into public.store_settings (id) values (1) on conflict (id) do nothing;

-- 10. TABEL LAPORAN PENUTUPAN KASIR HARIAN (DAILY CLOSING & OPNAME KAS FISIK)
create table if not exists public.daily_closings (
  id uuid primary key default gen_random_uuid(),
  document_no text unique not null,
  report_date date not null default current_date,
  floor text not null default 'Semua',
  shift_name text not null default 'Full Day (10.00 - 21.00)',
  cashier_name text not null default 'Alya Putri',
  supervisor_name text not null default 'Dewi Lestari',
  opening_float numeric(14, 0) not null default 1000000,
  gross_sales numeric(14, 0) not null default 0,
  total_discount numeric(14, 0) not null default 0,
  net_sales numeric(14, 0) not null default 0,
  cash_sales numeric(14, 0) not null default 0,
  cash_expenses numeric(14, 0) not null default 0,
  expected_cash numeric(14, 0) not null default 0,
  denominations jsonb not null default '{}'::jsonb,
  actual_cash numeric(14, 0) not null default 0,
  cash_difference numeric(14, 0) not null default 0,
  reconciliation_status text not null default 'BALANCE (SESUAI)',
  deposit_to_owner numeric(14, 0) not null default 0,
  cashier_notes text default '',
  created_at timestamptz not null default now()
);

-- 11. TABEL MANAJEMEN USER / STAFF BUTIK (ADMIN, MANAGER, KASIR)
create table if not exists public.staff_users (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  username text unique not null,
  role text not null default 'Kasir' check (role in ('Admin', 'Manager', 'Kasir', 'Owner', 'Supervisor')),
  floor_assignment text not null default 'Lantai 1',
  password text not null default 'lyco1234',
  pin_code text not null default '1234',
  phone text default '',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.staff_users add column if not exists password text not null default 'lyco1234';

-- Migrasi aman constraint role lama (Owner/Supervisor -> Admin/Manager/Kasir)
alter table public.staff_users drop constraint if exists staff_users_role_check;
alter table public.staff_users
  add constraint staff_users_role_check
  check (role in ('Admin', 'Manager', 'Kasir', 'Owner', 'Supervisor'));
update public.staff_users set role = 'Admin' where role = 'Owner';
update public.staff_users set role = 'Manager' where role = 'Supervisor';

-- 12. TABEL PENERIMAAN / RESTOCK SUPPLIER (TANGGAL, SUPPLIER, NO. RESI)
create table if not exists public.restock_receipts (
  id uuid primary key default gen_random_uuid(),
  receipt_date date not null default current_date,
  supplier_name text not null,
  tracking_no text default '',
  product_id uuid references public.products(id) on delete set null,
  product_name text not null,
  floor text not null,
  total_qty integer not null default 0,
  note text default '',
  actor_name text not null default 'Alya Putri',
  created_at timestamptz not null default now()
);

-- 13. TABEL RETUR & PENGAWASAN PRODUK CACAT SUPPLIER
create table if not exists public.defect_returns (
  id uuid primary key default gen_random_uuid(),
  return_no text unique not null,
  product_id uuid references public.products(id) on delete set null,
  product_name text not null,
  variant_id uuid references public.product_variants(id) on delete set null,
  variant_label text not null,
  floor text not null,
  qty integer not null default 1,
  supplier_name text not null,
  tracking_no_out text default '',
  tracking_no_in text default '',
  defect_reason text not null,
  status text not null default 'Dilaporkan',
  reported_by text not null,
  reported_at timestamptz not null default now(),
  shipped_at timestamptz,
  received_at timestamptz,
  resolution_note text default '',
  updated_at timestamptz not null default now()
);

-- 14. TABEL HISTORICAL AUDIT STOCK OPNAME (OWNER / SUPERVISOR)
create table if not exists public.stock_opname_audits (
  id uuid primary key default gen_random_uuid(),
  audit_no text unique not null,
  floor text not null,
  category_filter text not null default 'Semua',
  conducted_by text not null,
  conducted_role text not null default 'Kasir',
  conducted_at timestamptz not null default now(),
  total_variants_checked integer not null default 0,
  discrepancy_count integer not null default 0,
  total_qty_variance integer not null default 0,
  note text default '',
  items jsonb not null default '[]'::jsonb,
  audit_status text not null default 'Menunggu Audit',
  audited_by text,
  audited_at timestamptz,
  audit_note text,
  updated_at timestamptz not null default now()
);

-- 14. HISTORICAL TRANSFER LANTAI (SESI 2: NAMA PENGGUNA, ITEM, QTY, REASON)
create table if not exists public.floor_transfers (
  id uuid primary key default gen_random_uuid(),
  transfer_no text not null,
  product_id uuid references public.products(id) on delete set null,
  product_sku text default '',
  product_name text not null,
  variant_id uuid references public.product_variants(id) on delete set null,
  variant_label text not null,
  from_floor text not null,
  to_floor text not null,
  qty integer not null default 1,
  reason text default '',
  user_name text not null,
  user_role text not null default 'Kasir',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 15. MONITORING PEMESANAN / RESTOCK PO KHUSUS SUPERVISOR & OWNER (SESI 2)
create table if not exists public.restock_orders (
  id uuid primary key default gen_random_uuid(),
  po_number text not null,
  product_id uuid references public.products(id) on delete set null,
  product_sku text default '',
  product_name text not null,
  variant_id uuid references public.product_variants(id) on delete set null,
  variant_label text not null,
  target_floor text not null default 'Lantai 1',
  supplier_name text not null,
  ordered_qty integer not null default 1,
  received_qty integer not null default 0,
  unit_cost numeric(12,2) not null default 0,
  status text not null default 'Dipesan',
  tracking_no text default '',
  note text default '',
  ordered_by text not null,
  ordered_at timestamptz not null default now(),
  expected_date timestamptz,
  received_at timestamptz,
  updated_at timestamptz not null default now()
);

-- ============================================================================
-- RPC MONITORING KAPASITAS DATABASE POSTGRESQL SUPABASE (REAL-TIME)
-- Mengembalikan ukuran database aktual (bytes) & rincian ukuran per tabel
-- ============================================================================
create or replace function public.get_database_storage_stats()
returns jsonb
language plpgsql
security definer
as $$
declare
  v_db_bytes bigint;
  v_tables jsonb;
begin
  select pg_database_size(current_database()) into v_db_bytes;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'table_name', relname,
        'row_count', coalesce(n_live_tup, 0),
        'total_bytes', pg_total_relation_size(relid)
      )
      order by pg_total_relation_size(relid) desc
    ),
    '[]'::jsonb
  )
  into v_tables
  from pg_stat_user_tables
  where schemaname = 'public';

  return jsonb_build_object(
    'db_size_bytes', coalesce(v_db_bytes, 0),
    'db_limit_bytes', 524288000, -- 500 MB (Supabase Free Tier)
    'tables', v_tables
  );
end;
$$;

grant execute on function public.get_database_storage_stats() to anon, authenticated;

-- ============================================================================
-- SUPABASE STORAGE: BUCKET FOTO PRODUK (product-images)
-- ============================================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'product-images',
  'product-images',
  true,
  5242880, -- 5 MB
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do nothing;

drop policy if exists "Public Read Product Images" on storage.objects;
create policy "Public Read Product Images"
on storage.objects for select
using (bucket_id = 'product-images');

drop policy if exists "Allow Upload Product Images" on storage.objects;
create policy "Allow Upload Product Images"
on storage.objects for insert
with check (bucket_id = 'product-images');

drop policy if exists "Allow Update Product Images" on storage.objects;
create policy "Allow Update Product Images"
on storage.objects for update
using (bucket_id = 'product-images');

drop policy if exists "Allow Delete Product Images" on storage.objects;
create policy "Allow Delete Product Images"
on storage.objects for delete
using (bucket_id = 'product-images');

-- ============================================================================
-- TABLE PRIVILEGES (WAJIB AGAR ROLE anon / authenticated TIDAK KENA ERROR 42501)
-- ============================================================================
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on all tables in schema public to anon, authenticated;
grant usage, select on all sequences in schema public to anon, authenticated;
alter default privileges in schema public
  grant select, insert, update, delete on tables to anon, authenticated;
alter default privileges in schema public
  grant usage, select on sequences to anon, authenticated;

-- ============================================================================
-- RLS POLICIES (OPEN UNTUK DEVELOPMENT - PERKETAT DENGAN SUPABASE AUTH SAAT PRODUKSI)
-- ============================================================================
alter table public.products enable row level security;
alter table public.product_variants enable row level security;
alter table public.members enable row level security;
alter table public.vouchers enable row level security;
alter table public.transactions enable row level security;
alter table public.transaction_items enable row level security;
alter table public.stock_mutations enable row level security;
alter table public.cash_expenses enable row level security;
alter table public.store_settings enable row level security;
alter table public.daily_closings enable row level security;
alter table public.staff_users enable row level security;
alter table public.restock_receipts enable row level security;
alter table public.defect_returns enable row level security;
alter table public.stock_opname_audits enable row level security;
alter table public.floor_transfers enable row level security;
alter table public.restock_orders enable row level security;

drop policy if exists "Dev full access products" on public.products;
create policy "Dev full access products" on public.products for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access product_variants" on public.product_variants;
create policy "Dev full access product_variants" on public.product_variants for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access members" on public.members;
create policy "Dev full access members" on public.members for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access vouchers" on public.vouchers;
create policy "Dev full access vouchers" on public.vouchers for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access transactions" on public.transactions;
create policy "Dev full access transactions" on public.transactions for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access transaction_items" on public.transaction_items;
create policy "Dev full access transaction_items" on public.transaction_items for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access stock_mutations" on public.stock_mutations;
create policy "Dev full access stock_mutations" on public.stock_mutations for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access cash_expenses" on public.cash_expenses;
create policy "Dev full access cash_expenses" on public.cash_expenses for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access store_settings" on public.store_settings;
create policy "Dev full access store_settings" on public.store_settings for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access daily_closings" on public.daily_closings;
create policy "Dev full access daily_closings" on public.daily_closings for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access staff_users" on public.staff_users;
create policy "Dev full access staff_users" on public.staff_users for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access restock_receipts" on public.restock_receipts;
create policy "Dev full access restock_receipts" on public.restock_receipts for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access defect_returns" on public.defect_returns;
create policy "Dev full access defect_returns" on public.defect_returns for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access stock_opname_audits" on public.stock_opname_audits;
create policy "Dev full access stock_opname_audits" on public.stock_opname_audits for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access floor_transfers" on public.floor_transfers;
create policy "Dev full access floor_transfers" on public.floor_transfers for all to anon, authenticated using (true) with check (true);
drop policy if exists "Dev full access restock_orders" on public.restock_orders;
create policy "Dev full access restock_orders" on public.restock_orders for all to anon, authenticated using (true) with check (true);

insert into public.staff_users (name, username, role, floor_assignment, password, pin_code, phone, is_active)
values
  ('Admin Ly & Co.', 'admin@lyandco.id', 'Admin', 'Semua Lantai', 'admin123', '1234', '0811-5000-2026', true),
  ('Dewi Lestari', 'manager@lyandco.id', 'Manager', 'Semua Lantai', 'manager123', '1234', '0812-8800-1122', true),
  ('Alya Putri', 'alya@lyandco.id', 'Kasir', 'Lantai 1', 'alya123', '1111', '0813-4455-6677', true),
  ('Rina Kusuma', 'rina@lyandco.id', 'Kasir', 'Lantai 2', 'rina123', '2222', '0852-9988-7766', true)
on conflict (username) do nothing;

-- ============================================================================
-- SEED DATA AWAL (VOUCHER & MEMBER VIP)
-- ============================================================================
insert into public.vouchers (code, title, discount_type, discount_value, min_purchase, is_active)
values
  ('LYCO10', 'Diskon Butik 10%', 'percent', 10, 300000, true),
  ('OPENING50K', 'Potongan Grand Opening Rp 50.000', 'fixed', 50000, 500000, true),
  ('VIP15', 'Eksklusif Member 15%', 'percent', 15, 1000000, true),
  ('SHOES100K', 'Promo Sepatu Rp 100.000', 'fixed', 100000, 700000, true)
on conflict (code) do nothing;

insert into public.members (name, phone, email, tier, discount_percent, points, total_spent, preferences)
values
  ('Clarissa Wijaya', '0812-3456-7890', 'clarissa@mail.com', 'Platinum VIP', 15, 1450, 18500000, 'Dress size S, warna Dusty Rose & Cream'),
  ('Nadia Prameswari', '0813-9876-5432', 'nadia.p@mail.com', 'Gold VIP', 10, 820, 9450000, 'Tas struktur & Heels size 38'),
  ('Siti Rahmawati', '0852-1122-3344', 'siti.r@mail.com', 'Classic', 5, 290, 3150000, 'Blouse silk size M, warna netral')
on conflict (phone) do nothing;
