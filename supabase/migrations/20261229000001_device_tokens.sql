-- ============================================================================
-- Lapak Jajanan — FCM Device Tokens (IDEMPOTEN)
-- ============================================================================
-- Menyimpan token Firebase Cloud Messaging per perangkat staf agar notifikasi
-- pesanan baru tetap terkirim saat aplikasi ditutup / di background.
--
-- Aman dijalankan berulang kali pada database baru maupun yang sudah ada.
-- Selaraskan perubahan ini dengan database/database_schema.sql.

CREATE TABLE IF NOT EXISTS public.device_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  fcm_token TEXT NOT NULL UNIQUE,
  platform TEXT NOT NULL CHECK (platform IN ('android', 'ios')),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_device_tokens_user_id
  ON public.device_tokens(user_id);

-- updated_at otomatis (fungsi sudah didefinisikan di baseline skema).
DROP TRIGGER IF EXISTS device_tokens_set_updated_at ON public.device_tokens;
CREATE TRIGGER device_tokens_set_updated_at
  BEFORE UPDATE ON public.device_tokens
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

COMMENT ON TABLE public.device_tokens IS
  'Token FCM per perangkat staf untuk mengirim push notification pesanan baru.';

-- RLS: user yang login hanya dapat mengelola token miliknya sendiri.
ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.device_tokens FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.device_tokens TO authenticated;
GRANT ALL ON TABLE public.device_tokens TO service_role;

DROP POLICY IF EXISTS "users_manage_own_device_tokens" ON public.device_tokens;
CREATE POLICY "users_manage_own_device_tokens"
  ON public.device_tokens FOR ALL TO authenticated
  USING (auth.uid() = user_id)
  WITH CHECK (auth.uid() = user_id);

-- Helper untuk Edge Function (service_role): ambil token staf yang berhak
-- menerima notifikasi pesanan baru tanpa mengekspos tabel auth.users ke client.
CREATE OR REPLACE FUNCTION public.get_order_push_tokens()
RETURNS TABLE (fcm_token TEXT, platform TEXT, route TEXT)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT
    dt.fcm_token,
    dt.platform,
    CASE
      WHEN LOWER(COALESCE(u.raw_app_meta_data ->> 'role', '')) = 'owner' THEN '/owner'
      ELSE '/admin/orders'
    END AS route
  FROM public.device_tokens dt
  JOIN auth.users u ON u.id = dt.user_id
  WHERE LOWER(COALESCE(u.raw_app_meta_data ->> 'role', '')) IN ('admin', 'kasir', 'owner')
$$;

REVOKE ALL ON FUNCTION public.get_order_push_tokens() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_order_push_tokens() TO service_role;

NOTIFY pgrst, 'reload schema';
