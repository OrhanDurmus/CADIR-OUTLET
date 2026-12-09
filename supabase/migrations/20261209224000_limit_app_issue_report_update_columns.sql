-- Keep customer-owned identity and report content immutable after submission.
-- Authorized AAL2 report staff may only update resolution metadata.
REVOKE UPDATE ON TABLE public.app_issue_reports FROM authenticated;
GRANT UPDATE (status, admin_note, resolved_at)
ON TABLE public.app_issue_reports
TO authenticated;
