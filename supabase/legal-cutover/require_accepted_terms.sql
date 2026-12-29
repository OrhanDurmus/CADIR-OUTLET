-- Execute only AFTER the new RPC migration and compatible clients are verified.
-- Existing signed/installed clients using the legacy RPC will no longer submit.
BEGIN;
-- Initial release: preserve historical payment records; disable new selections.
UPDATE public.payment_methods SET enabled=false WHERE code IN ('PTT havale','BİM alışveriş kartı') AND enabled;
CREATE OR REPLACE FUNCTION private.cadir_capture_signup_acceptance()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  expected text;
  account_row auth.users%ROWTYPE;
BEGIN
  -- Auth may populate trusted app metadata in a subsequent UPDATE within
  -- the same creation transaction. Inspect the final stored row at commit.
  SELECT * INTO STRICT account_row FROM auth.users WHERE id=NEW.id;
  -- Only the server-managed Auth app metadata may exempt staff creation.
  IF account_row.raw_app_meta_data->'staff_managed' = 'true'::jsonb
     AND account_row.email LIKE '%@staff.invalid'
     AND account_row.raw_app_meta_data->>'staff_username' IS NOT NULL THEN
    RETURN NEW;
  END IF;
  IF account_row.raw_user_meta_data->'signup_contract_accepted' IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION 'Üyelik sözleşmesi onayı gerekli.';
  END IF;
  IF account_row.raw_user_meta_data->'adult_confirmed' IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION 'Üyelik için 18 yaş beyanı gerekli.';
  END IF;
  SELECT btrim(signup_contract_text) INTO expected FROM public.app_content WHERE id=true FOR SHARE;
  IF expected IS NULL OR expected='' OR expected ~ '[[][^]]+[]]'
     OR expected ~* 'YAYIN ÖNCESİ|DOLDURULACAK|yayımlanamaz'
     OR expected IS DISTINCT FROM account_row.raw_user_meta_data->>'signup_contract_text' THEN
    RAISE EXCEPTION 'Güncel üyelik sözleşmesini okuyup kabul edin.';
  END IF;
  INSERT INTO private.legal_acceptances(user_id,document_kind,reference_id,document_text)
    VALUES(NEW.id,'membership',NEW.id,expected);
  RETURN NEW;
END;
$$;
DROP TRIGGER cadir_capture_signup_acceptance ON auth.users;
CREATE CONSTRAINT TRIGGER cadir_capture_signup_acceptance
AFTER INSERT ON auth.users DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW EXECUTE FUNCTION private.cadir_capture_signup_acceptance();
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
