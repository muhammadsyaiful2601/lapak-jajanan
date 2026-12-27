-- Kolom legacy ini opsional untuk mode ongkir per kilometer dan ditambahkan
-- nullable bila belum ada pada skema yang sedang dimigrasikan.
ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS shipping_rate_id UUID;

ALTER TABLE public.orders
  ALTER COLUMN shipping_rate_id DROP NOT NULL;
