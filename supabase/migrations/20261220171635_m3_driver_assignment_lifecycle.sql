CREATE TABLE IF NOT EXISTS public.driver_assignments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  driver_id UUID NOT NULL REFERENCES public.ojek_drivers(id) ON DELETE RESTRICT,
  status TEXT NOT NULL DEFAULT 'PENDING'
    CHECK (status IN ('PENDING', 'ACCEPTED', 'REJECTED', 'CANCELLED')),
  start_idempotency_key TEXT,
  respond_idempotency_key TEXT,
  cancel_idempotency_key TEXT,
  rejection_reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  responded_at TIMESTAMPTZ,
  cancelled_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_driver_assignments_active_order
  ON public.driver_assignments(order_id)
  WHERE status IN ('PENDING', 'ACCEPTED');

CREATE UNIQUE INDEX IF NOT EXISTS uq_driver_assignments_active_driver
  ON public.driver_assignments(driver_id)
  WHERE status IN ('PENDING', 'ACCEPTED');

CREATE UNIQUE INDEX IF NOT EXISTS uq_driver_assignments_start_key
  ON public.driver_assignments(start_idempotency_key)
  WHERE start_idempotency_key IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_driver_assignments_respond_key
  ON public.driver_assignments(respond_idempotency_key)
  WHERE respond_idempotency_key IS NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS uq_driver_assignments_cancel_key
  ON public.driver_assignments(cancel_idempotency_key)
  WHERE cancel_idempotency_key IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_driver_assignments_order
  ON public.driver_assignments(order_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_driver_assignments_driver
  ON public.driver_assignments(driver_id, created_at DESC);

ALTER TABLE public.driver_assignments ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.driver_assignments FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.driver_assignments TO authenticated;

DROP POLICY IF EXISTS "admin_manage_driver_assignments" ON public.driver_assignments;
CREATE POLICY "admin_manage_driver_assignments"
  ON public.driver_assignments FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'admin');

DROP POLICY IF EXISTS "owner_read_driver_assignments" ON public.driver_assignments;
CREATE POLICY "owner_read_driver_assignments"
  ON public.driver_assignments FOR SELECT TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');

REVOKE UPDATE (ojek_id) ON TABLE public.orders FROM authenticated;
REVOKE UPDATE (is_busy) ON TABLE public.ojek_drivers FROM authenticated;

CREATE OR REPLACE FUNCTION public.is_m3_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
  SELECT auth.uid() IS NOT NULL
     AND COALESCE((SELECT auth.jwt() -> 'app_metadata' ->> 'role'), '') = 'admin';
$$;

REVOKE ALL ON FUNCTION public.is_m3_admin() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.is_m3_admin() TO authenticated;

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

  IF p_idempotency_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtextextended(p_idempotency_key, 0));
    SELECT a.* INTO v_assignment
    FROM public.driver_assignments a
    WHERE a.start_idempotency_key = p_idempotency_key;
    IF FOUND THEN
      IF v_assignment.order_id <> p_order_id OR v_assignment.driver_id <> p_driver_id THEN
        RAISE EXCEPTION 'IDEMPOTENCY_CONFLICT: Idempotency key digunakan untuk assignment berbeda';
      END IF;
      RETURN jsonb_build_object(
        'success', true, 'idempotent_replay', true,
        'assignment_id', v_assignment.id, 'order_id', v_assignment.order_id,
        'driver_id', v_assignment.driver_id, 'status', v_assignment.status
      );
    END IF;
  END IF;

  SELECT * INTO v_order FROM public.orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
  END IF;
  IF v_order.order_type <> 'DELIVERY' THEN
    RAISE EXCEPTION 'ASSIGNMENT_PICKUP: Pesanan pickup tidak dapat ditugaskan';
  END IF;
  IF v_order.order_status NOT IN ('MENUNGGU_KONFIRMASI', 'DIPROSES') THEN
    RAISE EXCEPTION 'ASSIGNMENT_STATUS: Status pesanan tidak mengizinkan penugasan';
  END IF;

  SELECT * INTO v_driver FROM public.ojek_drivers WHERE id = p_driver_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'DRIVER_NOT_FOUND: Driver tidak ditemukan';
  END IF;
  IF COALESCE(v_driver.is_online, false) <> true THEN
    RAISE EXCEPTION 'DRIVER_OFFLINE: Driver sedang offline';
  END IF;
  IF COALESCE(v_driver.is_busy, false) THEN
    RAISE EXCEPTION 'DRIVER_BUSY: Driver sedang memiliki assignment aktif';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.driver_assignments
    WHERE order_id = p_order_id AND status IN ('PENDING', 'ACCEPTED')
  ) THEN
    RAISE EXCEPTION 'ASSIGNMENT_EXISTS: Pesanan sudah memiliki assignment aktif';
  END IF;

  INSERT INTO public.driver_assignments (
    order_id, driver_id, status, start_idempotency_key
  )
  VALUES (
    p_order_id, p_driver_id, 'PENDING', p_idempotency_key
  )
  RETURNING * INTO v_assignment;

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
  v_assignment public.driver_assignments%ROWTYPE;
  v_order public.orders%ROWTYPE;
  v_driver public.ojek_drivers%ROWTYPE;
  v_response TEXT := upper(trim(COALESCE(p_response, '')));
