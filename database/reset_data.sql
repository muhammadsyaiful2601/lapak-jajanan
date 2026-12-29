-- ============================================================================
-- Lapak Jajanan — Reset Data ke Awal (Database Baru / Development)
-- ============================================================================
-- Script ini MENGHAPUS SEMUA DATA aplikasi dan mengatur ulang counter agar
-- data baru dimulai dari 0 (TKT-101, nomor urut pertama, dst.).
--
-- PERINGATAN: Hanya jalankan pada database development/UAT. JANGAN jalankan
-- pada production karena akan menghapus semua transaksi, menu, lokasi, dll.
--
-- Cara pakai: Jalankan melalui Supabase SQL Editor.
-- ============================================================================

-- 1. Kosongkan semua tabel data (urutan dengan CASCADE menangani foreign key)
TRUNCATE TABLE public.payment_audit_logs RESTART IDENTITY CASCADE;
TRUNCATE TABLE public.rate_limits RESTART IDENTITY CASCADE;
TRUNCATE TABLE public.store_settings RESTART IDENTITY CASCADE;
TRUNCATE TABLE public.app_versions RESTART IDENTITY CASCADE;
TRUNCATE TABLE public.order_items RESTART IDENTITY CASCADE;
TRUNCATE TABLE public.orders RESTART IDENTITY CASCADE;
TRUNCATE TABLE public.menu_toppings RESTART IDENTITY CASCADE;
TRUNCATE TABLE public.menus RESTART IDENTITY CASCADE;
TRUNCATE TABLE public.categories RESTART IDENTITY CASCADE;
TRUNCATE TABLE public.ojek_drivers RESTART IDENTITY CASCADE;
TRUNCATE TABLE public.locations RESTART IDENTITY CASCADE;

-- 2. Atur ulang sequence kode tiket agar mulai dari TKT-101
ALTER SEQUENCE public.ticket_code_seq RESTART WITH 101;

-- 3. Pastikan kolom baru ada (untuk database lama yang belum di-migrasi)
ALTER TABLE public.store_settings
  ADD COLUMN IF NOT EXISTS payment_gateway_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS qr_image_url TEXT;
ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS payment_proof_url TEXT;

-- 4. Kembalikan store_settings ke nilai default (id = 1)
INSERT INTO public.store_settings (id, payment_gateway_enabled, qr_image_url, delivery_base_fee, delivery_fee_per_km, delivery_distance_multiplier, delivery_max_km, delivery_pricing_mode, whatsapp_number)
VALUES (1, TRUE, NULL, 2000, 2000, 1.00, 10.00, 'per_km', NULL)
ON CONFLICT (id) DO UPDATE SET
  payment_gateway_enabled = EXCLUDED.payment_gateway_enabled,
  qr_image_url = EXCLUDED.qr_image_url,
  delivery_base_fee = EXCLUDED.delivery_base_fee,
  delivery_fee_per_km = EXCLUDED.delivery_fee_per_km,
  delivery_distance_multiplier = EXCLUDED.delivery_distance_multiplier,
  delivery_max_km = EXCLUDED.delivery_max_km,
  delivery_pricing_mode = EXCLUDED.delivery_pricing_mode,
  whatsapp_number = EXCLUDED.whatsapp_number;

-- 5. Konfirmasi data tersisa nol
SELECT 'locations' AS tabel, COUNT(*) AS jumlah FROM public.locations
UNION ALL SELECT 'categories', COUNT(*) FROM public.categories
UNION ALL SELECT 'menus', COUNT(*) FROM public.menus
UNION ALL SELECT 'menu_toppings', COUNT(*) FROM public.menu_toppings
UNION ALL SELECT 'ojek_drivers', COUNT(*) FROM public.ojek_drivers
UNION ALL SELECT 'orders', COUNT(*) FROM public.orders
UNION ALL SELECT 'order_items', COUNT(*) FROM public.order_items
UNION ALL SELECT 'app_versions', COUNT(*) FROM public.app_versions
UNION ALL SELECT 'store_settings', COUNT(*) FROM public.store_settings
UNION ALL SELECT 'rate_limits', COUNT(*) FROM public.rate_limits
UNION ALL SELECT 'payment_audit_logs', COUNT(*) FROM public.payment_audit_logs;
