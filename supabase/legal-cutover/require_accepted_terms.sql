-- Execute only AFTER the new RPC migration and compatible clients are verified.
-- Existing signed/installed clients using the legacy RPC will no longer submit.
BEGIN;
REVOKE EXECUTE ON FUNCTION public.submit_photo_shipment(uuid,uuid,text,jsonb,jsonb,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.submit_catalog_shipment(uuid,text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.submit_catalog_shipment_once(uuid,uuid,text,jsonb) FROM PUBLIC, anon, authenticated;
REVOKE INSERT ON public.shipments FROM PUBLIC, anon, authenticated;
DROP POLICY IF EXISTS own_shipment_create ON public.shipments;
DO $$
BEGIN
 IF has_function_privilege('authenticated','public.submit_photo_shipment(uuid,uuid,text,jsonb,jsonb,jsonb)','EXECUTE')
 OR has_function_privilege('authenticated','public.submit_catalog_shipment(uuid,text,jsonb)','EXECUTE')
 OR has_function_privilege('authenticated','public.submit_catalog_shipment_once(uuid,uuid,text,jsonb)','EXECUTE')
 OR has_any_column_privilege('authenticated','public.shipments','INSERT')
 OR NOT has_function_privilege('authenticated','public.submit_photo_shipment_with_terms(uuid,uuid,text,jsonb,jsonb,jsonb,text)','EXECUTE') THEN
  RAISE EXCEPTION 'Legal API privilege verification failed';
 END IF;
END $$;
COMMIT;
