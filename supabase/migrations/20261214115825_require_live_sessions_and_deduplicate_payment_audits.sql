-- Supabase access tokens remain signed until expiry after a session is revoked.
-- Check the underlying session at the protected API and Storage boundaries.
CREATE FUNCTION private.cadir_has_active_session()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM auth.sessions s
    WHERE s.id = (SELECT (auth.jwt() ->> 'session_id')::uuid)
      AND s.user_id = (SELECT auth.uid())
      AND (s.not_after IS NULL OR s.not_after > now())
  )
$$;

REVOKE ALL ON FUNCTION private.cadir_has_active_session() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.cadir_has_active_session() TO authenticated;

CREATE FUNCTION public.cadir_require_active_api_session()
RETURNS void
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = ''
AS $$
BEGIN
  IF current_user = 'authenticated' THEN
    IF NOT private.cadir_has_active_session() THEN
      RAISE EXCEPTION 'Oturum sona erdi. Yeniden giriş yapın.' USING ERRCODE = '28000';
    END IF;
  END IF;
END
$$;

REVOKE ALL ON FUNCTION public.cadir_require_active_api_session() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.cadir_require_active_api_session() TO anon, authenticated, service_role;

ALTER ROLE authenticator SET pgrst.db_pre_request = 'public.cadir_require_active_api_session';
NOTIFY pgrst, 'reload config';

CREATE POLICY "Active session required for CADIR Storage objects"
ON storage.objects AS RESTRICTIVE FOR ALL TO authenticated
USING (
  bucket_id NOT IN ('garment-photos', 'payment-receipts', 'payment-issue-evidence')
  OR (SELECT private.cadir_has_active_session())
)
WITH CHECK (
  bucket_id NOT IN ('garment-photos', 'payment-receipts', 'payment-issue-evidence')
  OR (SELECT private.cadir_has_active_session())
);

-- Retrying a completed payment with the same fields is a successful no-op for
-- the audit and timestamp. Other changes still pass through the existing guards.
CREATE OR REPLACE FUNCTION public.audit_shipment_operation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  IF TG_OP = 'UPDATE' THEN
    IF OLD.payment_status = 'paid' AND NEW IS NOT DISTINCT FROM OLD THEN
      RETURN OLD;
    END IF;
  END IF;

  NEW.updated_at := now();
  INSERT INTO public.settings_audit(actor, old_values, new_values)
  VALUES (auth.uid(), CASE WHEN TG_OP = 'INSERT' THEN '{}'::jsonb ELSE to_jsonb(OLD) END, to_jsonb(NEW));
  RETURN NEW;
END
$$;
