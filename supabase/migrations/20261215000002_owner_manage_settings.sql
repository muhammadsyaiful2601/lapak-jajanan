-- Allow owners to manage the locations and delivery settings shown in the
-- owner portal. The existing public read policies remain in place.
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
