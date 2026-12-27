-- Arsipkan menu tanpa menghapus referensi dari keranjang dan riwayat transaksi.
-- Baseline `database/database_schema.sql` sudah menyertakan kolom final ini;
-- migrasi diperlukan untuk database yang sebelumnya memakai baseline lama.
ALTER TABLE public.menus
  ADD COLUMN IF NOT EXISTS is_deleted BOOLEAN NOT NULL DEFAULT FALSE;