-- ============================================================================
-- Migration 002: Idempotency Key Checkout & Rate Limiting Edge Functions
-- Jalankan setelah 001_realtime_catalog_and_order_rpc.sql.
-- Bersifat idempotent dan aman terhadap data yang sudah ada.
-- ============================================================================

-- 1. Tabel idempotency key untuk mencegah pesanan ganda saat retry/double-submit.
CREATE TABLE IF NOT EXISTS public.order_idempotency_keys (
  idempotency_key TEXT PRIMARY KEY,
  request_fingerprint TEXT NOT NULL,
  order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_order_idempotency_created_at
  ON public.order_idempotency_keys(created_at DESC);

ALTER TABLE public.order_idempotency_keys ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.order_idempotency_keys FROM PUBLIC, anon, authenticated;

-- 2. Tabel rate limiting untuk endpoint publik (track-order & order-history).
CREATE TABLE IF NOT EXISTS public.edge_rate_limits (
  scope TEXT NOT NULL,
  identifier TEXT NOT NULL,
  window_start TIMESTAMPTZ NOT NULL,
  attempt_count INT NOT NULL DEFAULT 1,
  PRIMARY KEY (scope, identifier, window_start)
);

ALTER TABLE public.edge_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.edge_rate_limits FROM PUBLIC, anon, authenticated;

-- 3. Fungsi rate limit atomik (hanya boleh dipanggil oleh service_role).
CREATE OR REPLACE FUNCTION public.check_rate_limit(
  p_scope TEXT,
  p_identifier TEXT,
  p_max_attempts INT DEFAULT 20,
  p_window_seconds INT DEFAULT 60
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_window_start TIMESTAMPTZ;
  v_attempts INT;
BEGIN
  IF p_max_attempts <= 0 OR p_window_seconds <= 0 THEN
    RETURN FALSE;
  END IF;

  v_window_start := to_timestamp(
    floor(extract(epoch FROM now()) / p_window_seconds) * p_window_seconds
  );

  INSERT INTO public.edge_rate_limits (scope, identifier, window_start, attempt_count)
  VALUES (p_scope, p_identifier, v_window_start, 1)
  ON CONFLICT (scope, identifier, window_start)
  DO UPDATE SET attempt_count = public.edge_rate_limits.attempt_count + 1
  RETURNING attempt_count INTO v_attempts;

  RETURN v_attempts <= p_max_attempts;
END;
$$;

REVOKE ALL ON FUNCTION public.check_rate_limit(TEXT, TEXT, INT, INT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_rate_limit(TEXT, TEXT, INT, INT)
  TO service_role;

-- 4. RPC pembuatan pesanan idempoten & transaksional (hanya service_role).
CREATE OR REPLACE FUNCTION public.create_order_idempotent(
  p_idempotency_key TEXT,
  p_request_fingerprint TEXT,
  p_ticket_code VARCHAR(20),
  p_location_id UUID,
  p_order_source VARCHAR(20),
  p_order_type VARCHAR(20),
  p_customer_name VARCHAR(100),
  p_customer_whatsapp VARCHAR(25),
  p_delivery_address TEXT,
  p_delivery_lat DOUBLE PRECISION,
  p_delivery_lng DOUBLE PRECISION,
  p_shipping_fee NUMERIC(12, 2),
  p_payment_method VARCHAR(20),
  p_subtotal_amount NUMERIC(12, 2),
  p_pb1_amount NUMERIC(12, 2),
  p_total_amount NUMERIC(12, 2),
  p_items JSONB
)
RETURNS TABLE (
  id UUID,
  ticket_code VARCHAR(20),
  subtotal_amount NUMERIC(12, 2),
  pb1_amount NUMERIC(12, 2),
  shipping_fee NUMERIC(12, 2),
  total_amount NUMERIC(12, 2),
  created_at TIMESTAMPTZ,
  idempotent_replay BOOLEAN
)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_existing_order_id UUID;
  v_existing_fingerprint TEXT;
  v_order_id UUID;
  v_created_at TIMESTAMPTZ;
  v_item JSONB;
BEGIN
  IF p_idempotency_key IS NULL OR length(trim(p_idempotency_key)) < 8 THEN
    RAISE EXCEPTION 'IDEMPOTENCY_INVALID: Idempotency key wajib diisi';
  END IF;

  IF p_request_fingerprint IS NULL OR length(trim(p_request_fingerprint)) = 0 THEN
    RAISE EXCEPTION 'IDEMPOTENCY_INVALID: Fingerprint permintaan wajib diisi';
  END IF;

  IF jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Daftar item pesanan tidak boleh kosong';
  END IF;

  -- Serialisasi request konkuren dengan idempotency key yang sama dalam 1 transaksi.
  PERFORM pg_advisory_xact_lock(hashtext(p_idempotency_key));

  SELECT k.order_id, k.request_fingerprint
  INTO v_existing_order_id, v_existing_fingerprint
  FROM public.order_idempotency_keys k
  WHERE k.idempotency_key = p_idempotency_key;

  IF v_existing_order_id IS NOT NULL THEN
    IF v_existing_fingerprint <> p_request_fingerprint THEN
      RAISE EXCEPTION 'IDEMPOTENCY_CONFLICT: Idempotency key sudah digunakan untuk payload berbeda';
    END IF;

    RETURN QUERY
    SELECT
      o.id,
      o.ticket_code,
      o.subtotal_amount,
      o.pb1_amount,
      o.shipping_fee,
      o.total_amount,
      o.created_at,
      TRUE AS idempotent_replay
    FROM public.orders o
    WHERE o.id = v_existing_order_id;
    RETURN;
  END IF;

  INSERT INTO public.orders (
    ticket_code,
    location_id,
    order_source,
    order_type,
    customer_name,
    customer_whatsapp,
    delivery_address,
    delivery_lat,
    delivery_lng,
    shipping_fee,
    payment_method,
    payment_status,
    order_status,
    subtotal_amount,
    pb1_amount,
    total_amount
  )
  VALUES (
    p_ticket_code,
    p_location_id,
    p_order_source,
    p_order_type,
    p_customer_name,
    p_customer_whatsapp,
    p_delivery_address,
    p_delivery_lat,
    p_delivery_lng,
    p_shipping_fee,
    p_payment_method,
    'PENDING',
    'MENUNGGU_KONFIRMASI',
    p_subtotal_amount,
    p_pb1_amount,
    p_total_amount
  )
  RETURNING orders.id, orders.created_at
  INTO v_order_id, v_created_at;

  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items)
  LOOP
    INSERT INTO public.order_items (
      order_id,
      menu_id,
      menu_name,
      selected_toppings,
      quantity,
      unit_price,
      subtotal,
      item_note
    )
    VALUES (
      v_order_id,
      (v_item ->> 'menu_id')::UUID,
      v_item ->> 'menu_name',
      COALESCE(v_item -> 'selected_toppings', '[]'::jsonb),
      (v_item ->> 'quantity')::INT,
      (v_item ->> 'unit_price')::NUMERIC(12, 2),
      (v_item ->> 'subtotal')::NUMERIC(12, 2),
      NULLIF(v_item ->> 'item_note', '')
    );
  END LOOP;

  INSERT INTO public.order_idempotency_keys (
    idempotency_key,
    request_fingerprint,
    order_id
  )
  VALUES (
    p_idempotency_key,
    p_request_fingerprint,
    v_order_id
  );

  RETURN QUERY
  SELECT
    v_order_id,
    p_ticket_code,
    p_subtotal_amount,
    p_pb1_amount,
    p_shipping_fee,
    p_total_amount,
    v_created_at,
    FALSE AS idempotent_replay;
END;
$$;

REVOKE ALL ON FUNCTION public.create_order_idempotent(
  TEXT, TEXT, VARCHAR, UUID, VARCHAR, VARCHAR, VARCHAR, VARCHAR, TEXT,
  DOUBLE PRECISION, DOUBLE PRECISION, NUMERIC, VARCHAR, NUMERIC, NUMERIC,
  NUMERIC, JSONB
) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.create_order_idempotent(
  TEXT, TEXT, VARCHAR, UUID, VARCHAR, VARCHAR, VARCHAR, VARCHAR, TEXT,
  DOUBLE PRECISION, DOUBLE PRECISION, NUMERIC, VARCHAR, NUMERIC, NUMERIC,
  NUMERIC, JSONB
) TO service_role;
