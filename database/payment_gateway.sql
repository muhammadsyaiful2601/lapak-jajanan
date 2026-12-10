-- ============================================================================
-- Lapak Jajanan — Migrasi Payment Gateway QRIS (Midtrans)
-- Jalankan SETELAH database_schema.sql pada project Supabase yang sudah ada.
-- File ini idempoten (aman dijalankan berulang).
--
-- Menambah kolom yang dipakai oleh Supabase Edge Function:
--   supabase/functions/create-online-order  (buat order CASH/QRIS + QR)
--   supabase/functions/qris-webhook         (verifikasi lunas otomatis)
--   supabase/functions/payment-status       (polling status pembayaran)
--   supabase/functions/simulate-qris-payment (mode demo/UAT)
-- ============================================================================

ALTER TABLE orders
  ADD COLUMN IF NOT EXISTS payment_gateway VARCHAR(30),
  ADD COLUMN IF NOT EXISTS gateway_order_id VARCHAR(80),
  ADD COLUMN IF NOT EXISTS gateway_transaction_id VARCHAR(80),
  ADD COLUMN IF NOT EXISTS gateway_status VARCHAR(30),
  ADD COLUMN IF NOT EXISTS qr_string TEXT,
  ADD COLUMN IF NOT EXISTS qr_url TEXT,
  ADD COLUMN IF NOT EXISTS payment_expires_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS paid_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS gateway_payload JSONB;

-- Perluas status pembayaran agar webhook bisa menandai QR kadaluarsa/gagal.
ALTER TABLE orders DROP CONSTRAINT IF EXISTS orders_payment_status_check;
ALTER TABLE orders
  ADD CONSTRAINT orders_payment_status_check
  CHECK (payment_status IN ('PENDING', 'PAID', 'EXPIRED', 'FAILED', 'REFUNDED'));

-- Satu transaksi gateway hanya boleh dipetakan ke satu order.
CREATE UNIQUE INDEX IF NOT EXISTS idx_orders_gateway_order_id
  ON orders(gateway_order_id) WHERE gateway_order_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_orders_payment_status ON orders(payment_status);

COMMENT ON COLUMN orders.payment_gateway IS
  'Penyedia pembayaran: MIDTRANS atau MOCK (mode demo).';
COMMENT ON COLUMN orders.gateway_order_id IS
  'order_id yang dikirim ke Midtrans; dipakai webhook untuk mencocokkan order.';
COMMENT ON COLUMN orders.gateway_status IS
  'Status mentah gateway: pending, settlement, expire, cancel, deny, failure, refund.';
COMMENT ON COLUMN orders.qr_string IS
  'Payload QRIS (EMVCo) untuk dirender menjadi QR di web pelanggan.';
COMMENT ON COLUMN orders.qr_url IS
  'URL gambar QR dari gateway (fallback bila qr_string tidak dirender lokal).';
