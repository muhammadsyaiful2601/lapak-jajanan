-- ============================================================================
-- Lapak Jajanan — Skema Database Supabase (BASELINE TUNGGAL / IDEMPOTEN)
-- ============================================================================
-- File TUNGKAL ini adalah sumber kebenaran skema proyek. Untuk database BARU,
-- jalankan file ini melalui Supabase SQL Editor. Untuk database yang sudah
-- menggunakan Supabase CLI, terapkan migrasi `supabase/migrations/`
-- `20261225000002_initial_schema.sql` (identik dengan file ini).
--
-- Cakupan:
--   - 12 tabel: locations, categories, menus, menu_toppings, ojek_drivers,
--     orders, order_items, app_versions, store_settings, rate_limits,
--     payment_audit_logs, device_tokens.
--   - Index, trigger, fungsi database, RLS, grants, Realtime, pg_cron.
--   - Storage bucket & policy: menu-images dan notification-sounds.
--   - Fungsi: generate_location_slug, next_ticket_code, check_rate_limit,
--     create_online_order, expire_pending_qris_orders, get_order_push_tokens.
--
-- Aman dijalankan di database baru dari nol ATAHU diulang (idempotent):
--   - Tabel/index memakai IF NOT EXISTS, fungsi CREATE OR REPLACE.
--   - Policy/menu bucket memakai DROP IF EXISTS + CREATE, bucket ON CONFLICT.
--   - Tidak menghapus data aplikasi. Tabel legacy `shipping_rates` (mode
--     ongkir zona, sudah tidak dipakai) tetap dipertahankan bila masih ada.
--
-- Perubahan struktur ke depan: buat file migrasi BARU di
-- supabase/migrations/ (jangan edit baseline ini untuk perubahan baru).
-- File seed data (seed_dev.sql) dijalankan terpisah hanya untuk development/UAT.

-- ============================================================================
-- BASELINE IDEMPOTEN — aman dijalankan di database baru dari nol atau diulang.
-- (Tidak menghapus data aplikasi atau tabel legacy.)
-- ============================================================================

-- ============================================================================
-- 1. EXTENSION
-- ============================================================================
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ============================================================================
-- 2. TABEL
-- ============================================================================

-- 2.1 Lokasi Operasional
CREATE TABLE IF NOT EXISTS public.locations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug VARCHAR(80) NOT NULL,
  name VARCHAR(100) NOT NULL,
  address TEXT,
  open_time TIME NOT NULL,
  close_time TIME NOT NULL,
  is_open BOOLEAN NOT NULL DEFAULT TRUE,
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  is_deleted BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2.2 Kategori Menu
CREATE TABLE IF NOT EXISTS public.categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(100) NOT NULL,
  sort_order INT DEFAULT 0
);

-- 2.3 Katalog Menu
CREATE TABLE IF NOT EXISTS public.menus (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  category_id UUID REFERENCES public.categories(id) ON DELETE SET NULL,
  name VARCHAR(150) NOT NULL,
  description TEXT,
  price NUMERIC(12, 2) NOT NULL CHECK (price >= 0),
  image_url TEXT,
  is_available BOOLEAN DEFAULT TRUE,
  is_deleted BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2.4 Variasi & Topping Menu
CREATE TABLE IF NOT EXISTS public.menu_toppings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  menu_id UUID REFERENCES public.menus(id) ON DELETE CASCADE,
  topping_name VARCHAR(100) NOT NULL,
  extra_price NUMERIC(12, 2) DEFAULT 0 CHECK (extra_price >= 0),
  is_available BOOLEAN DEFAULT TRUE
);

-- 2.5 Master Ojek Langganan
CREATE TABLE IF NOT EXISTS public.ojek_drivers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(100) NOT NULL,
  whatsapp_number VARCHAR(25) NOT NULL,
  vehicle_plate VARCHAR(30),
  is_online BOOLEAN DEFAULT FALSE,
  is_busy BOOLEAN DEFAULT FALSE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2.6 Pesanan & Transaksi
