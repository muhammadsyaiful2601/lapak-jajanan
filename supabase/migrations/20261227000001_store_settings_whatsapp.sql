-- Tambahkan kolom nomor WhatsApp gerai pada store_settings (singleton id=1).
-- Aman dijalankan ulang (idempotent) dan tidak menghapus data.
ALTER TABLE public.store_settings
  ADD COLUMN IF NOT EXISTS whatsapp_number VARCHAR(25);
