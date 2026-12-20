-- ============================================================================
-- Migrasi: Pastikan tabel menu_toppings siap di DB testing yang sudah berjalan.
--
-- Konteks: database_schema.sql (full) memang sudah membuat menu_toppings,
-- tetapi project testing lama bisa saja belum memilikinya sehingga insert
-- topping dari aplikasi gagal. Migrasi ini idempotent dan tidak menghapus data.
--
-- Aman dijalankan berulang.
-- ============================================================================

-- 1) Tabel utama (dibuat jika belum ada).
CREATE TABLE IF NOT EXISTS public.menu_toppings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  menu_id UUID REFERENCES public.menus(id) ON DELETE CASCADE,
  topping_name VARCHAR(100) NOT NULL,
  extra_price NUMERIC(12, 2) DEFAULT 0 CHECK (extra_price >= 0),
  is_available BOOLEAN DEFAULT TRUE
);

-- 2) Kolom tambahan bila tabel lama ada tetapi kolomnya belum lengkap.
ALTER TABLE public.menu_toppings
  ADD COLUMN IF NOT EXISTS menu_id UUID REFERENCES public.menus(id) ON DELETE CASCADE,
  ADD COLUMN IF NOT EXISTS topping_name VARCHAR(100),
  ADD COLUMN IF NOT EXISTS extra_price NUMERIC(12, 2) DEFAULT 0,
  ADD COLUMN IF NOT EXISTS is_available BOOLEAN DEFAULT TRUE;

-- 3) Index bantu join menu -> topping.
CREATE INDEX IF NOT EXISTS idx_toppings_menu ON public.menu_toppings(menu_id);

-- 4) RLS + policy (SELECT publik, tulis khusus admin).
ALTER TABLE public.menu_toppings ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "public_read_toppings" ON public.menu_toppings;
DROP POLICY IF EXISTS "public_read_available_toppings" ON public.menu_toppings;
DROP POLICY IF EXISTS "public_read_all_toppings" ON public.menu_toppings;
DROP POLICY IF EXISTS "admin_write_toppings" ON public.menu_toppings;
DROP POLICY IF EXISTS "admin_manage_toppings" ON public.menu_toppings;

CREATE POLICY "public_read_all_toppings"
  ON public.menu_toppings FOR SELECT TO anon, authenticated
  USING (true);

CREATE POLICY "admin_manage_toppings"
  ON public.menu_toppings FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

-- 5) Daftarkan ke publication realtime (abaikan bila sudah terdaftar).
DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.menu_toppings;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- 6) Minta PostgREST memuat ulang schema cache.
NOTIFY pgrst, 'reload schema';
