-- Move RLS-only permission helpers out of the exposed public API schema.
-- The public admin-check RPC remains available because the admin UI and
-- admin-create-staff Edge Function call it directly.
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon;
GRANT USAGE ON SCHEMA private TO authenticated;

CREATE OR REPLACE FUNCTION private.is_business_admin_for_rejected_dispositions()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT auth.uid() IS NOT NULL
     AND EXISTS (SELECT 1 FROM public.business_admins b WHERE b.user_id = auth.uid());
$$;

CREATE OR REPLACE FUNCTION private.has_business_staff_permission(p_permission text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
 SELECT COALESCE(auth.uid() IS NOT NULL AND CASE
   WHEN private.is_business_admin_for_rejected_dispositions() THEN COALESCE(auth.jwt() ->> 'aal','')='aal2'
   ELSE EXISTS (SELECT 1 FROM public.business_staff s WHERE s.user_id=auth.uid() AND p_permission=ANY(s.permissions))
 END,false);
$$;

CREATE OR REPLACE FUNCTION private.staff_can_view_shipment(p_shipment_id uuid)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public SET row_security = off
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT (private.has_business_staff_permission('reports') OR private.has_business_staff_permission('shipments') OR private.has_business_staff_permission('customers')) THEN RETURN false; END IF;
 RETURN EXISTS (SELECT 1 FROM public.shipments s WHERE s.id=p_shipment_id AND NOT COALESCE(s.cancelled,false)
   AND NOT EXISTS (SELECT 1 FROM public.shipment_operations o WHERE o.shipment_id=s.id AND o.stage IN ('completed','rejected')));
END;
$$;

GRANT EXECUTE ON FUNCTION private.is_business_admin_for_rejected_dispositions() TO authenticated;
GRANT EXECUTE ON FUNCTION private.has_business_staff_permission(text) TO authenticated;
GRANT EXECUTE ON FUNCTION private.staff_can_view_shipment(uuid) TO authenticated;

DO $$
DECLARE r record; u text; w text; stmt text;
BEGIN
 FOR r IN
  SELECT n.nspname schemaname,c.relname tablename,p.polname policyname,
   pg_get_expr(p.polqual,p.polrelid) qual,pg_get_expr(p.polwithcheck,p.polrelid) with_check
  FROM pg_policy p JOIN pg_class c ON c.oid=p.polrelid JOIN pg_namespace n ON n.oid=c.relnamespace
  WHERE COALESCE(pg_get_expr(p.polqual,p.polrelid),'') LIKE '%has_business_staff_permission(%'
     OR COALESCE(pg_get_expr(p.polqual,p.polrelid),'') LIKE '%is_business_admin_for_rejected_dispositions(%'
     OR COALESCE(pg_get_expr(p.polqual,p.polrelid),'') LIKE '%staff_can_view_shipment(%'
     OR COALESCE(pg_get_expr(p.polwithcheck,p.polrelid),'') LIKE '%has_business_staff_permission(%'
     OR COALESCE(pg_get_expr(p.polwithcheck,p.polrelid),'') LIKE '%is_business_admin_for_rejected_dispositions(%'
     OR COALESCE(pg_get_expr(p.polwithcheck,p.polrelid),'') LIKE '%staff_can_view_shipment(%'
 LOOP
  u:=r.qual; w:=r.with_check;
  IF u IS NOT NULL THEN
   u:=replace(u,'public.has_business_staff_permission(','private.has_business_staff_permission('); u:=replace(u,'has_business_staff_permission(','private.has_business_staff_permission(');
   u:=replace(u,'public.is_business_admin_for_rejected_dispositions(','private.is_business_admin_for_rejected_dispositions('); u:=replace(u,'is_business_admin_for_rejected_dispositions(','private.is_business_admin_for_rejected_dispositions(');
   u:=replace(u,'public.staff_can_view_shipment(','private.staff_can_view_shipment('); u:=replace(u,'staff_can_view_shipment(','private.staff_can_view_shipment(');
  END IF;
  IF w IS NOT NULL THEN
   w:=replace(w,'public.has_business_staff_permission(','private.has_business_staff_permission('); w:=replace(w,'has_business_staff_permission(','private.has_business_staff_permission(');
   w:=replace(w,'public.is_business_admin_for_rejected_dispositions(','private.is_business_admin_for_rejected_dispositions('); w:=replace(w,'is_business_admin_for_rejected_dispositions(','private.is_business_admin_for_rejected_dispositions(');
   w:=replace(w,'public.staff_can_view_shipment(','private.staff_can_view_shipment('); w:=replace(w,'staff_can_view_shipment(','private.staff_can_view_shipment(');
  END IF;
  stmt:=format('ALTER POLICY %I ON %I.%I',r.policyname,r.schemaname,r.tablename);
  IF u IS NOT NULL THEN stmt:=stmt||format(' USING (%s)',u); END IF;
  IF w IS NOT NULL THEN stmt:=stmt||format(' WITH CHECK (%s)',w); END IF;
  EXECUTE stmt;
 END LOOP;
END $$;

REVOKE EXECUTE ON FUNCTION public.has_business_staff_permission(text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.staff_can_view_shipment(uuid) FROM authenticated;
