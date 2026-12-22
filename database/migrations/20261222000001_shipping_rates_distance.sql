-- Migrasi: tambahkan kolom jarak zona ke shipping_rates
-- Jalankan sekali di Supabase SQL Editor atau lewat CLI supabase db push.
-- Aman dijalankan ulang (IF NOT EXISTS).

ALTER TABLE public.shipping_rates
  ADD COLUMN IF NOT EXISTS min_distance_km DOUBLE PRECISION NOT NULL DEFAULT 0;

ALTER TABLE public.shipping_rates
  ADD COLUMN IF NOT EXISTS max_distance_km DOUBLE PRECISION;
