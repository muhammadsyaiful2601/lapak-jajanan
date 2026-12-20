-- ============================================================================
-- 0. RESET / DROP SEMUA OBJEK LAMA DI SCHEMA PUBLIC
-- ============================================================================
DROP TRIGGER IF EXISTS orders_set_updated_at ON public.orders;
DROP FUNCTION IF EXISTS public.set_updated_at() CASCADE;
DROP FUNCTION IF EXISTS public.next_ticket_code() CASCADE;

DROP TABLE IF EXISTS public.order_items CASCADE;
DROP TABLE IF EXISTS public.app_versions CASCADE;
DROP TABLE IF EXISTS public.orders CASCADE;
DROP TABLE IF EXISTS public.ojek_drivers CASCADE;
DROP TABLE IF EXISTS public.shipping_rates CASCADE;
DROP TABLE IF EXISTS public.menu_toppings CASCADE;
DROP TABLE IF EXISTS public.menus CASCADE;
DROP TABLE IF EXISTS public.categories CASCADE;
DROP TABLE IF EXISTS public.locations CASCADE;

DROP SEQUENCE IF EXISTS public.ticket_code_seq CASCADE;

-- ============================================================================
-- Lapak Jajanan — Skema Database Supabase (PostgreSQL)
-- File ini mencakup tabel, index, RLS, Realtime, dan fungsi kode tiket.
-- Tidak memasukkan data katalog contoh.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. Lokasi Operasional (Lokasi Utama & Pasar Kuliner)
CREATE TABLE IF NOT EXISTS locations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug VARCHAR(80) NOT NULL,
  name VARCHAR(100) NOT NULL, -- 'Lokasi Utama' | 'Pasar Kuliner'
  address TEXT,
  open_time TIME NOT NULL,
  close_time TIME NOT NULL,
  is_open BOOLEAN DEFAULT TRUE,
  latitude  DOUBLE PRECISION,  -- Koordinat GPS lokasi gerai (opsional)
  longitude DOUBLE PRECISION,  -- Koordinat GPS lokasi gerai (opsional)
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Backfill aman untuk project yang sudah memiliki tabel locations.
ALTER TABLE locations ADD COLUMN IF NOT EXISTS slug VARCHAR(80);
WITH ranked_locations AS (
  SELECT
    id,
    name,
    ROW_NUMBER() OVER (PARTITION BY lower(name) ORDER BY created_at, id) AS row_number
  FROM locations
  WHERE slug IS NULL
)
UPDATE locations AS location
SET slug = CASE
  WHEN ranked.row_number = 1 AND lower(ranked.name) = 'lokasi utama'
    THEN 'lokasi-utama'
  WHEN ranked.row_number = 1 AND lower(ranked.name) = 'pasar kuliner'
    THEN 'pasar-kuliner'
  ELSE trim(both '-' FROM regexp_replace(lower(ranked.name), '[^a-z0-9]+', '-', 'g'))
    || '-' || left(ranked.id::text, 8)
END
FROM ranked_locations AS ranked
WHERE location.id = ranked.id;
ALTER TABLE locations ALTER COLUMN slug SET NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_locations_slug_unique ON locations(slug);

-- Slug otomatis untuk insert lokasi baru dari aplikasi (admin/owner).
CREATE OR REPLACE FUNCTION public.generate_location_slug()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  base_slug text;
  candidate text;
  suffix int := 2;
BEGIN
  IF NEW.slug IS NULL OR btrim(NEW.slug) = '' THEN
    base_slug := lower(btrim(coalesce(NEW.name, 'lokasi')));
    base_slug := regexp_replace(base_slug, '[^a-z0-9]+', '-', 'g');
    base_slug := regexp_replace(base_slug, '(^-+|-+$)', '', 'g');
    IF base_slug = '' THEN
      base_slug := 'lokasi';
    END IF;

    candidate := base_slug;
    WHILE EXISTS (
      SELECT 1 FROM public.locations l
      WHERE l.slug = candidate
        AND (TG_OP = 'INSERT' OR l.id <> NEW.id)
    ) LOOP
      candidate := base_slug || '-' || suffix::text;
      suffix := suffix + 1;
    END LOOP;

    NEW.slug := candidate;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_locations_generate_slug ON public.locations;
