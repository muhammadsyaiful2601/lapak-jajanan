-- ============================================================================
-- Migrasi: Izinkan Owner mengelola pengaturan tempat (lokasi, ongkir, ojek)
-- Sebelumnya hanya Admin yang dapat WRITE/MANAGE tabel-tabel ini.
-- Setelah migrasi ini, Owner juga mendapat izin manage (ALL) pada:
--   - locations
--   - shipping_rates
--   - ojek_drivers
-- ============================================================================

-- Bersihkan kebijakan lama bila ada, lalu pasang kebijakan baru untuk owner.
DROP POLICY IF EXISTS "owner_manage_locations" ON locations;
DROP POLICY IF EXISTS "owner_manage_shipping_rates" ON shipping_rates;
DROP POLICY IF EXISTS "owner_manage_ojek" ON ojek_drivers;

-- Owner dapat mengelola seluruh data lokasi (CRUD).
CREATE POLICY "owner_manage_locations"
  ON locations FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');

-- Owner dapat mengelola seluruh data tarif ongkir (CRUD).
CREATE POLICY "owner_manage_shipping_rates"
  ON shipping_rates FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');

-- Owner dapat mengelola seluruh data ojek langganan (CRUD).
CREATE POLICY "owner_manage_ojek"
  ON ojek_drivers FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');

-- Kebijakan baca publik untuk lokasi dan tarif ongkir tetap berlaku.
-- Daftar ojek tetap hanya dapat dibaca role yang diizinkan oleh kebijakan RLS.