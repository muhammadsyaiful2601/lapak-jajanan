-- ============================================================================
-- Lapak Jajanan — Row Level Security & Realtime
-- Jalankan SETELAH database_schema.sql.
--
-- Role Admin/Owner berasal dari app_metadata.role yang hanya boleh diubah
-- melalui jalur tepercaya (Dashboard/Auth Admin API), bukan user_metadata.
-- Order pelanggan anonim harus dibuat/dibaca melalui Edge Function; tabel
-- orders dan order_items tidak diekspos langsung ke anon.
-- ============================================================================

ALTER TABLE locations      ENABLE ROW LEVEL SECURITY;
ALTER TABLE categories     ENABLE ROW LEVEL SECURITY;
ALTER TABLE menus          ENABLE ROW LEVEL SECURITY;
ALTER TABLE menu_toppings  ENABLE ROW LEVEL SECURITY;
ALTER TABLE shipping_rates ENABLE ROW LEVEL SECURITY;
ALTER TABLE ojek_drivers   ENABLE ROW LEVEL SECURITY;
ALTER TABLE driver_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_status_idempotency ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders         ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_items    ENABLE ROW LEVEL SECURITY;

-- Grants mengatur akses ke tabel; RLS di bawah membatasi baris/operasi.
GRANT USAGE ON SCHEMA public TO anon, authenticated;
REVOKE ALL ON TABLE
  locations, categories, menus, menu_toppings, shipping_rates, ojek_drivers,
  orders, order_items, driver_assignments, order_status_idempotency
FROM anon, authenticated;

GRANT SELECT ON TABLE
  locations, categories, menus, menu_toppings, shipping_rates
TO anon;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE
  locations, categories, menus, menu_toppings, shipping_rates
TO authenticated;
GRANT SELECT, INSERT, DELETE ON TABLE
  ojek_drivers, orders, order_items
TO authenticated;
GRANT UPDATE (name, whatsapp_number, vehicle_plate, is_online)
  ON TABLE ojek_drivers TO authenticated;
GRANT SELECT ON TABLE driver_assignments TO authenticated;

-- Bersihkan kebijakan prototype lama sebelum memasang policy yang ketat.
DROP POLICY IF EXISTS "public_read_locations" ON locations;
DROP POLICY IF EXISTS "public_read_categories" ON categories;
DROP POLICY IF EXISTS "public_read_menus" ON menus;
DROP POLICY IF EXISTS "public_read_toppings" ON menu_toppings;
DROP POLICY IF EXISTS "public_read_shipping_rates" ON shipping_rates;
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
DROP POLICY IF EXISTS "admin_manage_driver_assignments" ON driver_assignments;
DROP POLICY IF EXISTS "owner_read_driver_assignments" ON driver_assignments;
DROP POLICY IF EXISTS "owner_read_orders" ON orders;
DROP POLICY IF EXISTS "owner_read_order_items" ON order_items;

-- Data yang memang diperlukan untuk menampilkan katalog publik.
CREATE POLICY "public_read_locations"
  ON locations FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "public_read_categories"
  ON categories FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "public_read_available_menus"
  ON menus FOR SELECT TO anon, authenticated USING (is_available = true);
CREATE POLICY "public_read_available_toppings"
  ON menu_toppings FOR SELECT TO anon, authenticated USING (is_available = true);
CREATE POLICY "public_read_active_shipping_rates"
  ON shipping_rates FOR SELECT TO anon, authenticated USING (is_active = true);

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
CREATE POLICY "owner_manage_ojek"
  ON ojek_drivers FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');
CREATE POLICY "admin_manage_orders"
  ON orders FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
CREATE POLICY "admin_manage_order_items"
  ON order_items FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');
CREATE POLICY "admin_manage_driver_assignments"
  ON driver_assignments FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

-- Owner hanya dapat membaca data yang dibutuhkan untuk laporan.
CREATE POLICY "owner_read_orders"
  ON orders FOR SELECT TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');
CREATE POLICY "owner_read_order_items"
  ON order_items FOR SELECT TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');
CREATE POLICY "owner_read_driver_assignments"
  ON driver_assignments FOR SELECT TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');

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
  ALTER PUBLICATION supabase_realtime ADD TABLE locations;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE ojek_drivers;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE driver_assignments;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
