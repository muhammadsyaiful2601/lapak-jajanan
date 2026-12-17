-- Migrasi: Storage bucket dan policy untuk foto menu
-- Jalankan sekali di Supabase SQL Editor atau lewat CLI supabase db push.
-- Aman dijalankan ulang (semua operasi memakai IF NOT EXISTS / ON CONFLICT / DROP IF EXISTS).

-- 1. Buat bucket public "menu-images" (aman dijalankan ulang)
INSERT INTO storage.buckets (id, name, public)
VALUES ('menu-images', 'menu-images', true)
ON CONFLICT (id) DO UPDATE SET public = true;

-- 2. Policy: siapa saja boleh melihat/membaca gambar menu
DROP POLICY IF EXISTS "Public read menu-images" ON storage.objects;
CREATE POLICY "Public read menu-images"
  ON storage.objects FOR SELECT
  USING (bucket_id = 'menu-images');

-- 3. Policy: user login boleh upload foto baru
DROP POLICY IF EXISTS "Authenticated insert menu-images" ON storage.objects;
CREATE POLICY "Authenticated insert menu-images"
  ON storage.objects FOR INSERT
  TO authenticated
  WITH CHECK (bucket_id = 'menu-images');

-- 4. Policy: user login boleh menimpa/update foto
DROP POLICY IF EXISTS "Authenticated update menu-images" ON storage.objects;
CREATE POLICY "Authenticated update menu-images"
  ON storage.objects FOR UPDATE
  TO authenticated
  USING (bucket_id = 'menu-images')
  WITH CHECK (bucket_id = 'menu-images');

-- 5. Policy: user login boleh menghapus foto (untuk ganti/hapus menu)
DROP POLICY IF EXISTS "Authenticated delete menu-images" ON storage.objects;
CREATE POLICY "Authenticated delete menu-images"
  ON storage.objects FOR DELETE
  TO authenticated
  USING (bucket_id = 'menu-images');
