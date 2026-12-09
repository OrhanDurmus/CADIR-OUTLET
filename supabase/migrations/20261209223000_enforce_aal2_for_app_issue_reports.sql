-- App issue reports previously allowed any listed business staff member
-- to read and update reports without checking permission or AAL2.
DROP POLICY IF EXISTS "Admins read app issue reports"
  ON public.app_issue_reports;
DROP POLICY IF EXISTS "Admins update app issue reports"
  ON public.app_issue_reports;

CREATE POLICY "AAL2 report-authorized staff read app issue reports"
  ON public.app_issue_reports
  FOR SELECT
  TO authenticated
  USING (
    public.has_business_staff_permission('reports')
  );

CREATE POLICY "AAL2 report-authorized staff update app issue reports"
  ON public.app_issue_reports
  FOR UPDATE
  TO authenticated
  USING (
    public.has_business_staff_permission('reports')
  )
  WITH CHECK (
    public.has_business_staff_permission('reports')
  );
