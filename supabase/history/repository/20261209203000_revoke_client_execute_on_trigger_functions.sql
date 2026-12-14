-- Trigger-only SECURITY DEFINER routines must not be callable as RPCs.
-- PostgreSQL checks EXECUTE when the trigger is created; revoking client roles
-- does not prevent the owning trigger from invoking these trigger functions.
-- Varlık kontrolü: fonksiyon adı/ imzası ileride değişirse migration kırılmaz.
DO $$
BEGIN
  IF to_regprocedure('public.apply_star_reward_for_completed_shipment()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.apply_star_reward_for_completed_shipment()
      FROM PUBLIC, anon, authenticated;
  END IF;
  IF to_regprocedure('public.apply_two_failed_shipments_suspension()') IS NOT NULL THEN
    REVOKE ALL ON FUNCTION public.apply_two_failed_shipments_suspension()
      FROM PUBLIC, anon, authenticated;
  END IF;
END $$;
