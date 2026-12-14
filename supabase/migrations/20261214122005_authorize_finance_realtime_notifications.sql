-- Finance refreshes by REST after a private notification. Never send row data.
CREATE POLICY "Active AAL2 administrator receives finance notifications"
ON realtime.messages FOR SELECT TO authenticated
USING (
  extension = 'broadcast'
  AND (SELECT realtime.topic()) = 'cadir:finance'
  AND (SELECT auth.jwt() ->> 'aal') = 'aal2'
  AND (SELECT private.cadir_has_active_session())
  AND (SELECT private.is_business_admin_for_rejected_dispositions())
);

CREATE FUNCTION private.cadir_notify_finance_changed()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM realtime.send('{}'::jsonb, 'changed', 'cadir:finance', true);
  RETURN NULL;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'Finance notification failed (%)', SQLSTATE;
  RETURN NULL;
END
$$;

REVOKE ALL ON FUNCTION private.cadir_notify_finance_changed() FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER cadir_finance_entry_changes
AFTER INSERT OR UPDATE OR DELETE ON public.business_finance_entries
FOR EACH STATEMENT EXECUTE FUNCTION private.cadir_notify_finance_changed();

CREATE TRIGGER cadir_finance_shipment_changes
AFTER UPDATE OF payment_status, approved_amount, stage ON public.shipment_operations
FOR EACH STATEMENT EXECUTE FUNCTION private.cadir_notify_finance_changed();