BEGIN
  IF NOT public.is_m3_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN: Hanya admin yang dapat memproses respons';
  END IF;
  IF v_response NOT IN ('ACCEPTED', 'REJECTED') THEN
    RAISE EXCEPTION 'ASSIGNMENT_RESPONSE_INVALID: Respons harus ACCEPTED atau REJECTED';
  END IF;

  IF p_idempotency_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtextextended(p_idempotency_key, 0));
    SELECT a.* INTO v_assignment
    FROM public.driver_assignments a
    WHERE a.respond_idempotency_key = p_idempotency_key;
    IF FOUND THEN
      IF v_assignment.order_id <> p_order_id
         OR v_assignment.driver_id <> p_driver_id
         OR (v_response = 'ACCEPTED' AND v_assignment.status <> 'ACCEPTED')
         OR (v_response = 'REJECTED' AND v_assignment.status <> 'REJECTED') THEN
        RAISE EXCEPTION 'IDEMPOTENCY_CONFLICT: Idempotency key digunakan untuk respons berbeda';
      END IF;
      RETURN jsonb_build_object(
        'success', true, 'idempotent_replay', true,
        'assignment_id', v_assignment.id, 'order_id', v_assignment.order_id,
        'driver_id', v_assignment.driver_id, 'status', v_assignment.status
      );
    END IF;
  END IF;

  SELECT * INTO v_assignment
  FROM public.driver_assignments
  WHERE order_id = p_order_id
    AND driver_id = p_driver_id
    AND status = 'PENDING'
  ORDER BY created_at DESC
  LIMIT 1
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ASSIGNMENT_PENDING_NOT_FOUND: Assignment aktif tidak ditemukan';
  END IF;

  SELECT * INTO v_order FROM public.orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
  END IF;

  SELECT * INTO v_driver FROM public.ojek_drivers WHERE id = p_driver_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'DRIVER_NOT_FOUND: Driver tidak ditemukan';
  END IF;

  IF v_response = 'ACCEPTED' THEN
    IF COALESCE(v_driver.is_online, false) <> true THEN
      RAISE EXCEPTION 'DRIVER_OFFLINE: Driver sedang offline';
    END IF;
    IF COALESCE(v_driver.is_busy, false) THEN
      RAISE EXCEPTION 'DRIVER_BUSY: Driver sedang memiliki assignment aktif';
    END IF;

    UPDATE public.driver_assignments
    SET status = 'ACCEPTED',
        respond_idempotency_key = p_idempotency_key,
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
        responded_at = NOW(),
        updated_at = NOW()
    WHERE id = v_assignment.id;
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
  v_assignment public.driver_assignments%ROWTYPE;
  v_order public.orders%ROWTYPE;
