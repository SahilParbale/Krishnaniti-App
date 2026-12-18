-- Fix missing RLS policies on public.conference_rooms.
-- production_schema.sql enabled RLS on public.conference_rooms without creating any
-- SELECT/INSERT/UPDATE/DELETE policies, causing all queries & inserts to fail (403 / 42501).
-- Note: conference_rooms.tenant_id is TEXT, whereas user_tenant_mapping.tenant_id and
-- has_member_feature_access(uuid, uuid, text) expect UUID; cast safely below.

ALTER TABLE public.conference_rooms ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Tenant Isolation Select" ON public.conference_rooms;
CREATE POLICY "Tenant Isolation Select" ON public.conference_rooms
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.user_tenant_mapping utm
      WHERE utm.user_id = auth.uid()
        AND (utm.tenant_id::text = conference_rooms.tenant_id OR utm.role = 'super_admin')
    )
  );

DROP POLICY IF EXISTS "Tenant Isolation Insert" ON public.conference_rooms;
CREATE POLICY "Tenant Isolation Insert" ON public.conference_rooms
  FOR INSERT TO authenticated
  WITH CHECK (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id::text = conference_rooms.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND conference_rooms.tenant_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    AND public.has_member_feature_access(conference_rooms.tenant_id::uuid, auth.uid(), 'conference_room')
  );

DROP POLICY IF EXISTS "Tenant Isolation Update" ON public.conference_rooms;
CREATE POLICY "Tenant Isolation Update" ON public.conference_rooms
  FOR UPDATE TO authenticated
  USING (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id::text = conference_rooms.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND conference_rooms.tenant_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    AND public.has_member_feature_access(conference_rooms.tenant_id::uuid, auth.uid(), 'conference_room')
  )
  WITH CHECK (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id::text = conference_rooms.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND conference_rooms.tenant_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    AND public.has_member_feature_access(conference_rooms.tenant_id::uuid, auth.uid(), 'conference_room')
  );

DROP POLICY IF EXISTS "Tenant Isolation Delete" ON public.conference_rooms;
CREATE POLICY "Tenant Isolation Delete" ON public.conference_rooms
  FOR DELETE TO authenticated
  USING (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id::text = conference_rooms.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND conference_rooms.tenant_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    AND public.has_member_feature_access(conference_rooms.tenant_id::uuid, auth.uid(), 'conference_room')
  );