CREATE TRIGGER trg_locations_generate_slug
  BEFORE INSERT OR UPDATE OF name, slug ON public.locations
  FOR EACH ROW
  EXECUTE FUNCTION public.generate_location_slug();

-- 2. Kategori Menu
CREATE TABLE IF NOT EXISTS categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(100) NOT NULL,
  sort_order INT DEFAULT 0
);

-- 3. Katalog Menu
CREATE TABLE IF NOT EXISTS menus (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id UUID REFERENCES categories(id) ON DELETE SET NULL,
  name VARCHAR(150) NOT NULL,
  description TEXT,
  price NUMERIC(12, 2) NOT NULL CHECK (price >= 0),
  image_url TEXT,
  is_available BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 4. Variasi & Topping Menu
CREATE TABLE IF NOT EXISTS menu_toppings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  menu_id UUID REFERENCES menus(id) ON DELETE CASCADE,
  topping_name VARCHAR(100) NOT NULL,
  extra_price NUMERIC(12, 2) DEFAULT 0 CHECK (extra_price >= 0),
  is_available BOOLEAN DEFAULT TRUE
);

-- 5. Pengaturan Tarif Ongkir (Diatur Admin)
CREATE TABLE IF NOT EXISTS shipping_rates (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  zone_name VARCHAR(100) NOT NULL,
  fee NUMERIC(12, 2) NOT NULL CHECK (fee >= 0),
  is_active BOOLEAN DEFAULT TRUE
);

-- 6. Master Ojek Langganan Sekitar (Diatur Admin)
CREATE TABLE IF NOT EXISTS ojek_drivers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(100) NOT NULL,
  whatsapp_number VARCHAR(25) NOT NULL, -- Format: '6281234567890'
  vehicle_plate VARCHAR(30),
  is_online BOOLEAN DEFAULT FALSE,
  is_busy BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 7. Tabel Pesanan & Transaksi (Mendukung Monitoring Performa & Biaya Pengantaran)
CREATE TABLE IF NOT EXISTS orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_code VARCHAR(20) UNIQUE NOT NULL, -- Contoh: 'TKT-101'
  location_id UUID REFERENCES locations(id),
  ojek_id UUID REFERENCES ojek_drivers(id) ON DELETE SET NULL,
  order_source VARCHAR(20) NOT NULL CHECK (order_source IN ('WEB_QR', 'POS_WALKIN')),
  order_type VARCHAR(20) NOT NULL CHECK (order_type IN ('DELIVERY', 'PICKUP')),
  customer_name VARCHAR(100) NOT NULL,
  customer_whatsapp VARCHAR(25),
  delivery_address TEXT,
  delivery_lat DOUBLE PRECISION,
  delivery_lng DOUBLE PRECISION,
  shipping_fee NUMERIC(12, 2) DEFAULT 0 CHECK (shipping_fee >= 0),
  payment_method VARCHAR(20) NOT NULL CHECK (payment_method IN ('CASH', 'QRIS')),
  payment_status VARCHAR(20) DEFAULT 'PENDING'
    CHECK (payment_status IN ('PENDING', 'PAID', 'EXPIRED', 'FAILED', 'REFUNDED')),
  -- Integrasi Payment Gateway QRIS (Midtrans Sandbox/Production).
  payment_gateway VARCHAR(30),
  gateway_order_id VARCHAR(80),
  gateway_transaction_id VARCHAR(80),
  gateway_status VARCHAR(30),
  qr_string TEXT,
  qr_url TEXT,
  payment_expires_at TIMESTAMPTZ,
  paid_at TIMESTAMPTZ,
  gateway_payload JSONB,
  order_status VARCHAR(30) DEFAULT 'MENUNGGU_KONFIRMASI'
    CHECK (order_status IN ('MENUNGGU_KONFIRMASI', 'DIPROSES', 'DIANTAR', 'SELESAI', 'DITOLAK')),
  subtotal_amount NUMERIC(12, 2) NOT NULL CHECK (subtotal_amount >= 0), -- Pendapatan bersih produk & topping
  pb1_amount NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (pb1_amount >= 0),
  total_amount NUMERIC(12, 2) NOT NULL CHECK (total_amount >= 0),      -- subtotal + shipping_fee
  cash_received NUMERIC(12, 2) DEFAULT 0,
  cash_change NUMERIC(12, 2) DEFAULT 0,
  wa_receipt_sent BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  confirmed_at TIMESTAMPTZ,
  processed_at TIMESTAMPTZ,
  delivered_at TIMESTAMPTZ,
  completed_at TIMESTAMPTZ,
  rejected_at TIMESTAMPTZ,
  rejection_reason TEXT,
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Backfill kolom untuk project yang sudah memiliki tabel orders.
ALTER TABLE orders
  ADD COLUMN IF NOT EXISTS pb1_amount NUMERIC(12, 2) NOT NULL DEFAULT 0
  CHECK (pb1_amount >= 0);

