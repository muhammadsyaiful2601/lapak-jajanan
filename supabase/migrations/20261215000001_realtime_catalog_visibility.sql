-- ============================================================================
-- Migrasi: Visibilitas katalog habis & Realtime tabel pendukung
--
-- 1. Menu dan topping tetap dapat dibaca pelanggan meski sedang habis
--    (`is_available = false`) supaya kartu menu menampilkan status
--    "Stok habis" dan perubahan stok realtime tidak "menghilangkan" item.
-- 2. Tabel categories, menu_toppings, dan shipping_rates didaftarkan ke
--    publication `supabase_realtime` agar langganan realtime di web/Flutter
--    benar-benar mengirim perubahan (sebelumnya hanya orders, order_items,
--    menus, locations, ojek_drivers).
--
-- Hanya akses SELECT yang dibuka; INSERT/UPDATE/DELETE tetap khusus admin.
-- Bersifat idempotent (aman dijalankan ulang).
-- ============================================================================

-- 1. Policy SELECT publik: tampilkan semua menu & topping (termasuk habis).
DROP POLICY IF EXISTS "public_read_available_menus" ON public.menus;
DROP POLICY IF EXISTS "public_read_all_menus" ON public.menus;
CREATE POLICY "public_read_all_menus"
  ON public.menus FOR SELECT TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS "public_read_available_toppings" ON public.menu_toppings;
DROP POLICY IF EXISTS "public_read_all_toppings" ON public.menu_toppings;
CREATE POLICY "public_read_all_toppings"
  ON public.menu_toppings FOR SELECT TO anon, authenticated
  USING (true);

-- 2. Daftarkan tabel pendukung ke publication realtime.
DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.categories;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.menu_toppings;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.shipping_rates;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
