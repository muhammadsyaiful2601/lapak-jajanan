ALTER TABLE public.driver_assignments
  ADD COLUMN IF NOT EXISTS respond_response TEXT
    CHECK (respond_response IN ('ACCEPTED', 'REJECTED')),
  ADD COLUMN IF NOT EXISTS cancel_requested_assignment_id UUID;

CREATE TABLE IF NOT EXISTS public.order_status_idempotency (
  idempotency_key TEXT PRIMARY KEY,
  order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  next_status TEXT NOT NULL,
  rejection_reason TEXT,
  result JSONB NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.order_status_idempotency ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.order_status_idempotency FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.start_driver_assignment(
  p_order_id UUID,
  p_driver_id UUID,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_order public.orders%ROWTYPE;
  v_driver public.ojek_drivers%ROWTYPE;
  v_assignment public.driver_assignments%ROWTYPE;
BEGIN
  IF NOT public.is_m3_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN: Hanya admin yang dapat menugaskan ojek';
  END IF;
  IF p_order_id IS NULL OR p_driver_id IS NULL THEN
    RAISE EXCEPTION 'ASSIGNMENT_INVALID: order dan driver wajib diisi';
  END IF;
  IF p_idempotency_key IS NULL
     OR length(trim(p_idempotency_key)) < 8
     OR length(p_idempotency_key) > 200 THEN
    RAISE EXCEPTION 'IDEMPOTENCY_INVALID: Kunci idempotensi tidak valid';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('start:' || p_idempotency_key, 0)
  );
  SELECT a.* INTO v_assignment
  FROM public.driver_assignments a
  WHERE a.start_idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_assignment.order_id <> p_order_id
       OR v_assignment.driver_id <> p_driver_id THEN
      RAISE EXCEPTION 'IDEMPOTENCY_CONFLICT: Kunci digunakan untuk assignment berbeda';
    END IF;
    SELECT * INTO v_order
    FROM public.orders
    WHERE id = p_order_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
    END IF;
    SELECT * INTO v_driver
    FROM public.ojek_drivers
    WHERE id = p_driver_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'DRIVER_NOT_FOUND: Driver tidak ditemukan';
    END IF;
    SELECT * INTO v_assignment
    FROM public.driver_assignments
    WHERE start_idempotency_key = p_idempotency_key
    FOR UPDATE;
    RETURN jsonb_build_object(
      'success', true, 'idempotent_replay', true,
      'assignment_id', v_assignment.id, 'order_id', v_assignment.order_id,
      'driver_id', v_assignment.driver_id, 'status', v_assignment.status
    );
  END IF;

  SELECT * INTO v_order
  FROM public.orders
  WHERE id = p_order_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
  END IF;
  IF v_order.order_type <> 'DELIVERY' THEN
    RAISE EXCEPTION 'ASSIGNMENT_PICKUP: Pesanan pickup tidak dapat ditugaskan';
  END IF;
  IF v_order.order_status NOT IN ('MENUNGGU_KONFIRMASI', 'DIPROSES') THEN
    RAISE EXCEPTION 'ASSIGNMENT_STATUS: Status pesanan tidak mengizinkan penugasan';
  END IF;

  SELECT * INTO v_driver
  FROM public.ojek_drivers
  WHERE id = p_driver_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'DRIVER_NOT_FOUND: Driver tidak ditemukan';
  END IF;
  IF COALESCE(v_driver.is_online, false) <> true THEN
    RAISE EXCEPTION 'DRIVER_OFFLINE: Driver sedang offline';
  END IF;
  IF COALESCE(v_driver.is_busy, false) THEN
    RAISE EXCEPTION 'DRIVER_BUSY: Driver sedang memiliki assignment aktif';
  END IF;

  INSERT INTO public.driver_assignments (
    order_id, driver_id, status, start_idempotency_key
  )
  VALUES (
    p_order_id, p_driver_id, 'PENDING', p_idempotency_key
  )
  RETURNING * INTO v_assignment;

  UPDATE public.ojek_drivers
  SET is_busy = true
  WHERE id = p_driver_id;

  RETURN jsonb_build_object(
    'success', true, 'idempotent_replay', false,
    'assignment_id', v_assignment.id, 'order_id', v_assignment.order_id,
    'driver_id', v_assignment.driver_id, 'status', v_assignment.status
  );
END;
$$;

REVOKE ALL ON FUNCTION public.start_driver_assignment(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_driver_assignment(UUID, UUID, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.respond_driver_assignment(
  p_order_id UUID,
  p_driver_id UUID,
  p_response TEXT,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_order public.orders%ROWTYPE;
  v_driver public.ojek_drivers%ROWTYPE;
  v_assignment public.driver_assignments%ROWTYPE;
  v_response TEXT := upper(trim(COALESCE(p_response, '')));
BEGIN
  IF NOT public.is_m3_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN: Hanya admin yang dapat memproses respons';
  END IF;
  IF p_order_id IS NULL OR p_driver_id IS NULL THEN
    RAISE EXCEPTION 'ASSIGNMENT_INVALID: order dan driver wajib diisi';
  END IF;
  IF v_response NOT IN ('ACCEPTED', 'REJECTED') THEN
    RAISE EXCEPTION 'ASSIGNMENT_RESPONSE_INVALID: Respons harus ACCEPTED atau REJECTED';
  END IF;
  IF p_idempotency_key IS NULL
     OR length(trim(p_idempotency_key)) < 8
     OR length(p_idempotency_key) > 200 THEN
    RAISE EXCEPTION 'IDEMPOTENCY_INVALID: Kunci idempotensi tidak valid';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('respond:' || p_idempotency_key, 0)
  );
  SELECT a.* INTO v_assignment
  FROM public.driver_assignments a
  WHERE a.respond_idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_assignment.order_id <> p_order_id
       OR v_assignment.driver_id <> p_driver_id
       OR v_assignment.respond_response IS DISTINCT FROM v_response THEN
      RAISE EXCEPTION 'IDEMPOTENCY_CONFLICT: Kunci digunakan untuk respons berbeda';
    END IF;
    SELECT * INTO v_order
    FROM public.orders
    WHERE id = p_order_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
    END IF;
    PERFORM 1
    FROM public.ojek_drivers
    WHERE id = p_driver_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'DRIVER_NOT_FOUND: Driver tidak ditemukan';
    END IF;
    SELECT * INTO v_assignment
    FROM public.driver_assignments
    WHERE id = v_assignment.id
    FOR UPDATE;
    RETURN jsonb_build_object(
      'success', true, 'idempotent_replay', true,
      'assignment_id', v_assignment.id, 'order_id', v_assignment.order_id,
      'driver_id', v_assignment.driver_id, 'status', v_assignment.status,
      'response', v_response
    );
  END IF;

  SELECT * INTO v_order
  FROM public.orders
  WHERE id = p_order_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
  END IF;
  IF v_order.order_status NOT IN ('MENUNGGU_KONFIRMASI', 'DIPROSES') THEN
    RAISE EXCEPTION 'ASSIGNMENT_STATUS: Status pesanan tidak mengizinkan respons';
  END IF;

  PERFORM 1
  FROM public.ojek_drivers
  WHERE id = p_driver_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'DRIVER_NOT_FOUND: Driver tidak ditemukan';
  END IF;

  SELECT a.* INTO v_assignment
  FROM public.driver_assignments a
  WHERE a.order_id = p_order_id
    AND a.driver_id = p_driver_id
    AND a.status = 'PENDING'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ASSIGNMENT_PENDING_NOT_FOUND: Assignment aktif tidak ditemukan';
  END IF;

  SELECT * INTO v_driver
  FROM public.ojek_drivers
  WHERE id = p_driver_id;

  IF v_response = 'ACCEPTED' THEN
    IF COALESCE(v_driver.is_online, false) <> true THEN
      RAISE EXCEPTION 'DRIVER_OFFLINE: Driver sedang offline';
    END IF;
    IF EXISTS (
      SELECT 1
      FROM public.driver_assignments a
      WHERE a.driver_id = p_driver_id
        AND a.status IN ('PENDING', 'ACCEPTED')
        AND a.id <> v_assignment.id
    ) THEN
      RAISE EXCEPTION 'DRIVER_BUSY: Driver memiliki assignment aktif lain';
    END IF;

    UPDATE public.driver_assignments
    SET status = 'ACCEPTED',
        respond_idempotency_key = p_idempotency_key,
        respond_response = v_response,
        responded_at = NOW(),
        updated_at = NOW()
    WHERE id = v_assignment.id;

    UPDATE public.orders
    SET ojek_id = p_driver_id,
        updated_at = NOW()
    WHERE id = p_order_id;

    UPDATE public.ojek_drivers
    SET is_busy = true
    WHERE id = p_driver_id;
  ELSE
    UPDATE public.driver_assignments
    SET status = 'REJECTED',
        respond_idempotency_key = p_idempotency_key,
        respond_response = v_response,
        responded_at = NOW(),
        updated_at = NOW()
    WHERE id = v_assignment.id;

    UPDATE public.ojek_drivers d
    SET is_busy = EXISTS (
      SELECT 1
      FROM public.driver_assignments a
      WHERE a.driver_id = d.id
        AND a.status IN ('PENDING', 'ACCEPTED')
    )
    WHERE d.id = p_driver_id;
  END IF;

  RETURN jsonb_build_object(
    'success', true, 'idempotent_replay', false,
    'assignment_id', v_assignment.id, 'order_id', p_order_id,
    'driver_id', p_driver_id, 'status', v_response
  );
END;
$$;

REVOKE ALL ON FUNCTION public.respond_driver_assignment(UUID, UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.respond_driver_assignment(UUID, UUID, TEXT, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.cancel_driver_assignment(
  p_order_id UUID,
  p_assignment_id UUID DEFAULT NULL,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_order public.orders%ROWTYPE;
  v_driver_id UUID;
  v_assignment public.driver_assignments%ROWTYPE;
BEGIN
  IF NOT public.is_m3_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN: Hanya admin yang dapat membatalkan assignment';
  END IF;
  IF p_order_id IS NULL THEN
    RAISE EXCEPTION 'ASSIGNMENT_INVALID: order wajib diisi';
  END IF;
  IF p_idempotency_key IS NULL
     OR length(trim(p_idempotency_key)) < 8
     OR length(p_idempotency_key) > 200 THEN
    RAISE EXCEPTION 'IDEMPOTENCY_INVALID: Kunci idempotensi tidak valid';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('cancel:' || p_idempotency_key, 0)
  );
  SELECT a.* INTO v_assignment
  FROM public.driver_assignments a
  WHERE a.cancel_idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_assignment.order_id <> p_order_id
       OR v_assignment.cancel_requested_assignment_id
            IS DISTINCT FROM p_assignment_id THEN
      RAISE EXCEPTION 'IDEMPOTENCY_CONFLICT: Kunci digunakan untuk pembatalan berbeda';
    END IF;
    SELECT * INTO v_order
    FROM public.orders
    WHERE id = p_order_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
    END IF;
    PERFORM 1
    FROM public.ojek_drivers
    WHERE id = v_assignment.driver_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'DRIVER_NOT_FOUND: Driver tidak ditemukan';
    END IF;
    SELECT * INTO v_assignment
    FROM public.driver_assignments
    WHERE id = v_assignment.id
    FOR UPDATE;
    RETURN jsonb_build_object(
      'success', true, 'idempotent_replay', true,
      'assignment_id', v_assignment.id, 'order_id', v_assignment.order_id,
      'driver_id', v_assignment.driver_id, 'status', 'CANCELLED'
    );
  END IF;

  SELECT * INTO v_order
  FROM public.orders
  WHERE id = p_order_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
  END IF;

  SELECT a.driver_id INTO v_driver_id
  FROM public.driver_assignments a
  WHERE a.order_id = p_order_id
    AND (p_assignment_id IS NULL OR a.id = p_assignment_id)
    AND a.status IN ('PENDING', 'ACCEPTED')
  ORDER BY a.created_at DESC
  LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ASSIGNMENT_ACTIVE_NOT_FOUND: Assignment aktif tidak ditemukan';
  END IF;

  PERFORM 1
  FROM public.ojek_drivers
  WHERE id = v_driver_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'DRIVER_NOT_FOUND: Driver tidak ditemukan';
  END IF;

  SELECT a.* INTO v_assignment
  FROM public.driver_assignments a
  WHERE a.order_id = p_order_id
    AND a.driver_id = v_driver_id
    AND (p_assignment_id IS NULL OR a.id = p_assignment_id)
    AND a.status IN ('PENDING', 'ACCEPTED')
  ORDER BY a.created_at DESC
  LIMIT 1
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ASSIGNMENT_ACTIVE_NOT_FOUND: Assignment aktif tidak ditemukan';
  END IF;

  UPDATE public.driver_assignments
  SET status = 'CANCELLED',
      cancel_idempotency_key = p_idempotency_key,
      cancel_requested_assignment_id = p_assignment_id,
      cancelled_at = NOW(),
      updated_at = NOW()
  WHERE id = v_assignment.id;

  IF v_assignment.status = 'ACCEPTED' THEN
    UPDATE public.orders
    SET ojek_id = NULL,
        updated_at = NOW()
    WHERE id = p_order_id AND ojek_id = v_assignment.driver_id;
  END IF;

  UPDATE public.ojek_drivers d
  SET is_busy = EXISTS (
    SELECT 1
    FROM public.driver_assignments a
    WHERE a.driver_id = d.id
      AND a.status IN ('PENDING', 'ACCEPTED')
  )
  WHERE d.id = v_assignment.driver_id;

  RETURN jsonb_build_object(
    'success', true, 'idempotent_replay', false,
    'assignment_id', v_assignment.id, 'order_id', v_assignment.order_id,
    'driver_id', v_assignment.driver_id, 'status', 'CANCELLED'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.cancel_driver_assignment(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_driver_assignment(UUID, UUID, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.transition_order_status(
  p_order_id UUID,
  p_next_status TEXT,
  p_rejection_reason TEXT DEFAULT NULL,
  p_idempotency_key TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_order public.orders%ROWTYPE;
  v_next TEXT := upper(trim(COALESCE(p_next_status, '')));
  v_reason TEXT := NULLIF(trim(p_rejection_reason), '');
  v_previous_request public.order_status_idempotency%ROWTYPE;
  v_result JSONB;
BEGIN
  IF NOT public.is_m3_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN: Hanya admin yang dapat mengubah status pesanan';
  END IF;
  IF p_order_id IS NULL THEN
    RAISE EXCEPTION 'ORDER_INVALID: ID pesanan wajib diisi';
  END IF;
  IF v_next NOT IN ('MENUNGGU_KONFIRMASI', 'DIPROSES', 'DIANTAR', 'SELESAI', 'DITOLAK') THEN
    RAISE EXCEPTION 'ORDER_STATUS_INVALID: Status pesanan tidak dikenali';
  END IF;
  IF v_next = 'DITOLAK' AND v_reason IS NULL THEN
    RAISE EXCEPTION 'REJECTION_REASON_REQUIRED: Alasan penolakan wajib diisi';
  END IF;
  IF p_idempotency_key IS NULL
     OR length(trim(p_idempotency_key)) < 8
     OR length(p_idempotency_key) > 200 THEN
    RAISE EXCEPTION 'IDEMPOTENCY_INVALID: Kunci idempotensi tidak valid';
  END IF;

  PERFORM pg_advisory_xact_lock(
    hashtextextended('transition:' || p_idempotency_key, 0)
  );
  SELECT r.* INTO v_previous_request
  FROM public.order_status_idempotency r
  WHERE r.idempotency_key = p_idempotency_key;
  IF FOUND THEN
    IF v_previous_request.order_id <> p_order_id
       OR v_previous_request.next_status <> v_next
       OR v_previous_request.rejection_reason IS DISTINCT FROM v_reason THEN
      RAISE EXCEPTION 'IDEMPOTENCY_CONFLICT: Kunci digunakan untuk perubahan status berbeda';
    END IF;
    SELECT * INTO v_order
    FROM public.orders
    WHERE id = p_order_id
    FOR UPDATE;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
    END IF;
    RETURN v_previous_request.result
      || jsonb_build_object(
        'idempotent_replay', true,
        'order_status', v_order.order_status
      );
  END IF;

  SELECT * INTO v_order
  FROM public.orders
  WHERE id = p_order_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
  END IF;

  IF v_order.order_status IS DISTINCT FROM v_next THEN
    IF v_order.order_status = 'MENUNGGU_KONFIRMASI'
       AND v_next NOT IN ('DIPROSES', 'DITOLAK') THEN
      RAISE EXCEPTION 'ORDER_TRANSITION_INVALID';
    END IF;
    IF v_order.order_status = 'DIPROSES'
       AND v_next NOT IN ('DIANTAR', 'DITOLAK') THEN
      RAISE EXCEPTION 'ORDER_TRANSITION_INVALID';
    END IF;
    IF v_order.order_status = 'DIANTAR' AND v_next <> 'SELESAI' THEN
      RAISE EXCEPTION 'ORDER_TRANSITION_INVALID';
    END IF;
    IF v_order.order_status IN ('SELESAI', 'DITOLAK') THEN
      RAISE EXCEPTION 'ORDER_TRANSITION_INVALID';
    END IF;

    UPDATE public.orders
    SET order_status = v_next,
        confirmed_at = CASE WHEN v_next = 'DIPROSES' THEN COALESCE(confirmed_at, NOW()) ELSE confirmed_at END,
        processed_at = CASE WHEN v_next = 'DIPROSES' THEN COALESCE(processed_at, NOW()) ELSE processed_at END,
        delivered_at = CASE WHEN v_next = 'DIANTAR' THEN COALESCE(delivered_at, NOW()) ELSE delivered_at END,
        completed_at = CASE WHEN v_next = 'SELESAI' THEN COALESCE(completed_at, NOW()) ELSE completed_at END,
        rejected_at = CASE WHEN v_next = 'DITOLAK' THEN COALESCE(rejected_at, NOW()) ELSE rejected_at END,
        rejection_reason = CASE WHEN v_next = 'DITOLAK' THEN v_reason ELSE rejection_reason END,
        updated_at = NOW()
    WHERE id = p_order_id;
  END IF;

  v_result := jsonb_build_object(
    'success', true, 'idempotent_replay', false,
    'order_id', p_order_id, 'order_status', v_next
  );
  INSERT INTO public.order_status_idempotency (
    idempotency_key, order_id, next_status, rejection_reason, result
  )
  VALUES (
    p_idempotency_key, p_order_id, v_next, v_reason, v_result
  );
  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.transition_order_status(UUID, TEXT, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.transition_order_status(UUID, TEXT, TEXT, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.handle_order_assignment_terminal()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_driver_id UUID;
  v_assignment_id UUID;
  v_assignment_status TEXT;
BEGIN
  IF NEW.order_status IN ('SELESAI', 'DITOLAK')
     AND OLD.order_status IS DISTINCT FROM NEW.order_status THEN
    FOR v_driver_id IN
      SELECT a.driver_id
      FROM public.driver_assignments a
      WHERE a.order_id = NEW.id
        AND a.status IN ('PENDING', 'ACCEPTED')
      ORDER BY a.driver_id
    LOOP
      PERFORM 1
      FROM public.ojek_drivers
      WHERE id = v_driver_id
      FOR UPDATE;

      SELECT a.id, a.status INTO v_assignment_id, v_assignment_status
      FROM public.driver_assignments a
      WHERE a.order_id = NEW.id
        AND a.driver_id = v_driver_id
        AND a.status IN ('PENDING', 'ACCEPTED')
      FOR UPDATE;

      IF FOUND THEN
        UPDATE public.driver_assignments
        SET status = 'CANCELLED',
            cancelled_at = NOW(),
            updated_at = NOW()
        WHERE id = v_assignment_id;

        IF v_assignment_status = 'ACCEPTED' THEN
          UPDATE public.orders
          SET ojek_id = NULL,
              updated_at = NOW()
          WHERE id = NEW.id AND ojek_id = v_driver_id;
        END IF;

        UPDATE public.ojek_drivers d
        SET is_busy = EXISTS (
          SELECT 1
          FROM public.driver_assignments a
          WHERE a.driver_id = d.id
            AND a.status IN ('PENDING', 'ACCEPTED')
        )
        WHERE d.id = v_driver_id;
      END IF;
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE UPDATE ON TABLE public.orders FROM authenticated;
REVOKE UPDATE (
  ojek_id, order_status, confirmed_at, processed_at, delivered_at,
  completed_at, rejected_at, rejection_reason, updated_at
) ON TABLE public.orders FROM authenticated;
REVOKE UPDATE ON TABLE public.ojek_drivers FROM authenticated;
REVOKE UPDATE (is_busy) ON TABLE public.ojek_drivers FROM authenticated;
GRANT UPDATE (name, whatsapp_number, vehicle_plate, is_online)
  ON TABLE public.ojek_drivers TO authenticated;

DROP TRIGGER IF EXISTS orders_handle_assignment_terminal ON public.orders;
CREATE TRIGGER orders_handle_assignment_terminal
  AFTER UPDATE OF order_status ON public.orders
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_order_assignment_terminal();