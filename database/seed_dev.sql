-- ============================================================================
-- Lapak Jajanan — Seed Data Development / UAT (Idempoten)
-- ============================================================================
-- PERINGATAN:
--   File ini HANYA untuk environment development / UAT.
--   JANGAN PERNAH jalankan script ini di database produksi!
--
-- Prasyarat:
--   Jalankan `database/database_schema.sql` (dan migrasi di `supabase/migrations/`)
--   terlebih dahulu sebelum menjalankan file ini.
--
-- Aman dijalankan ulang (idempoten) menggunakan deterministic UUID + ON CONFLICT.
-- ============================================================================

BEGIN;

-- 1. Lokasi Operasional (2 gerai: Lokasi Utama & Pasar Kuliner)
INSERT INTO public.locations (id, slug, name, address, open_time, close_time, is_open)
VALUES
  (
    '10000000-0000-4000-8000-000000000001',
    'lokasi-utama',
    'Lokasi Utama',
    'Jl. Ahmad Yani No. 12, Pusat Kota',
    '09:00:00',
    '21:00:00',
    TRUE
  ),
  (
    '10000000-0000-4000-8000-000000000002',
    'pasar-kuliner',
    'Pasar Kuliner',
    'Stand B-04 Pasar Kuliner Malam, Jl. Diponegoro',
    '16:00:00',
    '23:00:00',
    TRUE
  )
ON CONFLICT (slug) DO UPDATE SET
  name       = EXCLUDED.name,
  address    = EXCLUDED.address,
  open_time  = EXCLUDED.open_time,
  close_time = EXCLUDED.close_time,
  is_open    = EXCLUDED.is_open;

-- 2. Kategori Menu (4 kategori)
INSERT INTO public.categories (id, name, sort_order)
VALUES
  ('20000000-0000-4000-8000-000000000001', 'Pentol & Bakso', 1),
  ('20000000-0000-4000-8000-000000000002', 'Mie & Bakmie', 2),
  ('20000000-0000-4000-8000-000000000003', 'Camilan & Gorengan', 3),
  ('20000000-0000-4000-8000-000000000004', 'Minuman', 4)
ON CONFLICT (id) DO UPDATE SET
  name       = EXCLUDED.name,
  sort_order = EXCLUDED.sort_order;

-- 3. Katalog Menu (10 menu: 8 tersedia, 2 stok habis untuk uji sold-out)
INSERT INTO public.menus (id, category_id, name, description, price, image_url, is_available)
VALUES
  (
    '30000000-0000-4000-8000-000000000001',
    '20000000-0000-4000-8000-000000000001',
    'Pentol Mercon Pedas',
    'Pentol daging sapi kenyal dengan siraman sambal mercon cabai rawit.',
    15000,
    NULL,
    TRUE
  ),
  (
    '30000000-0000-4000-8000-000000000002',
    '20000000-0000-4000-8000-000000000001',
    'Pentol Keju Lumer',
    'Pentol isi keju mozzarella gurih disajikan hangat dengan saus pilihan.',
    17000,
    NULL,
    TRUE
  ),
  (
    '30000000-0000-4000-8000-000000000003',
    '20000000-0000-4000-8000-000000000001',
    'Pentol Urat Jumbo',
    'Pentol urat ukuran jumbo porsi puas dengan kuah kaldu gurih.',
    20000,
    NULL,
    FALSE
  ),
  (
    '30000000-0000-4000-8000-000000000004',
    '20000000-0000-4000-8000-000000000002',
    'Mie Jebew Chili Oil',
    'Mie kenyal pedas gurih dengan racikan chili oil rumahan dan ayam suwir.',
    18000,
    NULL,
    TRUE
  ),
  (
    '30000000-0000-4000-8000-000000000005',
    '20000000-0000-4000-8000-000000000002',
    'Mie Ayam Bakso Spesial',
    'Bakmie ayam klasik lengkap dengan bakso halus dan sawi segar.',
    22000,
    NULL,
    TRUE
  ),
  (
    '30000000-0000-4000-8000-000000000006',
    '20000000-0000-4000-8000-000000000003',
    'Keripik Kaca Pedas',
    'Keripik singkong tipis renyah berbumbu daun jeruk dan cabai merah.',
    10000,
    NULL,
    TRUE
  ),
  (
    '30000000-0000-4000-8000-000000000007',
    '20000000-0000-4000-8000-000000000003',
    'Pisang Cokelat Lumer',
    'Pisang goreng krispi dengan taburan cokelat lumer dan keju.',
    13000,
    NULL,
    TRUE
  ),
  (
    '30000000-0000-4000-8000-000000000008',
    '20000000-0000-4000-8000-000000000003',
    'Tahu Walik Crispy',
    'Tahu pong isi adonan ayam gurih goreng garing dengan sambal kecap.',
    12000,
    NULL,
    FALSE
  ),
  (
    '30000000-0000-4000-8000-000000000009',
    '20000000-0000-4000-8000-000000000004',
    'Es Teh Kampul Jumbo',
    'Teh manis dingin segar dengan irisan jeruk nipis.',
    6000,
    NULL,
    TRUE
  ),
  (
    '30000000-0000-4000-8000-000000000010',
    '20000000-0000-4000-8000-000000000004',
    'Es Jeruk Peras Segar',
    'Perasan jeruk manis segar tanpa pemanis buatan.',
    8000,
    NULL,
    TRUE
  )