CREATE TABLE IF NOT EXISTS public.orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ticket_code VARCHAR(20) UNIQUE NOT NULL,
  location_id UUID REFERENCES public.locations(id),
  ojek_id UUID REFERENCES public.ojek_drivers(id) ON DELETE SET NULL,
  order_source VARCHAR(20) NOT NULL
    CHECK (order_source IN ('WEB_QR', 'POS_WALKIN')),
  order_type VARCHAR(20) NOT NULL
    CHECK (order_type IN ('DELIVERY', 'PICKUP')),
  customer_name VARCHAR(100) NOT NULL,
  customer_whatsapp VARCHAR(25),
  delivery_address TEXT,
  delivery_lat DOUBLE PRECISION,
  delivery_lng DOUBLE PRECISION,
  distance_km NUMERIC(6, 2),
  estimated_minutes INT,
  shipping_fee NUMERIC(12, 2) DEFAULT 0 CHECK (shipping_fee >= 0),
  payment_method VARCHAR(20) NOT NULL
    CHECK (payment_method IN ('CASH', 'QRIS')),
  payment_status VARCHAR(20) DEFAULT 'PENDING'
    CHECK (payment_status IN ('PENDING', 'PAID', 'EXPIRED', 'FAILED', 'REFUNDED')),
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
  subtotal_amount NUMERIC(12, 2) NOT NULL CHECK (subtotal_amount >= 0),
  pb1_amount NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (pb1_amount >= 0),
  total_amount NUMERIC(12, 2) NOT NULL CHECK (total_amount >= 0),
  cash_received NUMERIC(12, 2) DEFAULT 0,
  cash_change NUMERIC(12, 2) DEFAULT 0,
  wa_receipt_sent BOOLEAN DEFAULT FALSE,
  payment_proof_url TEXT,
  tracking_token VARCHAR(64) NOT NULL
    DEFAULT encode(gen_random_bytes(24), 'hex'),
  created_at TIMESTAMPTZ DEFAULT NOW(),
  confirmed_at TIMESTAMPTZ,
  processed_at TIMESTAMPTZ,
  delivered_at TIMESTAMPTZ,
  completed_at TIMESTAMPTZ,
  rejected_at TIMESTAMPTZ,
  rejection_reason TEXT,
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2.7 Detail Item Pesanan & Topping
CREATE TABLE IF NOT EXISTS public.order_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID REFERENCES public.orders(id) ON DELETE CASCADE,
  menu_id UUID REFERENCES public.menus(id) ON DELETE NO ACTION,
  menu_name VARCHAR(150) NOT NULL,
  selected_toppings JSONB DEFAULT '[]'::JSONB,
  quantity INT NOT NULL CHECK (quantity > 0),
  unit_price NUMERIC(12, 2) NOT NULL CHECK (unit_price >= 0),
  subtotal NUMERIC(12, 2) NOT NULL CHECK (subtotal >= 0),
  item_note TEXT
);

