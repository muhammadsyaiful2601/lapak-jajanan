-- Migration: dukung tambah lokasi baru dari mobile app (admin/owner).
-- Aman dijalankan berulang (idempotent) dan aman untuk data testing yang sudah ada.

-- 1) Slug otomatis dari nama saat INSERT/UPDATE bila slug kosong.
CREATE OR REPLACE FUNCTION public.generate_location_slug()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  base_slug text;
  candidate text;
  suffix int := 2;
BEGIN
  IF NEW.slug IS NULL OR btrim(NEW.slug) = '' THEN
    base_slug := lower(btrim(coalesce(NEW.name, 'lokasi')));
    base_slug := regexp_replace(base_slug, '[^a-z0-9]+', '-', 'g');
    base_slug := regexp_replace(base_slug, '(^-+|-+$)', '', 'g');
    IF base_slug = '' THEN
      base_slug := 'lokasi';
    END IF;

    candidate := base_slug;
    WHILE EXISTS (
      SELECT 1 FROM public.locations l
      WHERE l.slug = candidate
        AND (TG_OP = 'INSERT' OR l.id <> NEW.id)
    ) LOOP
      candidate := base_slug || '-' || suffix::text;
      suffix := suffix + 1;
    END LOOP;

    NEW.slug := candidate;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_locations_generate_slug ON public.locations;
CREATE TRIGGER trg_locations_generate_slug
  BEFORE INSERT OR UPDATE OF name, slug ON public.locations
  FOR EACH ROW
  EXECUTE FUNCTION public.generate_location_slug();

-- 2) Pastikan policy owner untuk kelola lokasi/ongkir/ojek ada (release penuh).
DROP POLICY IF EXISTS "owner_manage_locations" ON public.locations;
DROP POLICY IF EXISTS "owner_manage_shipping_rates" ON public.shipping_rates;
DROP POLICY IF EXISTS "owner_manage_ojek" ON public.ojek_drivers;

CREATE POLICY "owner_manage_locations"
  ON public.locations FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');

CREATE POLICY "owner_manage_shipping_rates"
  ON public.shipping_rates FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');

CREATE POLICY "owner_manage_ojek"
  ON public.ojek_drivers FOR ALL TO authenticated
  USING ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner')
  WITH CHECK ((SELECT auth.jwt() -> 'app_metadata' ->> 'role') = 'owner');
