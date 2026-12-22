-- ============================================================================
-- Perbaikan error database Supabase - Lapak Jajanan
-- Tanggal: 2026-12-21
--
-- 1) Error hapus lokasi:
--    Aplikasi mobile melakukan soft delete dengan meng-update kolom
--    `is_deleted` pada tabel `public.locations`. Kolom tersebut belum ada
--    di database, sehingga PostgREST mengembalikan error schema cache dan
--    aplikasi menampilkan pesan "Tabel/kolom database belum tersedia".
--
-- 2) Error update status pesanan (#TKT-156):
--    Policy RLS `orders` sebelumnya hanya mengizinkan admin (FOR ALL) dan
--    owner (SELECT saja), serta belum mengizinkan role `kasir`. Akibatnya
--    UPDATE status pesanan ditolak dengan error 42501 / "Akses ditolak".
--
-- Script ini idempotent dan aman dijalankan ulang di Supabase SQL Editor.
-- ============================================================================

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Perbaiki tabel public.locations (soft delete)
-- ---------------------------------------------------------------------------

-- Kolom yang dipakai mobile_app:
--   admin_settings_controller.dart  -> {'is_open': false, 'is_deleted': true}
--   owner_settings_controller.dart  -> {'is_open': false, 'is_deleted': true}
ALTER TABLE public.locations
  ADD COLUMN IF NOT EXISTS is_deleted BOOLEAN NOT NULL DEFAULT FALSE;

UPDATE public.locations
SET is_deleted = FALSE
WHERE is_deleted IS NULL;

ALTER TABLE public.locations
  ALTER COLUMN is_deleted SET DEFAULT FALSE,
  ALTER COLUMN is_deleted SET NOT NULL;

COMMENT ON COLUMN public.locations.is_deleted IS
  'Soft delete lokasi operasional. TRUE = lokasi dihapus dan tidak ditampilkan di aplikasi/checkout.';

ALTER TABLE public.locations ENABLE ROW LEVEL SECURITY;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.locations TO authenticated;

-- Pastikan admin dan owner tetap dapat mengelola lokasi, termasuk soft delete.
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
-- 2. Perbaiki RLS tabel public.orders (update status pesanan)
-- ---------------------------------------------------------------------------

ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;

-- UPDATE ... RETURNING (dipakai `.update(...).select('id')` di Flutter)
-- membutuhkan hak SELECT + UPDATE untuk role authenticated.
GRANT SELECT, UPDATE ON TABLE public.orders TO authenticated;

-- Policy lama admin dipertahankan/dipastikan tersedia.
DROP POLICY IF EXISTS "admin_manage_orders" ON public.orders;
CREATE POLICY "admin_manage_orders"
  ON public.orders FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

-- Staff (admin/kasir/owner) boleh membaca orders.
-- Policy SELECT ini wajib agar UPDATE ... RETURNING mengembalikan baris
-- dan agar akun kasir bisa memuat daftar pesanan.
DROP POLICY IF EXISTS "staff_read_orders" ON public.orders;
CREATE POLICY "staff_read_orders"
  ON public.orders FOR SELECT TO authenticated
  USING (
    (SELECT auth.jwt() -> 'app_metadata' ->> 'role')
      IN ('admin', 'kasir', 'owner')
  );

-- Staff (admin/kasir/owner) boleh mengubah status pesanan.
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

COMMIT;

-- ---------------------------------------------------------------------------
-- 3. Verifikasi hasil
-- ---------------------------------------------------------------------------
SELECT
  EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'locations'
      AND column_name = 'is_deleted'
  ) AS locations_is_deleted_ready,
  (
    SELECT COUNT(*)
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'orders'
      AND policyname IN ('staff_read_orders', 'staff_update_orders')
  ) AS orders_staff_policies_ready;

-- ============================================================================
-- Query diagnostik opsional (jalankan bagian ini secara terpisah bila perlu)
-- ============================================================================
-- 1) Lihat semua policy RLS pada tabel orders:
-- SELECT policyname, cmd, roles, qual, with_check
-- FROM pg_policies
-- WHERE schemaname = 'public' AND tablename = 'orders'
-- ORDER BY policyname;
--
-- 2) Lihat role pada akun staf:
-- SELECT id, email,
--        raw_app_meta_data ->> 'role' AS app_metadata_role,
--        raw_user_meta_data ->> 'role' AS user_metadata_role
-- FROM auth.users
-- ORDER BY email;
--
-- 3) Bila akun staf belum memiliki app_metadata.role, isi manual
--    (ganti email dan role sesuai kebutuhan: admin / kasir / owner):
-- UPDATE auth.users
-- SET raw_app_meta_data =
--       COALESCE(raw_app_meta_data, '{}'::jsonb) || '{"role":"admin"}'::jsonb
-- WHERE email = 'email-staf@domain.com';
-- Setelah itu logout lalu login ulang di aplikasi mobile agar JWT memuat
-- app_metadata.role yang baru.
