-- ============================================================================
-- Migrasi Kedaluwarsa Pembayaran QRIS (Paket 4)
--
-- Keputusan bisnis:
--   Job hanya mengubah `payment_status` menjadi 'EXPIRED' untuk pesanan QRIS
--   yang masih 'PENDING' dan `payment_expires_at < NOW()`.
--   `order_status` sengaja TIDAK diubah (tetap 'MENUNGGU_KONFIRMASI') agar
--   riwayat audit membedakan pesanan yang kedaluwarsa otomatis vs ditolak kasir.
-- ============================================================================

-- Index parsial agar pemindaian order QRIS pending yang kedaluwarsa tetap cepat.
CREATE INDEX IF NOT EXISTS idx_orders_qris_pending_expiry
  ON public.orders(payment_expires_at)
  WHERE payment_method = 'QRIS' AND payment_status = 'PENDING';

CREATE OR REPLACE FUNCTION public.expire_pending_qris_orders()
RETURNS INT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_expired_count INT := 0;
BEGIN
  UPDATE public.orders
  SET
    payment_status = 'EXPIRED',
    gateway_status = CASE
      WHEN gateway_status IS NULL OR gateway_status IN ('pending', 'creating')
        THEN 'expire'
      ELSE gateway_status
    END
  WHERE payment_method = 'QRIS'
    AND payment_status = 'PENDING'
    AND payment_expires_at IS NOT NULL
    AND payment_expires_at < NOW();

  GET DIAGNOSTICS v_expired_count = ROW_COUNT;
  RETURN v_expired_count;
END;
$$;

REVOKE ALL ON FUNCTION public.expire_pending_qris_orders()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.expire_pending_qris_orders()
  TO service_role;

-- Jadwalkan pg_cron tiap menit (* * * * *) secara idempoten.
DO $$
DECLARE
  v_existing_job_id BIGINT;
BEGIN
  BEGIN
    CREATE EXTENSION IF NOT EXISTS pg_cron;
  EXCEPTION
    WHEN insufficient_privilege OR undefined_file OR feature_not_supported THEN
      RAISE NOTICE 'Ekstensi pg_cron tidak tersedia di instance ini; lewati penjadwalan cron otomatis.';
      RETURN;
  END;

  IF to_regclass('cron.job') IS NULL THEN
    RAISE NOTICE 'Tabel cron.job tidak ditemukan; lewati penjadwalan cron otomatis.';
    RETURN;
  END IF;

  SELECT jobid
  INTO v_existing_job_id
  FROM cron.job
  WHERE jobname = 'expire-pending-qris-orders'
  LIMIT 1;

  IF v_existing_job_id IS NOT NULL THEN
    PERFORM cron.unschedule(v_existing_job_id);
  END IF;

  PERFORM cron.schedule(
    'expire-pending-qris-orders',
    '* * * * *',
    $cron$SELECT public.expire_pending_qris_orders();$cron$
  );
END;
$$;
