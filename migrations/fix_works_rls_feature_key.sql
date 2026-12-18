-- Fix 403 Forbidden (RLS 42501) on INSERT/UPDATE caused by mismatched feature_key values
-- introduced in phase5b_rbac_migration.sql vs the seeded keys in public.features.
-- Run this once in the Supabase Dashboard SQL Editor; applies to both Web & Flutter apps.

-- 1. Works & Work Trackers: 'works' -> 'work_history'
DROP POLICY IF EXISTS "Tenant Isolation Insert" ON public.works;
CREATE POLICY "Tenant Isolation Insert" ON public.works
  FOR INSERT TO public
  WITH CHECK (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = works.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(works.tenant_id, auth.uid(), 'work_history')
  );

DROP POLICY IF EXISTS "Tenant Isolation Update" ON public.works;
CREATE POLICY "Tenant Isolation Update" ON public.works
  FOR UPDATE TO public
  USING (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = works.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(works.tenant_id, auth.uid(), 'work_history')
  );

DROP POLICY IF EXISTS "Tenant Isolation Insert" ON public.work_trackers;
CREATE POLICY "Tenant Isolation Insert" ON public.work_trackers
  FOR INSERT TO public
  WITH CHECK (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = work_trackers.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(work_trackers.tenant_id, auth.uid(), 'work_history')
  );

DROP POLICY IF EXISTS "Tenant Isolation Update" ON public.work_trackers;
CREATE POLICY "Tenant Isolation Update" ON public.work_trackers
  FOR UPDATE TO public
  USING (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = work_trackers.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(work_trackers.tenant_id, auth.uid(), 'work_history')
  );

-- 2. Ward Provisions: 'ward_provisions' -> 'provision'
DROP POLICY IF EXISTS "Tenant Isolation Insert" ON public.ward_provisions;
CREATE POLICY "Tenant Isolation Insert" ON public.ward_provisions
  FOR INSERT TO public
  WITH CHECK (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = ward_provisions.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(ward_provisions.tenant_id, auth.uid(), 'provision')
  );

DROP POLICY IF EXISTS "Tenant Isolation Update" ON public.ward_provisions;
CREATE POLICY "Tenant Isolation Update" ON public.ward_provisions
  FOR UPDATE TO public
  USING (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = ward_provisions.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(ward_provisions.tenant_id, auth.uid(), 'provision')
  );

-- 3. Message Logs: 'messages' -> 'public_comm'
DROP POLICY IF EXISTS "Tenant Isolation Insert" ON public.message_logs;
CREATE POLICY "Tenant Isolation Insert" ON public.message_logs
  FOR INSERT TO public
  WITH CHECK (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = message_logs.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(message_logs.tenant_id, auth.uid(), 'public_comm')
  );

DROP POLICY IF EXISTS "Tenant Isolation Update" ON public.message_logs;
CREATE POLICY "Tenant Isolation Update" ON public.message_logs
  FOR UPDATE TO public
  USING (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = message_logs.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(message_logs.tenant_id, auth.uid(), 'public_comm')
  );

-- 4. Voters & Non-Voters: 'election_results' -> 'voters'
DROP POLICY IF EXISTS "Tenant Isolation Insert" ON public.voters;
CREATE POLICY "Tenant Isolation Insert" ON public.voters
  FOR INSERT TO public
  WITH CHECK (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = voters.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(voters.tenant_id, auth.uid(), 'voters')
  );

DROP POLICY IF EXISTS "Tenant Isolation Update" ON public.voters;
CREATE POLICY "Tenant Isolation Update" ON public.voters
  FOR UPDATE TO public
  USING (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = voters.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(voters.tenant_id, auth.uid(), 'voters')
  );

DROP POLICY IF EXISTS "Tenant Isolation Insert" ON public.non_voters;
CREATE POLICY "Tenant Isolation Insert" ON public.non_voters
  FOR INSERT TO public
  WITH CHECK (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = non_voters.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(non_voters.tenant_id, auth.uid(), 'voters')
  );

DROP POLICY IF EXISTS "Tenant Isolation Update" ON public.non_voters;
CREATE POLICY "Tenant Isolation Update" ON public.non_voters
  FOR UPDATE TO public
  USING (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = non_voters.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(non_voters.tenant_id, auth.uid(), 'voters')
  );

-- 5. Voter Applications: 'election_results' -> 'voter_forms'
DROP POLICY IF EXISTS "Tenant Isolation Insert" ON public.voter_applications;
CREATE POLICY "Tenant Isolation Insert" ON public.voter_applications
  FOR INSERT TO public
  WITH CHECK (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = voter_applications.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(voter_applications.tenant_id, auth.uid(), 'voter_forms')
  );

DROP POLICY IF EXISTS "Tenant Isolation Update" ON public.voter_applications;
CREATE POLICY "Tenant Isolation Update" ON public.voter_applications
  FOR UPDATE TO public
  USING (
    (
      EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.tenant_id = voter_applications.tenant_id
      )
      OR EXISTS (
        SELECT 1 FROM public.user_tenant_mapping utm
        WHERE utm.user_id = auth.uid() AND utm.role = 'super_admin'
      )
    )
    AND public.has_member_feature_access(voter_applications.tenant_id, auth.uid(), 'voter_forms')
  );

-- 6. Election Results: 'election_results' -> 'results'
DROP POLICY IF EXISTS "Users can insert election results for their tenant" ON public.election_results;
CREATE POLICY "Users can insert election results for their tenant" ON public.election_results
  FOR INSERT TO public
  WITH CHECK (
    (
      tenant_id IN (
        SELECT user_tenant_mapping.tenant_id
        FROM public.user_tenant_mapping
        WHERE user_tenant_mapping.user_id = auth.uid()
          AND user_tenant_mapping.role = 'admin'
      )
    )
    AND public.has_member_feature_access(election_results.tenant_id, auth.uid(), 'results')
  );

DROP POLICY IF EXISTS "Users can update election results for their tenant" ON public.election_results;
CREATE POLICY "Users can update election results for their tenant" ON public.election_results
  FOR UPDATE TO public
  USING (
    (
      tenant_id IN (
        SELECT user_tenant_mapping.tenant_id
        FROM public.user_tenant_mapping
        WHERE user_tenant_mapping.user_id = auth.uid()
          AND user_tenant_mapping.role = 'admin'
      )
    )
    AND public.has_member_feature_access(election_results.tenant_id, auth.uid(), 'results')
  );
