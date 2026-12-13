-- ============================================================================
-- Migrasi In-App Update Checker — tabel `app_versions`
--
-- Dipakai aplikasi Flutter Admin & Owner untuk membandingkan build number
-- lokal (package_info_plus) dengan `version_code` terbaru di Supabase.
-- Jalankan di SQL Editor Supabase atau lewat Supabase CLI.
-- ============================================================================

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

-- Project yang sudah pernah menjalankan migrasi versi awal tetap mendapat
-- kolom baru tanpa kehilangan data rilis.
ALTER TABLE public.app_versions
  ADD COLUMN IF NOT EXISTS is_force_update BOOLEAN NOT NULL DEFAULT FALSE;

-- Query utama: rilis aktif terbaru per platform.
CREATE INDEX IF NOT EXISTS idx_app_versions_latest
  ON public.app_versions (platform, version_code DESC)
  WHERE is_active = TRUE;

ALTER TABLE public.app_versions ENABLE ROW LEVEL SECURITY;

-- Client mobile memakai anon/publishable key, jadi perlu SELECT untuk anon.
-- RLS di bawah hanya membuka baris yang is_active = TRUE.
REVOKE ALL ON TABLE public.app_versions FROM anon, authenticated;
GRANT SELECT ON TABLE public.app_versions TO anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.app_versions
  TO authenticated, service_role;

DROP POLICY IF EXISTS "public_read_active_app_versions"
  ON public.app_versions;
CREATE POLICY "public_read_active_app_versions"
  ON public.app_versions FOR SELECT
  TO anon, authenticated
  USING (is_active = TRUE);

-- Hanya admin yang boleh menambah/mengubah/menghapus rilis.
DROP POLICY IF EXISTS "admin_manage_app_versions" ON public.app_versions;
CREATE POLICY "admin_manage_app_versions"
  ON public.app_versions FOR ALL
  TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

-- Contoh pengisian setelah APK diunggah ke Supabase Storage/hosting:
--
-- INSERT INTO public.app_versions (
--   platform, version_name, version_code, release_notes, apk_url,
--   is_active, is_force_update
-- )
-- VALUES (
--   'android',
--   '1.1.0',
--   2,
--   E'- Perbaikan stabilitas aplikasi\n- Peningkatan performa katalog',
--   'https://contoh-domain.com/apk/lapak-jajanan-1.1.0.apk',
--   TRUE,
--   FALSE
-- )
-- ON CONFLICT (platform, version_code) DO UPDATE SET
--   version_name = EXCLUDED.version_name,
--   release_notes = EXCLUDED.release_notes,
--   apk_url = EXCLUDED.apk_url,
--   is_active = EXCLUDED.is_active,
--   is_force_update = EXCLUDED.is_force_update;