-- 2.8 Versi Aplikasi (jalur update Supabase opsional)
CREATE TABLE IF NOT EXISTS public.app_versions (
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

-- 2.9 Pengaturan Toko (notifikasi pesanan & ongkir per kilometer)
CREATE TABLE IF NOT EXISTS public.store_settings (
  id SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  order_sound_url TEXT,
  order_sound_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  delivery_base_fee INTEGER NOT NULL DEFAULT 2000,
  delivery_fee_per_km INTEGER NOT NULL DEFAULT 2000,
  delivery_distance_multiplier NUMERIC(3, 2) NOT NULL DEFAULT 1.00,
  delivery_max_km NUMERIC(5, 2) NOT NULL DEFAULT 10.00,
  delivery_pricing_mode TEXT NOT NULL DEFAULT 'per_km'
    CHECK (delivery_pricing_mode IN ('per_km', 'per_zone')),
  whatsapp_number VARCHAR(25),
  payment_gateway_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  qr_image_url TEXT
);

-- 2.10 Rate Limit (dipakai Edge Function)
CREATE TABLE IF NOT EXISTS public.rate_limits (
  key TEXT PRIMARY KEY,
  window_start TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  count INT NOT NULL DEFAULT 1
);

-- 2.11 Audit Log Pembayaran
CREATE TABLE IF NOT EXISTS public.payment_audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID REFERENCES public.orders(id) ON DELETE CASCADE,
  ticket_code VARCHAR(20) NOT NULL,
  action VARCHAR(50) NOT NULL,
  actor_id UUID,
  actor_email TEXT,
  actor_role TEXT,
  client_ip TEXT,
  metadata JSONB NOT NULL DEFAULT '{}'::JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2.12 Token FCM Perangkat (push notification pesanan baru)
CREATE TABLE IF NOT EXISTS public.device_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  fcm_token TEXT NOT NULL UNIQUE,
  platform TEXT NOT NULL CHECK (platform IN ('android', 'ios')),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.store_settings
  ADD COLUMN IF NOT EXISTS payment_gateway_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS qr_image_url TEXT;

ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS payment_proof_url TEXT;

-- Pastikan kolom yang dipakai aplikasi tersedia walau tabelnya sudah ada.
ALTER TABLE public.locations
  ADD COLUMN IF NOT EXISTS latitude DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS longitude DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS is_deleted BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.menus
  ADD COLUMN IF NOT EXISTS is_deleted BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS ojek_id UUID REFERENCES public.ojek_drivers(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS delivery_lat DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS delivery_lng DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS distance_km NUMERIC(6, 2),
  ADD COLUMN IF NOT EXISTS estimated_minutes INT;

ALTER TABLE public.order_items
  ADD COLUMN IF NOT EXISTS menu_id UUID;
ALTER TABLE public.order_items
  DROP CONSTRAINT IF EXISTS order_items_menu_id_fkey;
ALTER TABLE public.order_items
  ADD CONSTRAINT order_items_menu_id_fkey
  FOREIGN KEY (menu_id) REFERENCES public.menus(id) ON DELETE NO ACTION;

ALTER TABLE public.store_settings
  ADD COLUMN IF NOT EXISTS delivery_base_fee INTEGER NOT NULL DEFAULT 2000,
  ADD COLUMN IF NOT EXISTS delivery_fee_per_km INTEGER NOT NULL DEFAULT 2000,
  ADD COLUMN IF NOT EXISTS delivery_max_km NUMERIC(5, 2) NOT NULL DEFAULT 10.00,
  ADD COLUMN IF NOT EXISTS delivery_distance_multiplier NUMERIC(3, 2) NOT NULL DEFAULT 1.00,
  ADD COLUMN IF NOT EXISTS delivery_pricing_mode TEXT NOT NULL DEFAULT 'per_km'
    CHECK (delivery_pricing_mode IN ('per_km', 'per_zone')),
  ADD COLUMN IF NOT EXISTS order_sound_url TEXT,
  ADD COLUMN IF NOT EXISTS order_sound_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS whatsapp_number VARCHAR(25);

INSERT INTO public.store_settings (id, payment_gateway_enabled)
VALUES (1, TRUE)
ON CONFLICT (id) DO NOTHING;

-- Metadata kolom penting.
COMMENT ON COLUMN public.locations.latitude IS
  'Koordinat lintang lokasi gerai (diatur admin via map picker).';
COMMENT ON COLUMN public.locations.longitude IS
  'Koordinat bujur lokasi gerai (diatur admin via map picker).';
COMMENT ON COLUMN public.locations.is_deleted IS
  'Soft delete lokasi operasional. TRUE = lokasi dihapus dan tidak ditampilkan di aplikasi/checkout.';
COMMENT ON COLUMN public.menus.is_deleted IS
  'Soft delete menu. TRUE = menu disembunyikan dari katalog tanpa menghapus riwayat/keranjang.';
COMMENT ON COLUMN public.store_settings.delivery_base_fee IS
  'Tarif 1 km pertama / minimum pengantaran (Rp).';
COMMENT ON COLUMN public.store_settings.delivery_fee_per_km IS
  'Tarif ongkir tiap kilometer berikutnya (Rp/km).';
COMMENT ON COLUMN public.store_settings.delivery_distance_multiplier IS
  'Faktor koreksi rute jalan dari Haversine (default 1.00).';
COMMENT ON COLUMN public.store_settings.delivery_max_km IS
  'Batas radius pengantaran maksimum (km).';
COMMENT ON COLUMN public.orders.tracking_token IS
  'Token rahasia acak (>=128-bit) untuk URL pelacakan /track/:trackingToken.';
COMMENT ON COLUMN public.orders.payment_gateway IS
  'Penyedia pembayaran: MIDTRANS atau MOCK (mode demo).';
COMMENT ON COLUMN public.orders.gateway_order_id IS
  'order_id yang dikirim ke gateway; dipakai untuk mencocokkan webhook.';
COMMENT ON COLUMN public.orders.gateway_status IS
  'Status mentah gateway pembayaran.';
COMMENT ON COLUMN public.orders.qr_string IS
  'Payload QRIS (EMVCo) untuk dirender menjadi QR.';
COMMENT ON COLUMN public.orders.qr_url IS
  'URL gambar QR dari gateway bila tersedia.';
COMMENT ON TABLE public.device_tokens IS
  'Token FCM per perangkat staf untuk mengirim push notification pesanan baru.';

-- ============================================================================
-- 3. INDEX
-- ============================================================================
CREATE UNIQUE INDEX IF NOT EXISTS idx_locations_slug_unique
  ON public.locations(slug);

CREATE INDEX IF NOT EXISTS idx_menus_category ON public.menus(category_id);
CREATE INDEX IF NOT EXISTS idx_toppings_menu ON public.menu_toppings(menu_id);
CREATE INDEX IF NOT EXISTS idx_order_items_order ON public.order_items(order_id);

CREATE INDEX IF NOT EXISTS idx_orders_status ON public.orders(order_status);
CREATE INDEX IF NOT EXISTS idx_orders_created_at ON public.orders(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_orders_whatsapp ON public.orders(customer_whatsapp);
CREATE INDEX IF NOT EXISTS idx_orders_location ON public.orders(location_id);
CREATE INDEX IF NOT EXISTS idx_orders_ojek ON public.orders(ojek_id);
CREATE UNIQUE INDEX IF NOT EXISTS idx_orders_gateway_order_id
  ON public.orders(gateway_order_id)
  WHERE gateway_order_id IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_orders_tracking_token_unique
  ON public.orders(tracking_token);
CREATE INDEX IF NOT EXISTS idx_orders_payment_status ON public.orders(payment_status);

-- Index parsial untuk job kedaluwarsa QRIS.
CREATE INDEX IF NOT EXISTS idx_orders_qris_pending_expiry
  ON public.orders(payment_expires_at)
  WHERE payment_method = 'QRIS' AND payment_status = 'PENDING';

CREATE INDEX IF NOT EXISTS idx_payment_audit_logs_order
  ON public.payment_audit_logs(order_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_app_versions_latest
  ON public.app_versions(platform, version_code DESC)
  WHERE is_active = TRUE;

CREATE INDEX IF NOT EXISTS idx_device_tokens_user_id
  ON public.device_tokens(user_id);

-- ============================================================================
-- 4. FUNGSI & TRIGGER
-- ============================================================================

-- 4.1 Slug otomatis untuk lokasi baru (admin/owner).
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

-- 4.2 Trigger updated_at otomatis.
CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS orders_set_updated_at ON public.orders;
CREATE TRIGGER orders_set_updated_at
  BEFORE UPDATE ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS device_tokens_set_updated_at ON public.device_tokens;
CREATE TRIGGER device_tokens_set_updated_at
  BEFORE UPDATE ON public.device_tokens
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- 4.3 Generator kode tiket atomik (TKT-101, TKT-102, ...).
CREATE SEQUENCE IF NOT EXISTS public.ticket_code_seq START WITH 101;

-- Selaraskan sequence dengan data yang sudah ada (relevan saat script
-- dijalankan pada database yang berisi pesanan).
DO $$
DECLARE
  max_sequence integer;
BEGIN
  SELECT COALESCE(
           MAX((regexp_match(ticket_code, '^TKT-([0-9]+)$'))[1]::integer),
           100
         )
    INTO max_sequence
    FROM public.orders
   WHERE ticket_code ~ '^TKT-[0-9]+$';

  PERFORM setval(
    'public.ticket_code_seq',
    GREATEST(max_sequence, 100) + 1,
    false
  );
END
$$;

CREATE OR REPLACE FUNCTION public.next_ticket_code()
RETURNS text
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT 'TKT-' || nextval('public.ticket_code_seq')::text;
$$;

COMMENT ON FUNCTION public.next_ticket_code() IS
  'Menghasilkan kode tiket berikutnya secara atomik, mis. TKT-101.';

REVOKE ALL ON FUNCTION public.next_ticket_code() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.next_ticket_code() TO anon, authenticated;
GRANT USAGE, SELECT ON SEQUENCE public.ticket_code_seq TO anon, authenticated;

-- 4.4 Rate limiting atomik.
CREATE OR REPLACE FUNCTION public.check_rate_limit(
  p_key TEXT,
  p_window_seconds INT DEFAULT 60,
  p_max_requests INT DEFAULT 10
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_now TIMESTAMPTZ := NOW();
  v_window INTERVAL := make_interval(secs => GREATEST(p_window_seconds, 1));
  v_record public.rate_limits%ROWTYPE;
  v_retry_after INT := 0;
BEGIN
  INSERT INTO public.rate_limits AS rl (key, window_start, count)
  VALUES (p_key, v_now, 1)
  ON CONFLICT (key) DO UPDATE
  SET
    window_start = CASE
      WHEN rl.window_start + v_window <= v_now THEN v_now
      ELSE rl.window_start
    END,
    count = CASE
      WHEN rl.window_start + v_window <= v_now THEN 1
      ELSE rl.count + 1
    END
  RETURNING * INTO v_record;

  IF v_record.count > p_max_requests THEN
    v_retry_after := GREATEST(
      1,
      CEIL(EXTRACT(EPOCH FROM ((v_record.window_start + v_window) - v_now)))::INT
    );
    RETURN jsonb_build_object(
      'allowed', FALSE,
      'count', v_record.count,
      'remaining', 0,
      'retry_after', v_retry_after
    );
  END IF;

  RETURN jsonb_build_object(
    'allowed', TRUE,
    'count', v_record.count,
    'remaining', GREATEST(p_max_requests - v_record.count, 0),
    'retry_after', 0
  );
END;
$$;

REVOKE ALL ON FUNCTION public.check_rate_limit(TEXT, INT, INT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_rate_limit(TEXT, INT, INT)
  TO service_role;

-- 4.5 Pembuatan order + order_items secara atomik (dipanggil Edge Function).
CREATE OR REPLACE FUNCTION public.create_online_order(payload JSONB)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order_id UUID;
  v_ticket_code VARCHAR(20);
  v_tracking_token VARCHAR(64);
  v_items JSONB;
BEGIN
  IF payload IS NULL OR jsonb_typeof(payload) <> 'object' THEN
    RAISE EXCEPTION 'Payload order tidak valid.' USING ERRCODE = '22023';
  END IF;

  v_items := payload -> 'items';
  IF v_items IS NULL OR jsonb_typeof(v_items) <> 'array' OR jsonb_array_length(v_items) = 0 THEN
    RAISE EXCEPTION 'Daftar item pesanan tidak boleh kosong.' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.orders (
    ticket_code,
    location_id,
    order_source,
    order_type,
    customer_name,
    customer_whatsapp,
    delivery_address,
    delivery_lat,
    delivery_lng,
    distance_km,
    estimated_minutes,
    shipping_fee,
    payment_method,
    payment_status,
    order_status,
    subtotal_amount,
    pb1_amount,
    total_amount,
    payment_gateway,
    gateway_order_id,
    gateway_status
  )
  VALUES (
    payload ->> 'ticket_code',
    (payload ->> 'location_id')::UUID,
    COALESCE(payload ->> 'order_source', 'WEB_QR'),
    payload ->> 'order_type',
    payload ->> 'customer_name',
    payload ->> 'customer_whatsapp',
    payload ->> 'delivery_address',
    CASE
      WHEN payload ? 'delivery_lat' AND jsonb_typeof(payload -> 'delivery_lat') = 'number'
        THEN (payload ->> 'delivery_lat')::DOUBLE PRECISION
      ELSE NULL
    END,
    CASE
      WHEN payload ? 'delivery_lng' AND jsonb_typeof(payload -> 'delivery_lng') = 'number'
        THEN (payload ->> 'delivery_lng')::DOUBLE PRECISION
      ELSE NULL
    END,
    CASE
      WHEN payload ? 'distance_km' AND jsonb_typeof(payload -> 'distance_km') = 'number'
        THEN (payload ->> 'distance_km')::NUMERIC(6, 2)
      ELSE NULL
    END,
    CASE
      WHEN payload ? 'estimated_minutes' AND jsonb_typeof(payload -> 'estimated_minutes') = 'number'
        THEN (payload ->> 'estimated_minutes')::INT
      ELSE NULL
    END,
    COALESCE((payload ->> 'shipping_fee')::NUMERIC(12, 2), 0),
    payload ->> 'payment_method',
    COALESCE(payload ->> 'payment_status', 'PENDING'),
    COALESCE(payload ->> 'order_status', 'MENUNGGU_KONFIRMASI'),
    (payload ->> 'subtotal_amount')::NUMERIC(12, 2),
    COALESCE((payload ->> 'pb1_amount')::NUMERIC(12, 2), 0),
    (payload ->> 'total_amount')::NUMERIC(12, 2),
    payload ->> 'payment_gateway',
    payload ->> 'gateway_order_id',
    payload ->> 'gateway_status'
  )
  RETURNING id, ticket_code, tracking_token
  INTO v_order_id, v_ticket_code, v_tracking_token;

  INSERT INTO public.order_items (
    order_id,
    menu_id,
    menu_name,
    selected_toppings,
    quantity,
    unit_price,
    subtotal,
    item_note
  )
  SELECT
    v_order_id,
    (item ->> 'menu_id')::UUID,
    item ->> 'menu_name',
    COALESCE(item -> 'selected_toppings', '[]'::JSONB),
    (item ->> 'quantity')::INT,
    (item ->> 'unit_price')::NUMERIC(12, 2),
    (item ->> 'subtotal')::NUMERIC(12, 2),
    item ->> 'item_note'
  FROM jsonb_array_elements(v_items) AS item;

  RETURN jsonb_build_object(
    'id', v_order_id,
    'ticket_code', v_ticket_code,
    'tracking_token', v_tracking_token
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_online_order(JSONB)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_online_order(JSONB)
  TO service_role;

-- 4.6 Kedaluwarsa pembayaran QRIS otomatis.
--     Hanya payment_status yang diubah; order_status sengaja tidak diubah
--     agar jejak audit membedakan kedaluwarsa otomatis vs ditolak kasir.
CREATE OR REPLACE FUNCTION public.expire_pending_qris_orders()
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_expired_count INT := 0;
BEGIN
  UPDATE public.orders
  SET
    payment_status = 'EXPIRED',
    gateway_status = CASE
      WHEN gateway_status IS NULL OR gateway_status IN ('pending', 'creating')
        THEN 'expire'
      ELSE gateway_status
    END
  WHERE payment_method = 'QRIS'
    AND payment_status = 'PENDING'
    AND payment_expires_at IS NOT NULL
    AND payment_expires_at < NOW();

  GET DIAGNOSTICS v_expired_count = ROW_COUNT;
  RETURN v_expired_count;
END;
$$;

REVOKE ALL ON FUNCTION public.expire_pending_qris_orders()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.expire_pending_qris_orders()
  TO service_role;

-- 4.7 Token FCM staf untuk Edge Function (service_role saja).
CREATE OR REPLACE FUNCTION public.get_order_push_tokens()
RETURNS TABLE (fcm_token TEXT, platform TEXT, route TEXT)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    dt.fcm_token,
    dt.platform,
    CASE
      WHEN LOWER(COALESCE(u.raw_app_meta_data ->> 'role', '')) = 'owner' THEN '/owner'
      ELSE '/admin/orders'
    END AS route
  FROM public.device_tokens dt
  JOIN auth.users u ON u.id = dt.user_id
  WHERE LOWER(COALESCE(u.raw_app_meta_data ->> 'role', '')) IN ('admin', 'kasir', 'owner')
$$;

REVOKE ALL ON FUNCTION public.get_order_push_tokens() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_order_push_tokens() TO service_role;

-- ============================================================================
-- 5. RLS, GRANTS, DAN POLICY
-- ============================================================================

ALTER TABLE public.locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.menus ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.menu_toppings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ojek_drivers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.store_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.rate_limits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payment_audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;

-- Grants schema & tabel.
GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;

-- Katalog publik: anon hanya SELECT; staf terautentikasi mengikuti RLS.
REVOKE ALL ON TABLE
  public.locations,
  public.categories,
  public.menus,
  public.menu_toppings,
  public.app_versions
FROM anon, authenticated;

GRANT SELECT ON TABLE
  public.locations,
  public.categories,
  public.menus,
  public.menu_toppings,
  public.app_versions
TO anon;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE
  public.locations,
  public.categories,
  public.menus,
  public.menu_toppings,
  public.app_versions
TO authenticated, service_role;

-- Tabel internal (tidak boleh diakses anon).
REVOKE ALL ON TABLE
  public.ojek_drivers,
  public.orders,
  public.order_items
FROM anon, authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE
  public.ojek_drivers,
  public.orders,
  public.order_items
TO authenticated, service_role;

-- store_settings: baca publik untuk checkout, tulis khusus staf (admin/owner) via RLS.
REVOKE ALL ON TABLE public.store_settings FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.store_settings TO anon;
GRANT SELECT, INSERT, UPDATE ON TABLE public.store_settings
  TO authenticated, service_role;

-- Tabel khusus service role (Edge Functions).
REVOKE ALL ON TABLE public.rate_limits, public.payment_audit_logs
  FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.rate_limits, public.payment_audit_logs
  TO service_role;

-- device_tokens: tiap user login hanya mengelola token miliknya sendiri.
REVOKE ALL ON TABLE public.device_tokens FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.device_tokens
  TO authenticated;
GRANT ALL ON TABLE public.device_tokens TO service_role;

-- ---------------------------------------------------------------------------
-- 5.1 locations
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "public_read_locations" ON public.locations;
CREATE POLICY "public_read_locations"
  ON public.locations FOR SELECT TO anon, authenticated
  USING (is_deleted = FALSE);
DROP POLICY IF EXISTS "admin_manage_locations" ON public.locations;
CREATE POLICY "admin_manage_locations"
  ON public.locations FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
DROP POLICY IF EXISTS "owner_manage_locations" ON public.locations;
CREATE POLICY "owner_manage_locations"
  ON public.locations FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');

-- ---------------------------------------------------------------------------
-- 5.2 categories
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "public_read_categories" ON public.categories;
CREATE POLICY "public_read_categories"
  ON public.categories FOR SELECT TO anon, authenticated
  USING (true);
DROP POLICY IF EXISTS "admin_manage_categories" ON public.categories;
CREATE POLICY "admin_manage_categories"
  ON public.categories FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

-- ---------------------------------------------------------------------------
-- 5.3 menus (semua menu termasuk stok habis tetap terbaca untuk label)
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "public_read_all_menus" ON public.menus;
CREATE POLICY "public_read_all_menus"
  ON public.menus FOR SELECT TO anon, authenticated
  USING (is_deleted = FALSE);
DROP POLICY IF EXISTS "admin_manage_menus" ON public.menus;
CREATE POLICY "admin_manage_menus"
  ON public.menus FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

-- ---------------------------------------------------------------------------
-- 5.4 menu_toppings
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "public_read_all_toppings" ON public.menu_toppings;
CREATE POLICY "public_read_all_toppings"
  ON public.menu_toppings FOR SELECT TO anon, authenticated
  USING (true);
DROP POLICY IF EXISTS "admin_manage_toppings" ON public.menu_toppings;
CREATE POLICY "admin_manage_toppings"
  ON public.menu_toppings FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

-- ---------------------------------------------------------------------------
-- 5.5 ojek_drivers (tidak dibuka ke publik)
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "admin_manage_ojek" ON public.ojek_drivers;
CREATE POLICY "admin_manage_ojek"
  ON public.ojek_drivers FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
DROP POLICY IF EXISTS "owner_manage_ojek" ON public.ojek_drivers;
CREATE POLICY "owner_manage_ojek"
  ON public.ojek_drivers FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');
DROP POLICY IF EXISTS "staff_read_ojek" ON public.ojek_drivers;
CREATE POLICY "staff_read_ojek"
  ON public.ojek_drivers FOR SELECT TO authenticated
  USING (
    (SELECT auth.jwt() -> 'app_metadata' ->> 'role')
      IN ('admin', 'kasir', 'owner')
  );

-- ---------------------------------------------------------------------------
-- 5.6 orders (admin, kasir, owner)
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "admin_manage_orders" ON public.orders;
CREATE POLICY "admin_manage_orders"
  ON public.orders FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
DROP POLICY IF EXISTS "staff_read_orders" ON public.orders;
CREATE POLICY "staff_read_orders"
  ON public.orders FOR SELECT TO authenticated
  USING (
    (SELECT auth.jwt() -> 'app_metadata' ->> 'role')
      IN ('admin', 'kasir', 'owner')
  );
DROP POLICY IF EXISTS "staff_update_orders" ON public.orders;
CREATE POLICY "staff_update_orders"
  ON public.orders FOR UPDATE TO authenticated
  USING (
    (SELECT auth.jwt() -> 'app_metadata' ->> 'role')
      IN ('admin', 'kasir', 'owner')
  )
  WITH CHECK (
    (SELECT auth.jwt() -> 'app_metadata' ->> 'role')
      IN ('admin', 'kasir', 'owner')
  );
DROP POLICY IF EXISTS "owner_read_orders" ON public.orders;
CREATE POLICY "owner_read_orders"
  ON public.orders FOR SELECT TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');

-- Pelanggan anonim (web) boleh menyimpan URL bukti transfer QRIS statis
-- ke kolom payment_proof_url saja. Tidak boleh mengubah field lain.
DROP POLICY IF EXISTS "anon_update_payment_proof" ON public.orders;
CREATE POLICY "anon_update_payment_proof"
  ON public.orders FOR UPDATE TO anon
  USING (true)
  WITH CHECK (payment_proof_url IS NOT NULL);

-- ---------------------------------------------------------------------------
-- 5.7 order_items
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "admin_manage_order_items" ON public.order_items;
CREATE POLICY "admin_manage_order_items"
  ON public.order_items FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
DROP POLICY IF EXISTS "owner_read_order_items" ON public.order_items;
CREATE POLICY "owner_read_order_items"
  ON public.order_items FOR SELECT TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');

-- ---------------------------------------------------------------------------
-- 5.8 app_versions
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "public_read_active_app_versions" ON public.app_versions;
CREATE POLICY "public_read_active_app_versions"
  ON public.app_versions FOR SELECT TO anon, authenticated
  USING (is_active = TRUE);
DROP POLICY IF EXISTS "admin_manage_app_versions" ON public.app_versions;
CREATE POLICY "admin_manage_app_versions"
  ON public.app_versions FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

-- ---------------------------------------------------------------------------
-- 5.9 store_settings (baca publik untuk checkout; tulis admin & owner)
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "public_read_store_settings" ON public.store_settings;
CREATE POLICY "public_read_store_settings"
  ON public.store_settings FOR SELECT TO anon, authenticated
  USING (true);
DROP POLICY IF EXISTS "staff_read_store_settings" ON public.store_settings;
CREATE POLICY "staff_read_store_settings"
  ON public.store_settings FOR SELECT TO authenticated
  USING (
    (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );
DROP POLICY IF EXISTS "staff_insert_store_settings" ON public.store_settings;
CREATE POLICY "staff_insert_store_settings"
  ON public.store_settings FOR INSERT TO authenticated
  WITH CHECK (
    id = 1
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );
DROP POLICY IF EXISTS "staff_update_store_settings" ON public.store_settings;
CREATE POLICY "staff_update_store_settings"
  ON public.store_settings FOR UPDATE TO authenticated
  USING (
    id = 1
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  )
  WITH CHECK (
    id = 1
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );

-- ---------------------------------------------------------------------------
-- 5.10 device_tokens
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS "users_manage_own_device_tokens" ON public.device_tokens;
CREATE POLICY "users_manage_own_device_tokens"
  ON public.device_tokens FOR ALL TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- Catatan: rate_limits dan payment_audit_logs hanya diakses service role
-- (melewati RLS), sehingga sengaja tidak memiliki policy untuk anon/auth.

-- ============================================================================
-- 6. STORAGE BUCKET & POLICY
-- ============================================================================

-- 6.1 Bucket foto menu.
INSERT INTO storage.buckets (id, name, public)
VALUES ('menu-images', 'menu-images', TRUE)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  public = EXCLUDED.public;

DROP POLICY IF EXISTS "Public read menu-images" ON storage.objects;
CREATE POLICY "Public read menu-images"
  ON storage.objects FOR SELECT
  USING (bucket_id = 'menu-images');

DROP POLICY IF EXISTS "Authenticated insert menu-images" ON storage.objects;
CREATE POLICY "Authenticated insert menu-images"
  ON storage.objects FOR INSERT
  TO authenticated
  WITH CHECK (bucket_id = 'menu-images');

DROP POLICY IF EXISTS "Authenticated update menu-images" ON storage.objects;
CREATE POLICY "Authenticated update menu-images"
  ON storage.objects FOR UPDATE
  TO authenticated
  USING (bucket_id = 'menu-images')
  WITH CHECK (bucket_id = 'menu-images');

DROP POLICY IF EXISTS "Authenticated delete menu-images" ON storage.objects;
CREATE POLICY "Authenticated delete menu-images"
  ON storage.objects FOR DELETE
  TO authenticated
  USING (bucket_id = 'menu-images');

-- 6.2 Bucket suara notifikasi pesanan.
INSERT INTO storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
VALUES (
  'notification-sounds',
  'notification-sounds',
  TRUE,
  2097152,
  ARRAY['audio/mpeg', 'audio/wav', 'audio/x-wav', 'audio/mp4', 'audio/x-m4a']
)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "staff_upload_notification_sounds" ON storage.objects;
CREATE POLICY "staff_upload_notification_sounds"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'notification-sounds'
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );

DROP POLICY IF EXISTS "staff_update_notification_sounds" ON storage.objects;
CREATE POLICY "staff_update_notification_sounds"
  ON storage.objects FOR UPDATE TO authenticated
  USING (
    bucket_id = 'notification-sounds'
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  )
  WITH CHECK (
    bucket_id = 'notification-sounds'
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );

DROP POLICY IF EXISTS "staff_manage_notification_sounds_info" ON storage.objects;
CREATE POLICY "staff_manage_notification_sounds_info"
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'notification-sounds'
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
    AND storage.allow_any_operation(ARRAY[
      'storage.object.upload_update',
      'storage.object.delete_many'
    ])
  );

DROP POLICY IF EXISTS "staff_delete_notification_sounds" ON storage.objects;
CREATE POLICY "staff_delete_notification_sounds"
  ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id = 'notification-sounds'
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );

-- 6.3 Bucket bukti transfer QRIS statis (terpisah dari menu-images).
INSERT INTO storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
VALUES (
  'payment-proofs',
  'payment-proofs',
  TRUE,
  5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/heic']
)
ON CONFLICT (id) DO UPDATE SET
  name = EXCLUDED.name,
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "Public read payment-proofs" ON storage.objects;
CREATE POLICY "Public read payment-proofs"
  ON storage.objects FOR SELECT
  USING (bucket_id = 'payment-proofs');

DROP POLICY IF EXISTS "Anon insert payment-proofs" ON storage.objects;
CREATE POLICY "Anon insert payment-proofs"
  ON storage.objects FOR INSERT
  TO anon, authenticated
  WITH CHECK (bucket_id = 'payment-proofs');

DROP POLICY IF EXISTS "Authenticated update payment-proofs" ON storage.objects;
CREATE POLICY "Authenticated update payment-proofs"
  ON storage.objects FOR UPDATE
  TO authenticated
  USING (bucket_id = 'payment-proofs')
  WITH CHECK (bucket_id = 'payment-proofs');

DROP POLICY IF EXISTS "Authenticated delete payment-proofs" ON storage.objects;
CREATE POLICY "Authenticated delete payment-proofs"
  ON storage.objects FOR DELETE
  TO authenticated
  USING (bucket_id = 'payment-proofs');

-- ============================================================================
-- 7. REALTIME PUBLICATION
DO $$
DECLARE
  v_table TEXT;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime'
  ) THEN
    RAISE NOTICE 'Publication supabase_realtime belum ada; lewati pendaftaran Realtime.';
    RETURN;
  END IF;

  FOREACH v_table IN ARRAY ARRAY[
    'orders',
    'order_items',
    'menus',
    'menu_toppings',
    'categories',
    'locations',
    'ojek_drivers',
    'store_settings'
  ]
  LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime'
        AND schemaname = 'public'
        AND tablename = v_table
    ) THEN
      EXECUTE format(
        'ALTER PUBLICATION supabase_realtime ADD TABLE public.%I',
        v_table
      );
    END IF;
  END LOOP;
END
$$;

-- ============================================================================
-- 8. CRON: KEDALUWARSA PEMBAYARAN QRIS
-- ============================================================================
DO $$
DECLARE
  v_existing_job_id BIGINT;
BEGIN
  BEGIN
    CREATE EXTENSION IF NOT EXISTS pg_cron;
  EXCEPTION
    WHEN insufficient_privilege OR undefined_file OR feature_not_supported THEN
      RAISE NOTICE 'Ekstensi pg_cron tidak tersedia di instance ini; lewati penjadwalan cron otomatis.';
      RETURN;
  END;

  IF to_regclass('cron.job') IS NULL THEN
    RAISE NOTICE 'Tabel cron.job tidak ditemukan; lewati penjadwalan cron otomatis.';
    RETURN;
  END IF;

  FOR v_existing_job_id IN
    SELECT jobid
    FROM cron.job
    WHERE jobname = 'expire-pending-qris-orders'
  LOOP
    PERFORM cron.unschedule(v_existing_job_id);
  END LOOP;

  PERFORM cron.schedule(
    'expire-pending-qris-orders',
    '* * * * *',
    $cron$SELECT public.expire_pending_qris_orders();$cron$
  );
END
$$;

-- ============================================================================
-- 9. RELOAD SCHEMA CACHE POSTGREST
-- ============================================================================
NOTIFY pgrst, 'reload schema';

-- ============================================================================
-- 10. VERIFIKASI SETUP
-- ============================================================================
DO $$
DECLARE
  v_missing TEXT;
BEGIN
  SELECT string_agg(check_name, ', ')
  INTO v_missing
  FROM (
    VALUES
      ('menus.is_deleted', EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'menus'
          AND column_name = 'is_deleted'
      )),
      ('locations.is_deleted', EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'locations'
          AND column_name = 'is_deleted'
      )),
      ('store_settings.whatsapp_number', EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'store_settings'
          AND column_name = 'whatsapp_number'
      )),
      ('store_settings.payment_gateway_enabled', EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'public' AND table_name = 'store_settings'
          AND column_name = 'payment_gateway_enabled'
      )),
      ('create_online_order RPC', EXISTS (
        SELECT 1
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'create_online_order'
      )),
      ('device_tokens', EXISTS (
        SELECT 1
        FROM information_schema.tables
        WHERE table_schema = 'public' AND table_name = 'device_tokens'
      )),
      ('get_order_push_tokens RPC', EXISTS (
        SELECT 1
        FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'get_order_push_tokens'
      ))
  ) AS checks(check_name, is_present)
  WHERE NOT is_present;

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'Setup database tidak lengkap. Komponen hilang: %', v_missing;
  END IF;
END
$$;