BEGIN
  IF NOT public.is_m3_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN: Hanya admin yang dapat membatalkan assignment';
  END IF;

  IF p_idempotency_key IS NOT NULL THEN
    PERFORM pg_advisory_xact_lock(hashtextextended(p_idempotency_key, 0));
    SELECT a.* INTO v_assignment
    FROM public.driver_assignments a
    WHERE a.cancel_idempotency_key = p_idempotency_key;
    IF FOUND THEN
      IF v_assignment.order_id <> p_order_id
         OR (p_assignment_id IS NOT NULL AND v_assignment.id <> p_assignment_id) THEN
        RAISE EXCEPTION 'IDEMPOTENCY_CONFLICT: Idempotency key digunakan untuk pembatalan berbeda';
      END IF;
      RETURN jsonb_build_object(
        'success', true, 'idempotent_replay', true,
        'assignment_id', v_assignment.id, 'order_id', v_assignment.order_id,
        'driver_id', v_assignment.driver_id, 'status', v_assignment.status
      );
    END IF;
  END IF;

  SELECT * INTO v_assignment
  FROM public.driver_assignments
  WHERE order_id = p_order_id
    AND (p_assignment_id IS NULL OR id = p_assignment_id)
    AND status IN ('PENDING', 'ACCEPTED')
  ORDER BY created_at DESC
  LIMIT 1
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'ASSIGNMENT_ACTIVE_NOT_FOUND: Assignment aktif tidak ditemukan';
  END IF;

  SELECT * INTO v_order FROM public.orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
  END IF;

  UPDATE public.driver_assignments
  SET status = 'CANCELLED',
      cancel_idempotency_key = p_idempotency_key,
      cancelled_at = NOW(),
      updated_at = NOW()
  WHERE id = v_assignment.id;

  IF v_assignment.status = 'ACCEPTED' THEN
    UPDATE public.orders
    SET ojek_id = NULL,
        updated_at = NOW()
    WHERE id = p_order_id AND ojek_id = v_assignment.driver_id;

    UPDATE public.ojek_drivers d
    SET is_busy = EXISTS (
      SELECT 1 FROM public.driver_assignments a
      WHERE a.driver_id = d.id
        AND a.status IN ('PENDING', 'ACCEPTED')
    )
    WHERE d.id = v_assignment.driver_id;
  END IF;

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
BEGIN
  IF NOT public.is_m3_admin() THEN
    RAISE EXCEPTION 'FORBIDDEN: Hanya admin yang dapat mengubah status pesanan';
  END IF;
  IF v_next NOT IN ('MENUNGGU_KONFIRMASI', 'DIPROSES', 'DIANTAR', 'SELESAI', 'DITOLAK') THEN
    RAISE EXCEPTION 'ORDER_STATUS_INVALID: Status pesanan tidak dikenali';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_order_id::text, 2));
  SELECT * INTO v_order FROM public.orders WHERE id = p_order_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'ORDER_NOT_FOUND: Pesanan tidak ditemukan';
  END IF;
  IF v_order.order_status = v_next THEN
    RETURN jsonb_build_object(
      'success', true, 'idempotent_replay', true,
      'order_id', p_order_id, 'order_status', v_next
    );
  END IF;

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
  IF v_next = 'DITOLAK' AND COALESCE(trim(p_rejection_reason), '') = '' THEN
    RAISE EXCEPTION 'REJECTION_REASON_REQUIRED: Alasan penolakan wajib diisi';
  END IF;

  UPDATE public.orders
  SET order_status = v_next,
      confirmed_at = CASE WHEN v_next = 'DIPROSES' THEN COALESCE(confirmed_at, NOW()) ELSE confirmed_at END,
      processed_at = CASE WHEN v_next = 'DIPROSES' THEN COALESCE(processed_at, NOW()) ELSE processed_at END,
      delivered_at = CASE WHEN v_next = 'DIANTAR' THEN COALESCE(delivered_at, NOW()) ELSE delivered_at END,
      completed_at = CASE WHEN v_next = 'SELESAI' THEN COALESCE(completed_at, NOW()) ELSE completed_at END,
      rejected_at = CASE WHEN v_next = 'DITOLAK' THEN COALESCE(rejected_at, NOW()) ELSE rejected_at END,
      rejection_reason = CASE WHEN v_next = 'DITOLAK' THEN trim(p_rejection_reason) ELSE rejection_reason END,
      updated_at = NOW()
  WHERE id = p_order_id;

  RETURN jsonb_build_object(
    'success', true, 'idempotent_replay', false,
    'order_id', p_order_id, 'order_status', v_next
  );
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
  v_assignment RECORD;
BEGIN
  IF NEW.order_status IN ('SELESAI', 'DITOLAK')
     AND OLD.order_status IS DISTINCT FROM NEW.order_status THEN
    FOR v_assignment IN
      SELECT id, driver_id, status
      FROM public.driver_assignments
      WHERE order_id = NEW.id
        AND status IN ('PENDING', 'ACCEPTED')
      FOR UPDATE
    LOOP
      UPDATE public.driver_assignments
      SET status = 'CANCELLED',
          cancelled_at = NOW(),
          updated_at = NOW()
      WHERE id = v_assignment.id;

      IF v_assignment.status = 'ACCEPTED' THEN
        UPDATE public.orders
        SET ojek_id = NULL,
            updated_at = NOW()
        WHERE id = NEW.id;

        UPDATE public.ojek_drivers d
        SET is_busy = EXISTS (
          SELECT 1 FROM public.driver_assignments a
          WHERE a.driver_id = d.id
            AND a.status IN ('PENDING', 'ACCEPTED')
        )
        WHERE d.id = v_assignment.driver_id;
      END IF;
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS orders_handle_assignment_terminal ON public.orders;
CREATE TRIGGER orders_handle_assignment_terminal
  AFTER UPDATE OF order_status ON public.orders
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_order_assignment_terminal();

DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.driver_assignments;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;