ON CONFLICT (id) DO UPDATE SET
  category_id  = EXCLUDED.category_id,
  name         = EXCLUDED.name,
  description  = EXCLUDED.description,
  price        = EXCLUDED.price,
  image_url    = EXCLUDED.image_url,
  is_available = EXCLUDED.is_available;

-- 4. Topping Menu (sebagian is_available = FALSE untuk uji sold-out topping)
INSERT INTO public.menu_toppings (id, menu_id, topping_name, extra_price, is_available)
VALUES
  ('40000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', 'Ekstra Sambal Mercon', 2000, TRUE),
  ('40000000-0000-4000-8000-000000000002', '30000000-0000-4000-8000-000000000001', 'Saus Keju', 3000, TRUE),
  ('40000000-0000-4000-8000-000000000003', '30000000-0000-4000-8000-000000000001', 'Bawang Goreng Renyah', 1500, FALSE),
  ('40000000-0000-4000-8000-000000000004', '30000000-0000-4000-8000-000000000002', 'Saus Keju', 3000, TRUE),
  ('40000000-0000-4000-8000-000000000005', '30000000-0000-4000-8000-000000000002', 'Saos Kacang Spesial', 2000, FALSE),
  ('40000000-0000-4000-8000-000000000006', '30000000-0000-4000-8000-000000000004', 'Ekstra Pangsit Goreng', 4000, TRUE),
  ('40000000-0000-4000-8000-000000000007', '30000000-0000-4000-8000-000000000004', 'Telur Ceplok', 4000, TRUE),
  ('40000000-0000-4000-8000-000000000008', '30000000-0000-4000-8000-000000000004', 'Ceker Lunak', 5000, FALSE),
  ('40000000-0000-4000-8000-000000000009', '30000000-0000-4000-8000-000000000005', 'Ekstra Bakso Halus', 5000, TRUE),
  ('40000000-0000-4000-8000-000000000010', '30000000-0000-4000-8000-000000000007', 'Keju Parut', 3000, TRUE),
  ('40000000-0000-4000-8000-000000000011', '30000000-0000-4000-8000-000000000007', 'Susu Kental Manis', 2000, TRUE),
  ('40000000-0000-4000-8000-000000000012', '30000000-0000-4000-8000-000000000009', 'Jelly Cincau', 2500, TRUE),
  ('40000000-0000-4000-8000-000000000013', '30000000-0000-4000-8000-000000000010', 'Nata de Coco', 3000, FALSE)
ON CONFLICT (id) DO UPDATE SET
  menu_id      = EXCLUDED.menu_id,
  topping_name = EXCLUDED.topping_name,
  extra_price  = EXCLUDED.extra_price,
  is_available = EXCLUDED.is_available;

-- 5. Zona & Tarif Ongkir (5 zona: 4 aktif, 1 nonaktif)
INSERT INTO public.shipping_rates (id, zone_name, fee, is_active)
VALUES
  ('50000000-0000-4000-8000-000000000001', 'Zona 1 — Sekitar Gerai (< 2 km)', 5000, TRUE),
  ('50000000-0000-4000-8000-000000000002', 'Zona 2 — Dalam Kota (2–4 km)', 8000, TRUE),
  ('50000000-0000-4000-8000-000000000003', 'Zona 3 — Kampus & Perumahan (4–6 km)', 12000, TRUE),
  ('50000000-0000-4000-8000-000000000004', 'Zona 4 — Pinggiran Kota (6–8 km)', 16000, TRUE),
  ('50000000-0000-4000-8000-000000000005', 'Zona 5 — Luar Area (Nonaktif)', 25000, FALSE)
ON CONFLICT (id) DO UPDATE SET
  zone_name = EXCLUDED.zone_name,
  fee       = EXCLUDED.fee,
  is_active = EXCLUDED.is_active;

-- 6. Master Ojek Langganan (3 driver: 2 online [1 siap, 1 sibuk], 1 offline)
INSERT INTO public.ojek_drivers (id, name, whatsapp_number, vehicle_plate, is_online, is_busy)
VALUES
  ('60000000-0000-4000-8000-000000000001', 'Pak Budi Santoso', '6281234567801', 'B 4123 XYZ', TRUE, FALSE),
  ('60000000-0000-4000-8000-000000000002', 'Mas Agus Pratama', '6281234567802', 'B 5987 ABC', TRUE, TRUE),
  ('60000000-0000-4000-8000-000000000003', 'Bang Dedi Kurniawan', '6281234567803', 'B 3310 DEF', FALSE, FALSE)
ON CONFLICT (id) DO UPDATE SET
  name            = EXCLUDED.name,
  whatsapp_number = EXCLUDED.whatsapp_number,
  vehicle_plate   = EXCLUDED.vehicle_plate,
  is_online       = EXCLUDED.is_online,
  is_busy         = EXCLUDED.is_busy;

COMMIT;
