-- ============================================================================
-- Migration 001: Realtime Katalog (Menus, Toppings, Categories, Shipping Rates)
--                & Atomic Order Creation RPC untuk Edge Function
-- Jalankan setelah database_schema.sql dan rls_policies.sql.
-- Bersifat idempotent (aman dijalankan ulang).
-- ============================================================================

-- 1. Ubah policy SELECT publik pada menus & menu_toppings menjadi USING (true)
--    agar item berstatus "Habis" (is_available = false) tetap terlihat di
--    katalog/detail menu dan perubahan status dikirim melalui Supabase Realtime.
--    Hanya akses SELECT (read-only); INSERT/UPDATE/DELETE tetap khusus admin.
DROP POLICY IF EXISTS "public_read_available_menus" ON menus;
DROP POLICY IF EXISTS "public_read_all_menus" ON menus;
CREATE POLICY "public_read_all_menus"
  ON menus FOR SELECT TO anon, authenticated
  USING (true);

DROP POLICY IF EXISTS "public_read_available_toppings" ON menu_toppings;
DROP POLICY IF EXISTS "public_read_all_toppings" ON menu_toppings;
CREATE POLICY "public_read_all_toppings"
  ON menu_toppings FOR SELECT TO anon, authenticated
  USING (true);

-- 2. Daftarkan tabel katalog & tarif ke publication supabase_realtime
DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE menu_toppings;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE categories;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE shipping_rates;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- 3. Fungsi atomik untuk membuat pesanan + detail item dalam satu transaksi.
--    Hanya boleh dieksekusi oleh service_role (dipanggil dari Edge Function create-order).
CREATE OR REPLACE FUNCTION public.create_order_atomic(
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
  created_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
DECLARE
  v_order_id UUID;
  v_created_at TIMESTAMPTZ;
  v_item JSONB;
BEGIN
  IF jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
    RAISE EXCEPTION 'Daftar item pesanan tidak boleh kosong';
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

  RETURN QUERY
  SELECT
    v_order_id,
    p_ticket_code,
    p_subtotal_amount,
    p_pb1_amount,
    p_shipping_fee,
    p_total_amount,
    v_created_at;
END;
$$;

REVOKE ALL ON FUNCTION public.create_order_atomic(
  VARCHAR, UUID, VARCHAR, VARCHAR, VARCHAR, VARCHAR, TEXT, DOUBLE PRECISION,
  DOUBLE PRECISION, NUMERIC, VARCHAR, NUMERIC, NUMERIC, NUMERIC, JSONB
) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.create_order_atomic(
  VARCHAR, UUID, VARCHAR, VARCHAR, VARCHAR, VARCHAR, TEXT, DOUBLE PRECISION,
  DOUBLE PRECISION, NUMERIC, VARCHAR, NUMERIC, NUMERIC, NUMERIC, JSONB
) TO service_role;
