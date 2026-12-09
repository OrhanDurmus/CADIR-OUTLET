-- Remove unused anonymous table privileges and limit authenticated
-- payment-issue report updates to the resolution fields only.
REVOKE ALL PRIVILEGES ON TABLE public.payment_issue_reports FROM anon;

REVOKE UPDATE ON TABLE public.payment_issue_reports FROM authenticated;
GRANT UPDATE (status, resolved_at)
ON TABLE public.payment_issue_reports
TO authenticated;