-- Backfill kolom Payment Gateway QRIS (aman dijalankan berulang).
ALTER TABLE orders
  ADD COLUMN IF NOT EXISTS payment_gateway VARCHAR(30),
  ADD COLUMN IF NOT EXISTS gateway_order_id VARCHAR(80),
  ADD COLUMN IF NOT EXISTS gateway_transaction_id VARCHAR(80),
  ADD COLUMN IF NOT EXISTS gateway_status VARCHAR(30),
  ADD COLUMN IF NOT EXISTS qr_string TEXT,
  ADD COLUMN IF NOT EXISTS qr_url TEXT,
  ADD COLUMN IF NOT EXISTS payment_expires_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS paid_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS gateway_payload JSONB;

ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_payment_status_check;
ALTER TABLE orders
  ADD CONSTRAINT orders_payment_status_check
  CHECK (payment_status IN ('PENDING', 'PAID', 'EXPIRED', 'FAILED', 'REFUNDED'));

-- Status penolakan pesanan oleh kasir (dipakai aplikasi mobile).
ALTER TABLE orders
  ADD COLUMN IF NOT EXISTS rejected_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT;

ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_order_status_check;
ALTER TABLE orders
  ADD CONSTRAINT orders_order_status_check
  CHECK (order_status IN (
    'MENUNGGU_KONFIRMASI', 'DIPROSES', 'DIANTAR', 'SELESAI', 'DITOLAK'
  ));

-- 8. Detail Item Pesanan & Topping
CREATE TABLE IF NOT EXISTS order_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID REFERENCES orders(id) ON DELETE CASCADE,
  menu_id UUID REFERENCES menus(id),
  menu_name VARCHAR(150) NOT NULL,
  selected_toppings JSONB DEFAULT '[]'::jsonb,
  quantity INT NOT NULL CHECK (quantity > 0),
  unit_price NUMERIC(12, 2) NOT NULL CHECK (unit_price >= 0),
  subtotal NUMERIC(12, 2) NOT NULL CHECK (subtotal >= 0),
  item_note TEXT
);

-- 9. Versi Aplikasi (In-App Update Checker)
-- Satu baris = satu rilis per platform. Aplikasi membandingkan build number
-- lokal dengan version_code tertinggi yang is_active = TRUE.
CREATE TABLE IF NOT EXISTS app_versions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  platform TEXT NOT NULL DEFAULT 'android'
    CHECK (platform IN ('android', 'ios')),
  version_name TEXT NOT NULL,
  version_code INTEGER NOT NULL CHECK (version_code > 0),
  release_notes TEXT,
  apk_url TEXT,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  is_force_update BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT app_versions_platform_version_code_key
    UNIQUE (platform, version_code)
);

