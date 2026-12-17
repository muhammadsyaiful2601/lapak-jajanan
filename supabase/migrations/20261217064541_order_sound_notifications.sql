-- Store the shared notification sound for the admin and owner mobile app.
CREATE TABLE IF NOT EXISTS public.store_settings (
  id smallint PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  order_sound_url text,
  order_sound_enabled boolean NOT NULL DEFAULT true
);

ALTER TABLE public.store_settings
  ADD COLUMN IF NOT EXISTS order_sound_url text,
  ADD COLUMN IF NOT EXISTS order_sound_enabled boolean NOT NULL DEFAULT true;

UPDATE public.store_settings
SET order_sound_enabled = true
WHERE order_sound_enabled IS NULL;

ALTER TABLE public.store_settings
  ALTER COLUMN order_sound_enabled SET DEFAULT true,
  ALTER COLUMN order_sound_enabled SET NOT NULL;

INSERT INTO public.store_settings (id)
VALUES (1)
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.store_settings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.store_settings FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE
  ON TABLE public.store_settings
  TO authenticated, service_role;

DROP POLICY IF EXISTS "staff_read_store_settings" ON public.store_settings;
CREATE POLICY "staff_read_store_settings"
  ON public.store_settings FOR SELECT TO authenticated
  USING (
    (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );

DROP POLICY IF EXISTS "staff_insert_store_settings" ON public.store_settings;
CREATE POLICY "staff_insert_store_settings"
  ON public.store_settings FOR INSERT TO authenticated
  WITH CHECK (
    id = 1
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );

DROP POLICY IF EXISTS "staff_update_store_settings" ON public.store_settings;
CREATE POLICY "staff_update_store_settings"
  ON public.store_settings FOR UPDATE TO authenticated
  USING (
    id = 1
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  )
  WITH CHECK (
    id = 1
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );

-- Public URLs allow playback. The operation-scoped SELECT policy below permits
-- only update/delete metadata checks, never object listing. Unique upload paths
-- avoid the SELECT permission otherwise required by upsert.
INSERT INTO storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
VALUES (
  'notification-sounds',
  'notification-sounds',
  true,
  2097152,
  ARRAY['audio/mpeg', 'audio/wav', 'audio/x-wav', 'audio/mp4', 'audio/x-m4a']
)
ON CONFLICT (id) DO UPDATE
SET
  name = EXCLUDED.name,
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS "staff_upload_notification_sounds" ON storage.objects;
CREATE POLICY "staff_upload_notification_sounds"
  ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (
    bucket_id = 'notification-sounds'
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );

DROP POLICY IF EXISTS "staff_update_notification_sounds" ON storage.objects;
CREATE POLICY "staff_update_notification_sounds"
  ON storage.objects FOR UPDATE TO authenticated
  USING (
    bucket_id = 'notification-sounds'
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  )
  WITH CHECK (
    bucket_id = 'notification-sounds'
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );

DROP POLICY IF EXISTS "staff_manage_notification_sounds_info" ON storage.objects;
CREATE POLICY "staff_manage_notification_sounds_info"
  ON storage.objects FOR SELECT TO authenticated
  USING (
    bucket_id = 'notification-sounds'
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
    AND storage.allow_any_operation(ARRAY[
      'storage.object.upload_update',
      'storage.object.delete_many'
    ])
  );

DROP POLICY IF EXISTS "staff_delete_notification_sounds" ON storage.objects;
CREATE POLICY "staff_delete_notification_sounds"
  ON storage.objects FOR DELETE TO authenticated
  USING (
    bucket_id = 'notification-sounds'
    AND (SELECT auth.jwt() -> 'app_metadata' ->> 'role') IN ('admin', 'owner')
  );

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'orders'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.orders;
  END IF;
END
$$;