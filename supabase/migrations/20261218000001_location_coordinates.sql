-- Migration: Tambah kolom koordinat GPS ke tabel locations (FR-A16)
-- Memungkinkan admin menyimpan posisi lokasi gerai agar dapat ditampilkan
-- dan diperbarui via map picker di aplikasi mobile.

ALTER TABLE public.locations
  ADD COLUMN IF NOT EXISTS latitude  DOUBLE PRECISION,
  ADD COLUMN IF NOT EXISTS longitude DOUBLE PRECISION;

COMMENT ON COLUMN public.locations.latitude  IS 'Koordinat lintang lokasi gerai (diatur admin via map picker).';
COMMENT ON COLUMN public.locations.longitude IS 'Koordinat bujur lokasi gerai (diatur admin via map picker).';
