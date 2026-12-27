-- Protect legal content without changing existing branding permissions.
CREATE FUNCTION private.cadir_guard_legal_content()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
BEGIN
  IF current_user <> 'authenticated'
     OR (SELECT auth.jwt() ->> 'aal') IS DISTINCT FROM 'aal2'
     OR (SELECT private.is_business_admin_for_rejected_dispositions()) IS DISTINCT FROM true
     OR (SELECT private.cadir_has_active_session()) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Yasal metinleri yalnızca etkin AAL2 oturumu olan tam yönetici değiştirebilir.' USING ERRCODE = '42501';
  END IF;
  IF OLD.kvkk_text IS DISTINCT FROM NEW.kvkk_text AND (NEW.kvkk_text IS NULL OR btrim(NEW.kvkk_text) = '' OR NEW.kvkk_text ~ '[[][^]]+[]]' OR NEW.kvkk_text ~* 'YAYIN ÖNCESİ|DOLDURULACAK') THEN
    RAISE EXCEPTION 'Yasal metindeki eksik alanları tamamlayın.' USING ERRCODE = '23514';
  END IF;
  IF OLD.privacy_text IS DISTINCT FROM NEW.privacy_text AND (NEW.privacy_text IS NULL OR btrim(NEW.privacy_text) = '' OR NEW.privacy_text ~ '[[][^]]+[]]' OR NEW.privacy_text ~* 'YAYIN ÖNCESİ|DOLDURULACAK') THEN
    RAISE EXCEPTION 'Yasal metindeki eksik alanları tamamlayın.' USING ERRCODE = '23514';
  END IF;
  IF OLD.signup_contract_text IS DISTINCT FROM NEW.signup_contract_text AND (NEW.signup_contract_text IS NULL OR btrim(NEW.signup_contract_text) = '' OR NEW.signup_contract_text ~ '[[][^]]+[]]' OR NEW.signup_contract_text ~* 'YAYIN ÖNCESİ|DOLDURULACAK') THEN
    RAISE EXCEPTION 'Yasal metindeki eksik alanları tamamlayın.' USING ERRCODE = '23514';
  END IF;
  IF OLD.terms_text IS DISTINCT FROM NEW.terms_text AND (NEW.terms_text IS NULL OR btrim(NEW.terms_text) = '' OR NEW.terms_text ~ '[[][^]]+[]]' OR NEW.terms_text ~* 'YAYIN ÖNCESİ|DOLDURULACAK') THEN
    RAISE EXCEPTION 'Yasal metindeki eksik alanları tamamlayın.' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.cadir_guard_legal_content() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER cadir_guard_legal_content
BEFORE UPDATE OF kvkk_text, privacy_text, signup_contract_text, terms_text ON public.app_content
FOR EACH ROW WHEN (
  OLD.kvkk_text IS DISTINCT FROM NEW.kvkk_text OR
  OLD.privacy_text IS DISTINCT FROM NEW.privacy_text OR
  OLD.signup_contract_text IS DISTINCT FROM NEW.signup_contract_text OR
  OLD.terms_text IS DISTINCT FROM NEW.terms_text
) EXECUTE FUNCTION private.cadir_guard_legal_content();
