-- ============================================================================
-- Lapak Jajanan — Skema Database Supabase (PostgreSQL)
-- Sumber: PRD bagian 4. Jalankan file ini lebih dulu di SQL Editor Supabase.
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
  payment_status VARCHAR(20) DEFAULT 'PENDING' CHECK (payment_status IN ('PENDING', 'PAID')),
  order_status VARCHAR(30) DEFAULT 'MENUNGGU_KONFIRMASI'
    CHECK (order_status IN ('MENUNGGU_KONFIRMASI', 'DIPROSES', 'DIANTAR', 'SELESAI', 'DITOLAK')),
  subtotal_amount NUMERIC(12, 2) NOT NULL CHECK (subtotal_amount >= 0), -- Pendapatan bersih produk & topping
  pb1_amount NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (pb1_amount >= 0),
  total_amount NUMERIC(12, 2) NOT NULL CHECK (total_amount >= 0),      -- subtotal + PB1 + shipping_fee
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

CREATE TABLE IF NOT EXISTS driver_assignments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  driver_id UUID NOT NULL REFERENCES ojek_drivers(id) ON DELETE RESTRICT,
  status TEXT NOT NULL DEFAULT 'PENDING'
    CHECK (status IN ('PENDING', 'ACCEPTED', 'REJECTED', 'CANCELLED')),
  start_idempotency_key TEXT,
  respond_idempotency_key TEXT,
  respond_response TEXT CHECK (respond_response IN ('ACCEPTED', 'REJECTED')),
  cancel_idempotency_key TEXT,
  cancel_requested_assignment_id UUID,
  rejection_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  responded_at TIMESTAMPTZ,
  cancelled_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS order_status_idempotency (
  idempotency_key TEXT PRIMARY KEY,
  order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  next_status TEXT NOT NULL,
  rejection_reason TEXT,
  result JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Backfill kolom untuk project yang sudah memiliki tabel orders.
ALTER TABLE orders
  ADD COLUMN IF NOT EXISTS pb1_amount NUMERIC(12, 2) NOT NULL DEFAULT 0
  CHECK (pb1_amount >= 0);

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
CREATE INDEX IF NOT EXISTS idx_driver_assignments_order ON driver_assignments(order_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_driver_assignments_driver ON driver_assignments(driver_id, created_at DESC);
CREATE UNIQUE INDEX IF NOT EXISTS uq_driver_assignments_active_order
  ON driver_assignments(order_id) WHERE status IN ('PENDING', 'ACCEPTED');
CREATE UNIQUE INDEX IF NOT EXISTS uq_driver_assignments_active_driver
  ON driver_assignments(driver_id) WHERE status IN ('PENDING', 'ACCEPTED');
CREATE UNIQUE INDEX IF NOT EXISTS uq_driver_assignments_start_key
  ON driver_assignments(start_idempotency_key)
  WHERE start_idempotency_key IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_driver_assignments_respond_key
  ON driver_assignments(respond_idempotency_key)
  WHERE respond_idempotency_key IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS uq_driver_assignments_cancel_key
  ON driver_assignments(cancel_idempotency_key)
  WHERE cancel_idempotency_key IS NOT NULL;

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
