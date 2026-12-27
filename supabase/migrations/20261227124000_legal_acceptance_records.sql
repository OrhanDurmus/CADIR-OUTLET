-- Additive rollout: old clients continue to work until the new client is deployed.
-- No historical acceptance is inferred from existing accounts or shipments.
CREATE TABLE private.legal_acceptances (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  document_kind text NOT NULL CHECK (document_kind IN ('membership','clothing_purchase')),
  reference_id uuid NOT NULL,
  document_text text NOT NULL CHECK (btrim(document_text) <> ''),
  accepted_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (user_id, document_kind, reference_id)
);
ALTER TABLE private.legal_acceptances ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.legal_acceptances FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION public.submit_photo_shipment_with_terms(
  p_request uuid, p_address uuid, p_payment text, p_items jsonb,
  p_counts jsonb, p_photos jsonb, p_terms text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  uid uuid := auth.uid();
  expected text;
  previous text;
  sid uuid;
BEGIN
  IF uid IS NULL OR p_request IS NULL OR p_terms IS NULL THEN
    RAISE EXCEPTION 'Sözleşme onayı gerekli.';
  END IF;
  -- Serialize concurrent retries for the same user/request.
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(uid::text || ':' || p_request::text, 0));
  SELECT document_text INTO previous FROM private.legal_acceptances
    WHERE user_id=uid AND document_kind='clothing_purchase' AND reference_id=p_request;
  IF FOUND THEN
    IF previous IS DISTINCT FROM p_terms THEN
      RAISE EXCEPTION 'İşlem anahtarı farklı sözleşmeye ait.';
    END IF;
    RETURN public.submit_photo_shipment(p_request,p_address,p_payment,p_items,p_counts,p_photos);
  END IF;
  SELECT btrim(terms_text) INTO expected FROM public.app_content WHERE id=true FOR SHARE;
  IF expected IS NULL OR expected='' OR expected ~ '[[][^]]+[]]'
     OR expected ~* 'YAYIN ÖNCESİ|DOLDURULACAK|yayımlanamaz'
     OR expected IS DISTINCT FROM p_terms THEN
    RAISE EXCEPTION 'Güncel kıyafet alım sözleşmesini okuyup kabul edin.';
  END IF;
  -- Never retroactively attach a new acceptance to a completed legacy shipment.
  IF EXISTS (SELECT 1 FROM public.shipment_requests WHERE user_id=uid AND request_id=p_request AND shipment_id IS NOT NULL) THEN
    RAISE EXCEPTION 'Bu gönderi daha önce kaydedilmiş.';
  END IF;
  sid := public.submit_photo_shipment(p_request,p_address,p_payment,p_items,p_counts,p_photos);
  INSERT INTO private.legal_acceptances(user_id,document_kind,reference_id,document_text)
    VALUES(uid,'clothing_purchase',p_request,expected);
  RETURN sid;
END;
$$;
REVOKE ALL ON FUNCTION public.submit_photo_shipment_with_terms(uuid,uuid,text,jsonb,jsonb,jsonb,text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.submit_photo_shipment_with_terms(uuid,uuid,text,jsonb,jsonb,jsonb,text) TO authenticated;

-- Capture only explicit signup acceptance supplied at creation; do not
-- interfere with existing staff creation or legacy signup during rollout.
CREATE FUNCTION private.cadir_capture_signup_acceptance()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE expected text;
BEGIN
  IF NEW.raw_user_meta_data->'signup_contract_accepted' IS DISTINCT FROM 'true'::jsonb THEN
    RETURN NEW;
  END IF;
  IF NEW.raw_user_meta_data->'adult_confirmed' IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION 'Üyelik için 18 yaş beyanı gerekli.';
  END IF;
  SELECT btrim(signup_contract_text) INTO expected FROM public.app_content WHERE id=true FOR SHARE;
  IF expected IS NULL OR expected='' OR expected ~ '[[][^]]+[]]'
     OR expected ~* 'YAYIN ÖNCESİ|DOLDURULACAK|yayımlanamaz'
     OR expected IS DISTINCT FROM NEW.raw_user_meta_data->>'signup_contract_text' THEN
    RAISE EXCEPTION 'Güncel üyelik sözleşmesini okuyup kabul edin.';
  END IF;
  INSERT INTO private.legal_acceptances(user_id,document_kind,reference_id,document_text)
    VALUES(NEW.id,'membership',NEW.id,expected);
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.cadir_capture_signup_acceptance() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER cadir_capture_signup_acceptance AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION private.cadir_capture_signup_acceptance();
