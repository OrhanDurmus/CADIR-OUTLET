-- Trigger-only SECURITY DEFINER routines must not be callable as RPCs.
-- PostgreSQL checks EXECUTE when the trigger is created; revoking client roles
-- does not prevent the owning trigger from invoking these trigger functions.
REVOKE ALL ON FUNCTION public.apply_star_reward_for_completed_shipment()
  FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.apply_two_failed_shipments_suspension()
  FROM PUBLIC, anon, authenticated;