-- ============================================================================
-- Index untuk query laporan & tracking
-- ============================================================================
CREATE INDEX IF NOT EXISTS idx_menus_category ON menus(category_id);
CREATE INDEX IF NOT EXISTS idx_toppings_menu ON menu_toppings(menu_id);
CREATE INDEX IF NOT EXISTS idx_order_items_order ON order_items(order_id);
CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(order_status);
CREATE INDEX IF NOT EXISTS idx_orders_created_at ON orders(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_orders_whatsapp ON orders(customer_whatsapp);
CREATE INDEX IF NOT EXISTS idx_orders_location ON orders(location_id);
CREATE INDEX IF NOT EXISTS idx_orders_ojek ON orders(ojek_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_orders_gateway_order_id
  ON orders(gateway_order_id) WHERE gateway_order_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_orders_payment_status ON orders(payment_status);
CREATE INDEX IF NOT EXISTS idx_app_versions_latest
  ON app_versions(platform, version_code DESC) WHERE is_active = TRUE;

-- ============================================================================
-- Trigger updated_at otomatis (dipakai untuk monitoring kecepatan layanan)
-- ============================================================================
CREATE OR REPLACE FUNCTION set_updated_at()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS orders_set_updated_at ON orders;
CREATE TRIGGER orders_set_updated_at
  BEFORE UPDATE ON orders
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- 10. RLS, grants, and Realtime policies
-- Role admin/owner dibaca dari app_metadata.role pada JWT.
-- Order pelanggan anonim dibuat/dibaca melalui Edge Functions.

ALTER TABLE locations      ENABLE ROW LEVEL SECURITY;
ALTER TABLE categories     ENABLE ROW LEVEL SECURITY;
ALTER TABLE menus          ENABLE ROW LEVEL SECURITY;
ALTER TABLE menu_toppings  ENABLE ROW LEVEL SECURITY;
ALTER TABLE shipping_rates ENABLE ROW LEVEL SECURITY;
ALTER TABLE ojek_drivers   ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders         ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_items    ENABLE ROW LEVEL SECURITY;
ALTER TABLE app_versions   ENABLE ROW LEVEL SECURITY;

-- Grants mengatur akses ke tabel; RLS di bawah membatasi baris/operasi.
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
REVOKE ALL ON TABLE
  locations, categories, menus, menu_toppings, shipping_rates, ojek_drivers,
  orders, order_items, app_versions
FROM anon, authenticated;

GRANT SELECT ON TABLE
  locations, categories, menus, menu_toppings, shipping_rates, app_versions
TO anon;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE
  locations, categories, menus, menu_toppings, shipping_rates, ojek_drivers,
  orders, order_items, app_versions
TO authenticated, service_role;

-- Bersihkan kebijakan prototype lama sebelum memasang policy yang ketat.
DROP POLICY IF EXISTS "public_read_locations" ON locations;
DROP POLICY IF EXISTS "public_read_categories" ON categories;
DROP POLICY IF EXISTS "public_read_menus" ON menus;
DROP POLICY IF EXISTS "public_read_toppings" ON menu_toppings;
DROP POLICY IF EXISTS "public_read_shipping_rates" ON shipping_rates;
DROP POLICY IF EXISTS "public_read_available_menus" ON menus;
DROP POLICY IF EXISTS "public_read_all_menus" ON menus;
DROP POLICY IF EXISTS "public_read_available_toppings" ON menu_toppings;
DROP POLICY IF EXISTS "public_read_all_toppings" ON menu_toppings;
DROP POLICY IF EXISTS "public_read_ojek" ON ojek_drivers;
DROP POLICY IF EXISTS "public_read_orders" ON orders;
DROP POLICY IF EXISTS "public_read_order_items" ON order_items;
DROP POLICY IF EXISTS "admin_write_locations" ON locations;
DROP POLICY IF EXISTS "admin_write_categories" ON categories;
DROP POLICY IF EXISTS "admin_write_menus" ON menus;
DROP POLICY IF EXISTS "admin_write_toppings" ON menu_toppings;
DROP POLICY IF EXISTS "admin_write_shipping_rates" ON shipping_rates;
DROP POLICY IF EXISTS "admin_write_ojek" ON ojek_drivers;
DROP POLICY IF EXISTS "write_orders" ON orders;
DROP POLICY IF EXISTS "write_order_items" ON order_items;
DROP POLICY IF EXISTS "admin_manage_locations" ON locations;
DROP POLICY IF EXISTS "admin_manage_categories" ON categories;
DROP POLICY IF EXISTS "admin_manage_menus" ON menus;
DROP POLICY IF EXISTS "admin_manage_toppings" ON menu_toppings;
DROP POLICY IF EXISTS "admin_manage_shipping_rates" ON shipping_rates;
DROP POLICY IF EXISTS "admin_manage_ojek" ON ojek_drivers;
DROP POLICY IF EXISTS "admin_manage_orders" ON orders;
DROP POLICY IF EXISTS "admin_manage_order_items" ON order_items;
DROP POLICY IF EXISTS "owner_read_orders" ON orders;
DROP POLICY IF EXISTS "owner_read_order_items" ON order_items;
DROP POLICY IF EXISTS "public_read_active_app_versions" ON app_versions;
DROP POLICY IF EXISTS "admin_manage_app_versions" ON app_versions;
DROP POLICY IF EXISTS "owner_manage_locations" ON locations;
DROP POLICY IF EXISTS "owner_manage_shipping_rates" ON shipping_rates;
DROP POLICY IF EXISTS "owner_manage_ojek" ON ojek_drivers;

-- Data yang memang diperlukan untuk menampilkan katalog publik.
-- Menu & topping dibaca lengkap (termasuk yang habis) agar pelanggan melihat
-- status "Stok habis" dan perubahan stok realtime tetap terkirim.
CREATE POLICY "public_read_locations"
  ON locations FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "public_read_categories"
  ON categories FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "public_read_all_menus"
  ON menus FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "public_read_all_toppings"
  ON menu_toppings FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "public_read_active_shipping_rates"
  ON shipping_rates FOR SELECT TO anon, authenticated USING (is_active = true);
CREATE POLICY "public_read_active_app_versions"
  ON app_versions FOR SELECT TO anon, authenticated USING (is_active = true);

-- Admin dapat mengelola seluruh data operasional.
CREATE POLICY "admin_manage_locations"
  ON locations FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
CREATE POLICY "admin_manage_categories"
  ON categories FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
CREATE POLICY "admin_manage_menus"
  ON menus FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
CREATE POLICY "admin_manage_toppings"
  ON menu_toppings FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
CREATE POLICY "admin_manage_shipping_rates"
  ON shipping_rates FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
CREATE POLICY "admin_manage_ojek"
  ON ojek_drivers FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
CREATE POLICY "admin_manage_orders"
  ON orders FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
CREATE POLICY "admin_manage_order_items"
  ON order_items FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
CREATE POLICY "admin_manage_app_versions"
  ON app_versions FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

-- Owner hanya dapat membaca data yang dibutuhkan untuk laporan.
CREATE POLICY "owner_read_orders"
  ON orders FOR SELECT TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');
CREATE POLICY "owner_read_order_items"
  ON order_items FOR SELECT TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');
-- Owner dapat mengelola lokasi, tarif ongkir, dan ojek (paritas dengan admin).
CREATE POLICY "owner_manage_locations"
  ON locations FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');
CREATE POLICY "owner_manage_shipping_rates"
  ON shipping_rates FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');
CREATE POLICY "owner_manage_ojek"
  ON ojek_drivers FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');

-- Realtime untuk aplikasi internal. RLS tetap membatasi baris yang diterima.
DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE orders;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE order_items;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE menus;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE menu_toppings;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE categories;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE shipping_rates;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE locations;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE ojek_drivers;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- 11. Atomic ticket code generator (TKT-101, TKT-102, ...)
create sequence if not exists public.ticket_code_seq start with 101;

-- Selaraskan sequence dengan data yang sudah ada agar tidak terjadi bentrok
-- ketika fungsi dipasang pada database yang sudah berisi pesanan.
do $$
declare
  max_sequence integer;
begin
  select coalesce(
           max((regexp_match(ticket_code, '^TKT-([0-9]+)$'))[1]::integer),
           100
         )
    into max_sequence
    from public.orders
   where ticket_code ~ '^TKT-[0-9]+$';

  -- Argumen `false` berarti nilai berikutnya dari nextval() adalah
  -- max_sequence + 1.
  perform setval('public.ticket_code_seq', greatest(max_sequence, 100) + 1, false);
end;
$$;

create or replace function public.next_ticket_code()
returns text
language sql
security definer
set search_path = public
as $$
  select 'TKT-' || nextval('public.ticket_code_seq')::text;
$$;

comment on function public.next_ticket_code() is
  'Menghasilkan kode tiket berikutnya secara atomik, mis. TKT-101.';

grant usage, select on sequence public.ticket_code_seq to anon, authenticated;
grant execute on function public.next_ticket_code() to anon, authenticated;

-- Metadata kolom pembayaran untuk integrasi gateway QRIS.
COMMENT ON COLUMN orders.payment_gateway IS 'Penyedia pembayaran: MIDTRANS atau MOCK (mode demo).';
COMMENT ON COLUMN orders.gateway_order_id IS 'order_id yang dikirim ke gateway; dipakai untuk mencocokkan webhook.';
COMMENT ON COLUMN orders.gateway_status IS 'Status mentah gateway pembayaran.';
COMMENT ON COLUMN orders.qr_string IS 'Payload QRIS (EMVCo) untuk dirender menjadi QR.';
COMMENT ON COLUMN orders.qr_url IS 'URL gambar QR dari gateway bila tersedia.';