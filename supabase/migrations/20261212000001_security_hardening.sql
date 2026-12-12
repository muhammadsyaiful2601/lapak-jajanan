-- ============================================================================
-- Migrasi Keamanan Backend (Paket 3)
-- 1. Kolom orders.tracking_token (>=128-bit random, unik, server-generated)
-- 2. Tabel rate_limits + RPC atomik check_rate_limit
-- 3. RPC atomik create_online_order(payload jsonb)
-- 4. Tabel payment_audit_logs untuk audit simulasi pembayaran
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. Tracking token acak (192-bit hex) pada tabel orders
ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS tracking_token VARCHAR(64)
  DEFAULT encode(gen_random_bytes(24), 'hex');

UPDATE public.orders
SET tracking_token = encode(gen_random_bytes(24), 'hex')
WHERE tracking_token IS NULL;

ALTER TABLE public.orders
  ALTER COLUMN tracking_token SET DEFAULT encode(gen_random_bytes(24), 'hex'),
  ALTER COLUMN tracking_token SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_orders_tracking_token_unique
  ON public.orders(tracking_token);

COMMENT ON COLUMN public.orders.tracking_token IS
  'Token rahasia acak (>=128-bit) untuk URL pelacakan /track/:trackingToken.';

-- 2. Tabel rate limiting + RPC atomik
CREATE TABLE IF NOT EXISTS public.rate_limits (
  key TEXT PRIMARY KEY,
  window_start TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  count INT NOT NULL DEFAULT 1
);

ALTER TABLE public.rate_limits ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.rate_limits FROM anon, authenticated;
GRANT ALL ON TABLE public.rate_limits TO service_role;

CREATE OR REPLACE FUNCTION public.check_rate_limit(
  p_key TEXT,
  p_window_seconds INT DEFAULT 60,
  p_max_requests INT DEFAULT 10
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_now TIMESTAMPTZ := NOW();
  v_window INTERVAL := make_interval(secs => GREATEST(p_window_seconds, 1));
  v_record public.rate_limits%ROWTYPE;
  v_retry_after INT := 0;
BEGIN
  INSERT INTO public.rate_limits AS rl (key, window_start, count)
  VALUES (p_key, v_now, 1)
  ON CONFLICT (key) DO UPDATE
  SET
    window_start = CASE
      WHEN rl.window_start + v_window <= v_now THEN v_now
      ELSE rl.window_start
    END,
    count = CASE
      WHEN rl.window_start + v_window <= v_now THEN 1
      ELSE rl.count + 1
    END
  RETURNING * INTO v_record;

  IF v_record.count > p_max_requests THEN
    v_retry_after := GREATEST(
      1,
      CEIL(EXTRACT(EPOCH FROM ((v_record.window_start + v_window) - v_now)))::INT
    );
    RETURN jsonb_build_object(
      'allowed', FALSE,
      'count', v_record.count,
      'remaining', 0,
      'retry_after', v_retry_after
    );
  END IF;

  RETURN jsonb_build_object(
    'allowed', TRUE,
    'count', v_record.count,
    'remaining', GREATEST(p_max_requests - v_record.count, 0),
    'retry_after', 0
  );
END;
$$;

REVOKE ALL ON FUNCTION public.check_rate_limit(TEXT, INT, INT)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_rate_limit(TEXT, INT, INT)
  TO service_role;

-- 3. Pembuatan order + order_items secara atomik dalam satu transaksi
CREATE OR REPLACE FUNCTION public.create_online_order(payload JSONB)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_order_id UUID;
  v_ticket_code VARCHAR(20);
  v_tracking_token VARCHAR(64);
  v_items JSONB;
BEGIN
  IF payload IS NULL OR jsonb_typeof(payload) <> 'object' THEN
    RAISE EXCEPTION 'Payload order tidak valid.' USING ERRCODE = '22023';
  END IF;

  v_items := payload -> 'items';
  IF v_items IS NULL OR jsonb_typeof(v_items) <> 'array' OR jsonb_array_length(v_items) = 0 THEN
    RAISE EXCEPTION 'Daftar item pesanan tidak boleh kosong.' USING ERRCODE = '22023';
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
    total_amount,
    payment_gateway,
    gateway_order_id,
    gateway_status
  )
  VALUES (
    payload ->> 'ticket_code',
    (payload ->> 'location_id')::UUID,
    COALESCE(payload ->> 'order_source', 'WEB_QR'),
    payload ->> 'order_type',
    payload ->> 'customer_name',
    payload ->> 'customer_whatsapp',
    payload ->> 'delivery_address',
    CASE
      WHEN payload ? 'delivery_lat' AND jsonb_typeof(payload -> 'delivery_lat') = 'number'
        THEN (payload ->> 'delivery_lat')::DOUBLE PRECISION
      ELSE NULL
    END,
    CASE
      WHEN payload ? 'delivery_lng' AND jsonb_typeof(payload -> 'delivery_lng') = 'number'
        THEN (payload ->> 'delivery_lng')::DOUBLE PRECISION
      ELSE NULL
    END,
    COALESCE((payload ->> 'shipping_fee')::NUMERIC(12, 2), 0),
    payload ->> 'payment_method',
    COALESCE(payload ->> 'payment_status', 'PENDING'),
    COALESCE(payload ->> 'order_status', 'MENUNGGU_KONFIRMASI'),
    (payload ->> 'subtotal_amount')::NUMERIC(12, 2),
    COALESCE((payload ->> 'pb1_amount')::NUMERIC(12, 2), 0),
    (payload ->> 'total_amount')::NUMERIC(12, 2),
    payload ->> 'payment_gateway',
    payload ->> 'gateway_order_id',
    payload ->> 'gateway_status'
  )
  RETURNING id, ticket_code, tracking_token
  INTO v_order_id, v_ticket_code, v_tracking_token;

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
  SELECT
    v_order_id,
    (item ->> 'menu_id')::UUID,
    item ->> 'menu_name',
    COALESCE(item -> 'selected_toppings', '[]'::JSONB),
    (item ->> 'quantity')::INT,
    (item ->> 'unit_price')::NUMERIC(12, 2),
    (item ->> 'subtotal')::NUMERIC(12, 2),
    item ->> 'item_note'
  FROM jsonb_array_elements(v_items) AS item;

  RETURN jsonb_build_object(
    'id', v_order_id,
    'ticket_code', v_ticket_code,
    'tracking_token', v_tracking_token
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_online_order(JSONB)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_online_order(JSONB)
  TO service_role;

-- 4. Audit log simulasi pembayaran
CREATE TABLE IF NOT EXISTS public.payment_audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID REFERENCES public.orders(id) ON DELETE CASCADE,
  ticket_code VARCHAR(20) NOT NULL,
  action VARCHAR(50) NOT NULL,
  actor_id UUID,
  actor_email TEXT,
  actor_role TEXT,
  client_ip TEXT,
  metadata JSONB NOT NULL DEFAULT '{}'::JSONB,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.payment_audit_logs ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.payment_audit_logs FROM anon, authenticated;
GRANT ALL ON TABLE public.payment_audit_logs TO service_role;

CREATE INDEX IF NOT EXISTS idx_payment_audit_logs_order
  ON public.payment_audit_logs(order_id, created_at DESC);
