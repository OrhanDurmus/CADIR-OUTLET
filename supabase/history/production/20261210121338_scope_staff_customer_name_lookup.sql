CREATE OR REPLACE FUNCTION public.admin_list_customer_names(
  p_user_ids uuid[] DEFAULT NULL,
  p_search text DEFAULT NULL,
  p_limit integer DEFAULT 100
)
RETURNS TABLE(user_id uuid, full_name text)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_is_admin boolean := public.is_business_admin_for_rejected_dispositions();
  v_has_customers boolean := public.has_business_staff_permission('customers');
  v_has_reports boolean := public.has_business_staff_permission('reports');
  v_has_shipments boolean := public.has_business_staff_permission('shipments');
BEGIN
  IF v_is_admin THEN
    IF COALESCE(auth.jwt() ->> 'aal', '') <> 'aal2' THEN
      RAISE EXCEPTION 'Müşteri adları için yönetici doğrulaması gerekli.';
    END IF;
  ELSIF v_has_customers THEN
    NULL;
  ELSIF (v_has_reports OR v_has_shipments)
    AND p_user_ids IS NOT NULL
    AND cardinality(p_user_ids) BETWEEN 1 AND 100
    AND NULLIF(btrim(p_search), '') IS NULL
    AND NOT EXISTS (
      SELECT 1
      FROM unnest(p_user_ids) AS requested(user_id)
      WHERE NOT EXISTS (
        SELECT 1
        FROM public.shipments s
        WHERE s.user_id = requested.user_id
          AND public.staff_can_view_shipment(s.id)
      )
    ) THEN
    NULL;
  ELSE
    RAISE EXCEPTION 'Müşteri adlarını görüntüleme yetkisi gerekli.';
  END IF;

  RETURN QUERY
  SELECT p.user_id, p.full_name::text
  FROM public.profiles p
  WHERE (p_user_ids IS NULL OR p.user_id = ANY(p_user_ids))
    AND (
      NULLIF(btrim(p_search), '') IS NULL
      OR (v_is_admin OR v_has_customers)
        AND p.full_name ILIKE '%' || btrim(p_search) || '%'
    )
  ORDER BY p.full_name NULLS LAST
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 100), 1), 500);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_customer_names(uuid[], text, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_list_customer_names(uuid[], text, integer) TO authenticated;
NOTIFY pgrst, 'reload schema';